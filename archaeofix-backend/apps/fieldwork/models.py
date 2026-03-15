from django.core.exceptions import ValidationError
from django.db import models
from django.utils import timezone

from apps.common.models import BaseModel


class ExcavationSite(BaseModel):
    site_code = models.CharField(max_length=50, unique=True)
    name = models.CharField(max_length=200)
    description = models.TextField(blank=True)

    class Meta:
        ordering = ("name",)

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
    sector = models.CharField(max_length=100)
    trench = models.CharField(max_length=100)
    layer = models.CharField(max_length=100)
    context_code = models.CharField(max_length=100)
    qr_value = models.CharField(max_length=255, unique=True)
    description = models.TextField(blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("site__name", "unit_code")

    def clean(self):
        if self.team_id and self.site_id and self.team.site_id != self.site_id:
            raise ValidationError("Selected team must belong to the same site as the work unit.")

    def __str__(self):
        return self.unit_code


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

    def __str__(self):
        return f"{self.work_unit.unit_code} - {self.user.email} ({self.assignment_role})"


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

        if self.input_method == self.InputMethod.QR and not self.qr_value:
            raise ValidationError("qr_value is required when input_method is QR.")

        if self.input_method == self.InputMethod.MANUAL and not self.manual_description:
            raise ValidationError(
                "manual_description is required when input_method is MANUAL."
            )

    def __str__(self):
        location = self.manual_description if self.manual_description else self.qr_value
        return f"{self.site.site_code} - {location or self.id}"
