import uuid
from decimal import Decimal, InvalidOperation
from pathlib import Path

from django.core.exceptions import ValidationError
from django.db import models
from django.utils import timezone

from apps.common.models import BaseModel


_MAP_COORDINATE_QUANTIZER = Decimal("0.000001")
_LATITUDE_MIN = Decimal("-90")
_LATITUDE_MAX = Decimal("90")
_LONGITUDE_MIN = Decimal("-180")
_LONGITUDE_MAX = Decimal("180")


def _normalize_decimal_coordinate(value, *, field_name, minimum, maximum):
    if value in (None, ""):
        return None

    try:
        coordinate = Decimal(str(value))
    except (InvalidOperation, TypeError, ValueError):
        raise ValidationError({field_name: "Enter a valid coordinate value."})

    if coordinate < minimum or coordinate > maximum:
        raise ValidationError(
            {field_name: f"Coordinate must be between {minimum} and {maximum}."}
        )

    return coordinate.quantize(_MAP_COORDINATE_QUANTIZER)


def normalize_work_unit_geometry(center_latitude, center_longitude, boundary_points):
    normalized_center_latitude = _normalize_decimal_coordinate(
        center_latitude,
        field_name="center_latitude",
        minimum=_LATITUDE_MIN,
        maximum=_LATITUDE_MAX,
    )
    normalized_center_longitude = _normalize_decimal_coordinate(
        center_longitude,
        field_name="center_longitude",
        minimum=_LONGITUDE_MIN,
        maximum=_LONGITUDE_MAX,
    )

    if bool(normalized_center_latitude is None) != bool(normalized_center_longitude is None):
        raise ValidationError(
            {
                "center_latitude": "Center latitude and longitude must be provided together.",
                "center_longitude": "Center latitude and longitude must be provided together.",
            }
        )

    if boundary_points in (None, ""):
        normalized_boundary_points = []
    else:
        if not isinstance(boundary_points, list):
            raise ValidationError(
                {"boundary_points": "Boundary points must be provided as a list."}
            )

        normalized_boundary_points = []
        for index, point in enumerate(boundary_points):
            if not isinstance(point, dict):
                raise ValidationError(
                    {
                        "boundary_points": (
                            "Each boundary point must include latitude and longitude values."
                        )
                    }
                )

            latitude = _normalize_decimal_coordinate(
                point.get("latitude", point.get("lat")),
                field_name=f"boundary_points[{index}].latitude",
                minimum=_LATITUDE_MIN,
                maximum=_LATITUDE_MAX,
            )
            longitude = _normalize_decimal_coordinate(
                point.get("longitude", point.get("lng")),
                field_name=f"boundary_points[{index}].longitude",
                minimum=_LONGITUDE_MIN,
                maximum=_LONGITUDE_MAX,
            )

            if latitude is None or longitude is None:
                raise ValidationError(
                    {
                        "boundary_points": (
                            "Each boundary point must include both latitude and longitude."
                        )
                    }
                )

            normalized_boundary_points.append(
                {
                    "latitude": float(latitude),
                    "longitude": float(longitude),
                }
            )

    if normalized_boundary_points and len(normalized_boundary_points) < 3:
        raise ValidationError(
            {"boundary_points": "Boundary polygons must include at least three points."}
        )

    if normalized_boundary_points and normalized_center_latitude is None:
        raise ValidationError(
            {"boundary_points": "Boundary points require a center point for the unit."}
        )

    return (
        normalized_center_latitude,
        normalized_center_longitude,
        normalized_boundary_points,
    )


def permit_upload_to(instance, filename):
    extension = Path(filename).suffix.lower()
    site_code = (
        getattr(instance, "site_code", None)
        or getattr(getattr(instance, "site", None), "site_code", None)
        or "site"
    )
    return f"permits/{site_code}/{uuid.uuid4()}{extension}"


class ExcavationSite(BaseModel):
    class Status(models.TextChoices):
        PENDING_APPROVAL = "PENDING_APPROVAL", "Pending Approval"
        ACTIVE = "ACTIVE", "Active"
        EXPIRED = "EXPIRED", "Expired"
        REJECTED = "REJECTED", "Rejected"

    site_code = models.CharField(max_length=50, unique=True)
    name = models.CharField(max_length=200)
    description = models.TextField(blank=True)
    status = models.CharField(
        max_length=24,
        choices=Status.choices,
        default=Status.PENDING_APPROVAL,
        db_index=True,
    )
    permit_number = models.CharField(max_length=100, blank=True)
    permit_file = models.FileField(upload_to=permit_upload_to, null=True, blank=True)
    permit_start_date = models.DateField(null=True, blank=True)
    permit_end_date = models.DateField(null=True, blank=True)
    created_by = models.ForeignKey(
        "accounts.User",
        related_name="created_excavation_sites",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    approved_by = models.ForeignKey(
        "accounts.User",
        related_name="approved_excavation_sites",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    approved_at = models.DateTimeField(null=True, blank=True)
    rejection_reason = models.TextField(null=True, blank=True)

    class Meta:
        ordering = ("name",)

    @property
    def effective_status(self):
        from .services import get_effective_site_status

        return get_effective_site_status(self)

    @property
    def is_permit_expiring_soon(self):
        from .services import is_site_permit_expiring_soon

        return is_site_permit_expiring_soon(self)

    def clean(self):
        if (
            self.permit_start_date
            and self.permit_end_date
            and self.permit_end_date < self.permit_start_date
        ):
            raise ValidationError("permit_end_date cannot be earlier than permit_start_date.")

        if bool(self.approved_by_id) != bool(self.approved_at):
            raise ValidationError("approved_by and approved_at must be set together.")

        if (
            self.status == self.Status.ACTIVE
            and self.permit_end_date
            and self.permit_end_date < timezone.localdate()
        ):
            raise ValidationError("A site with an expired permit cannot remain ACTIVE.")

    def __str__(self):
        return f"{self.site_code} - {self.name}"


class Team(BaseModel):
    site = models.ForeignKey(
        ExcavationSite,
        related_name="teams",
        on_delete=models.PROTECT,
    )
    name = models.CharField(max_length=120)
    description = models.TextField(blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("site__name", "name")
        constraints = [
            models.UniqueConstraint(
                fields=("site", "name"),
                name="unique_team_name_per_site",
            )
        ]

    def __str__(self):
        return f"{self.site.site_code} - {self.name}"


class WorkUnit(BaseModel):
    class Status(models.TextChoices):
        ACTIVE = "ACTIVE", "Active"
        IN_REVIEW = "IN_REVIEW", "In Review"
        ARCHIVED = "ARCHIVED", "Archived"

    site = models.ForeignKey(
        ExcavationSite,
        related_name="work_units",
        on_delete=models.PROTECT,
    )
    team = models.ForeignKey(
        Team,
        related_name="work_units",
        on_delete=models.PROTECT,
    )
    unit_code = models.CharField(max_length=120, unique=True)
    title = models.CharField(max_length=200, blank=True, default="")
    sector = models.CharField(max_length=100)
    trench = models.CharField(max_length=100)
    layer = models.CharField(max_length=100)
    context_code = models.CharField(max_length=100)
    qr_value = models.CharField(max_length=255, unique=True)
    description = models.TextField(blank=True)
    center_latitude = models.DecimalField(
        max_digits=9,
        decimal_places=6,
        null=True,
        blank=True,
    )
    center_longitude = models.DecimalField(
        max_digits=9,
        decimal_places=6,
        null=True,
        blank=True,
    )
    boundary_points = models.JSONField(default=list, blank=True)
    status = models.CharField(
        max_length=20,
        choices=Status.choices,
        default=Status.ACTIVE,
        db_index=True,
    )
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("site__name", "unit_code")

    def clean(self):
        if self.team_id and self.site_id and self.team.site_id != self.site_id:
            raise ValidationError("Selected team must belong to the same site as the work unit.")
        (
            self.center_latitude,
            self.center_longitude,
            self.boundary_points,
        ) = normalize_work_unit_geometry(
            self.center_latitude,
            self.center_longitude,
            self.boundary_points,
        )

    def save(self, *args, **kwargs):
        (
            self.center_latitude,
            self.center_longitude,
            self.boundary_points,
        ) = normalize_work_unit_geometry(
            self.center_latitude,
            self.center_longitude,
            self.boundary_points,
        )
        self.is_active = self.status == self.Status.ACTIVE
        return super().save(*args, **kwargs)


class PermitRenewalRequest(BaseModel):
    class Status(models.TextChoices):
        PENDING = "PENDING", "Pending"
        REVIEWED = "REVIEWED", "Reviewed"

    site = models.ForeignKey(
        ExcavationSite,
        related_name="permit_renewal_requests",
        on_delete=models.CASCADE,
    )
    requested_by = models.ForeignKey(
        "accounts.User",
        related_name="permit_renewal_requests",
        on_delete=models.PROTECT,
    )
    note = models.TextField()
    supporting_file = models.FileField(upload_to=permit_upload_to, null=True, blank=True)
    status = models.CharField(
        max_length=20,
        choices=Status.choices,
        default=Status.PENDING,
        db_index=True,
    )

    class Meta:
        ordering = ("-created_at", "site__name")

    def __str__(self):
        return f"{self.site.site_code} renewal request #{self.pk}"


class WorkUnitAssignment(BaseModel):
    class AssignmentRole(models.TextChoices):
        RESPONSIBLE_ARCHAEOLOGIST = "RESPONSIBLE_ARCHAEOLOGIST", "Responsible Archaeologist"
        FIELD_STAFF = "FIELD_STAFF", "Field Staff"
        SUPERVISOR = "SUPERVISOR", "Supervisor"

    work_unit = models.ForeignKey(
        WorkUnit,
        related_name="assignments",
        on_delete=models.CASCADE,
    )
    user = models.ForeignKey(
        "accounts.User",
        related_name="work_unit_assignments",
        on_delete=models.CASCADE,
    )
    assignment_role = models.CharField(max_length=40, choices=AssignmentRole.choices)
    is_active = models.BooleanField(default=True)
    assigned_at = models.DateTimeField(default=timezone.now)

    class Meta:
        ordering = ("work_unit__unit_code", "-assigned_at")
        constraints = [
            models.UniqueConstraint(
                fields=("work_unit", "user", "assignment_role"),
                name="unique_work_unit_assignment_role",
            )
        ]

    def clean(self):
        from apps.accounts.models import SiteMembership

        if (
            self.user_id
            and self.work_unit_id
            and not SiteMembership.objects.filter(
                user_id=self.user_id,
                site_id=self.work_unit.site_id,
                is_active=True,
            ).exists()
        ):
            raise ValidationError(
                "User must have an active site membership for the work unit site."
            )

    def __str__(self):
        return f"{self.work_unit.unit_code} - {self.user.email} ({self.assignment_role})"


class ContextLocus(BaseModel):
    site = models.ForeignKey(
        ExcavationSite,
        related_name="context_loci",
        on_delete=models.PROTECT,
    )
    work_unit = models.ForeignKey(
        WorkUnit,
        related_name="context_loci",
        on_delete=models.CASCADE,
    )
    code = models.CharField(max_length=100)
    title = models.CharField(max_length=200, blank=True)
    description = models.TextField(blank=True)

    class Meta:
        ordering = ("work_unit__unit_code", "code")
        constraints = [
            models.UniqueConstraint(
                fields=("site", "work_unit", "code"),
                name="unique_context_locus_per_unit",
            )
        ]

    def clean(self):
        if self.work_unit_id and self.site_id and self.work_unit.site_id != self.site_id:
            raise ValidationError(
                "Selected work unit must belong to the same site as the context/locus."
            )

    def __str__(self):
        return f"{self.work_unit.unit_code} - {self.code}"


class FindSpot(BaseModel):
    class InputMethod(models.TextChoices):
        QR = "QR", "QR"
        MANUAL = "MANUAL", "Manual"

    site = models.ForeignKey(
        ExcavationSite,
        related_name="find_spots",
        on_delete=models.PROTECT,
    )
    work_unit = models.ForeignKey(
        WorkUnit,
        related_name="find_spots",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    context_locus = models.ForeignKey(
        "fieldwork.ContextLocus",
        related_name="find_spots",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    spot_code = models.CharField(max_length=100, blank=True)
    title = models.CharField(max_length=200, blank=True)
    operational_note = models.CharField(max_length=255, blank=True)
    input_method = models.CharField(max_length=20, choices=InputMethod.choices)
    qr_value = models.CharField(max_length=255, blank=True)
    sector = models.CharField(max_length=100, blank=True)
    trench = models.CharField(max_length=100, blank=True)
    layer = models.CharField(max_length=100, blank=True)
    manual_description = models.TextField(blank=True)
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)

    class Meta:
        ordering = ("site__name", "-created_at")

    def clean(self):
        if self.work_unit_id and self.site_id and self.work_unit.site_id != self.site_id:
            raise ValidationError("Selected work unit must belong to the same site as find spot.")

        if (
            self.context_locus_id
            and self.site_id
            and self.context_locus.site_id != self.site_id
        ):
            raise ValidationError(
                "Selected context/locus must belong to the same site as find spot."
            )

        if (
            self.work_unit_id
            and self.context_locus_id
            and self.context_locus.work_unit_id != self.work_unit_id
        ):
            raise ValidationError(
                "Selected context/locus must belong to the selected work unit."
            )

        if self.input_method == self.InputMethod.QR and not self.qr_value:
            raise ValidationError("qr_value is required when input_method is QR.")

        if self.input_method == self.InputMethod.MANUAL and not self.manual_description:
            raise ValidationError(
                "manual_description is required when input_method is MANUAL."
            )

    def __str__(self):
        location = self.spot_code or self.title or (
            self.manual_description if self.manual_description else self.qr_value
        )
        return f"{self.site.site_code} - {location or self.id}"


class QrTag(BaseModel):
    class TargetType(models.TextChoices):
        UNIT = "UNIT", "Unit"
        CONTEXT_LOCUS = "CONTEXT_LOCUS", "Context / Locus"
        FIND_SPOT = "FIND_SPOT", "Find Spot"

    site = models.ForeignKey(
        ExcavationSite,
        related_name="qr_tags",
        on_delete=models.PROTECT,
    )
    work_unit = models.ForeignKey(
        WorkUnit,
        related_name="qr_tags",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    context_locus = models.ForeignKey(
        ContextLocus,
        related_name="qr_tags",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    find_spot = models.ForeignKey(
        FindSpot,
        related_name="qr_tags",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    target_type = models.CharField(max_length=30, choices=TargetType.choices)
    qr_value = models.CharField(max_length=255, unique=True)
    label = models.CharField(max_length=120)
    description = models.CharField(max_length=255, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("site__name", "target_type", "label", "qr_value")

    def clean(self):
        related_site_ids = {
            value
            for value in (
                self.work_unit.site_id if self.work_unit_id else None,
                self.context_locus.site_id if self.context_locus_id else None,
                self.find_spot.site_id if self.find_spot_id else None,
            )
            if value is not None
        }
        if self.site_id and related_site_ids and related_site_ids != {self.site_id}:
            raise ValidationError("QR tag relations must belong to the same site.")

        if self.target_type == self.TargetType.UNIT and not self.work_unit_id:
            raise ValidationError("work_unit is required for UNIT QR tags.")

        if (
            self.target_type == self.TargetType.CONTEXT_LOCUS
            and not self.context_locus_id
        ):
            raise ValidationError("context_locus is required for CONTEXT_LOCUS QR tags.")

        if self.target_type == self.TargetType.FIND_SPOT and not self.find_spot_id:
            raise ValidationError("find_spot is required for FIND_SPOT QR tags.")

        if (
            self.context_locus_id
            and self.work_unit_id
            and self.context_locus.work_unit_id != self.work_unit_id
        ):
            raise ValidationError(
                "Selected context/locus must belong to the selected work unit."
            )

        if (
            self.find_spot_id
            and self.work_unit_id
            and self.find_spot.work_unit_id
            and self.find_spot.work_unit_id != self.work_unit_id
        ):
            raise ValidationError("Selected find spot must belong to the selected work unit.")

        if (
            self.find_spot_id
            and self.context_locus_id
            and self.find_spot.context_locus_id
            and self.find_spot.context_locus_id != self.context_locus_id
        ):
            raise ValidationError(
                "Selected find spot must belong to the selected context/locus."
            )

    def __str__(self):
        return f"{self.site.site_code} - {self.label}"
