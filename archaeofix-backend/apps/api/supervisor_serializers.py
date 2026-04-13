from django.utils.text import slugify
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers

from apps.accounts.models import Role
from apps.fieldwork.models import QrTag, Team, WorkUnit, normalize_work_unit_geometry


class SiteSwitchRequestSerializer(serializers.Serializer):
    membership_id = serializers.IntegerField()


class CurrentSiteInvitationCreateSerializer(serializers.Serializer):
    email = serializers.EmailField()
    role = serializers.ChoiceField(
        choices=(
            Role.Name.FIELD_STAFF,
            Role.Name.EXPERT_ARCHAEOLOGIST,
        )
    )
    team_id = serializers.PrimaryKeyRelatedField(
        queryset=Team.objects.select_related("site"),
        required=False,
        allow_null=True,
        source="team",
    )
    message = serializers.CharField(required=False, allow_blank=True)

    def validate_email(self, value):
        return value.strip().lower()


class TeamMemberUpdateSerializer(serializers.Serializer):
    role = serializers.ChoiceField(
        choices=(
            Role.Name.FIELD_STAFF,
            Role.Name.EXPERT_ARCHAEOLOGIST,
        ),
        required=False,
    )
    assignment_label = serializers.CharField(required=False, allow_blank=True, max_length=255)
    summary = serializers.CharField(required=False, allow_blank=True, max_length=255)
    responsibilities_notes = serializers.CharField(required=False, allow_blank=True)

    def validate(self, attrs):
        if not attrs:
            raise serializers.ValidationError("At least one field must be provided.")
        return attrs


class CurrentSiteUnitUpdateSerializer(serializers.Serializer):
    unit_code = serializers.CharField(required=False, max_length=120)
    sector = serializers.CharField(required=False, max_length=100)
    trench = serializers.CharField(required=False, max_length=100)
    layer = serializers.CharField(required=False, max_length=100)
    context_code = serializers.CharField(required=False, max_length=100)
    qr_value = serializers.CharField(required=False, max_length=255)
    title = serializers.CharField(required=False, max_length=200)
    description = serializers.CharField(required=False, allow_blank=True)
    center_latitude = serializers.DecimalField(
        max_digits=9,
        decimal_places=6,
        required=False,
        allow_null=True,
    )
    center_longitude = serializers.DecimalField(
        max_digits=9,
        decimal_places=6,
        required=False,
        allow_null=True,
    )
    boundary_points = serializers.JSONField(required=False)
    status = serializers.ChoiceField(choices=WorkUnit.Status.choices, required=False)

    def validate_qr_value(self, value):
        unit = self.context.get("unit")
        if value and _qr_value_in_use(value, unit=unit):
            raise serializers.ValidationError("A QR record with this value already exists.")
        return value

    def validate(self, attrs):
        if not attrs:
            raise serializers.ValidationError("At least one field must be provided.")
        _validate_unit_geometry_payload(attrs, unit=self.context.get("unit"))
        return attrs


def _qr_token(value):
    token = slugify(value).strip("-")
    return token or "unit"


def _qr_value_in_use(value, *, unit=None):
    work_units = WorkUnit.objects.filter(qr_value__iexact=value)
    if unit is not None:
        work_units = work_units.exclude(pk=unit.pk)
    if work_units.exists():
        return True

    qr_tags = QrTag.objects.filter(qr_value__iexact=value)
    if unit is not None:
        qr_tags = qr_tags.exclude(
            site=unit.site,
            target_type=QrTag.TargetType.UNIT,
            work_unit=unit,
        )
    return qr_tags.exists()


class CurrentSiteUnitCreateSerializer(serializers.Serializer):
    unit_code = serializers.CharField(max_length=120)
    title = serializers.CharField(max_length=200)
    team_id = serializers.PrimaryKeyRelatedField(
        queryset=Team.objects.filter(is_active=True).select_related("site"),
        source="team",
    )
    sector = serializers.CharField(max_length=100)
    trench = serializers.CharField(max_length=100)
    layer = serializers.CharField(max_length=100)
    context_code = serializers.CharField(max_length=100)
    description = serializers.CharField(required=False, allow_blank=True)
    center_latitude = serializers.DecimalField(
        max_digits=9,
        decimal_places=6,
        required=False,
        allow_null=True,
    )
    center_longitude = serializers.DecimalField(
        max_digits=9,
        decimal_places=6,
        required=False,
        allow_null=True,
    )
    boundary_points = serializers.JSONField(required=False)
    status = serializers.ChoiceField(
        choices=WorkUnit.Status.choices,
        required=False,
        default=WorkUnit.Status.ACTIVE,
    )
    qr_value = serializers.CharField(required=False, allow_blank=True, max_length=255)

    def validate_team_id(self, value):
        site = self.context.get("site")
        if site is not None and value.site_id != site.id:
            raise serializers.ValidationError(
                "Select an active team from the current site."
            )
        return value

    def validate_unit_code(self, value):
        if WorkUnit.objects.filter(unit_code__iexact=value).exists():
            raise serializers.ValidationError("A unit with this code already exists.")
        return value

    def validate_qr_value(self, value):
        if value and _qr_value_in_use(value):
            raise serializers.ValidationError("A QR record with this value already exists.")
        return value

    def validate(self, attrs):
        _validate_unit_geometry_payload(attrs)
        return attrs

    def _generate_qr_value(self, site, validated_data):
        base = "qr:{site}:{trench}:{layer}:{context}".format(
            site=_qr_token(site.site_code),
            trench=_qr_token(validated_data["trench"]),
            layer=_qr_token(validated_data["layer"]),
            context=_qr_token(validated_data["context_code"]),
        )
        candidate = base
        suffix = 2
        while _qr_value_in_use(candidate):
            candidate = f"{base}:{suffix}"
            suffix += 1
        return candidate

    def create(self, validated_data):
        site = self.context["site"]
        qr_value = validated_data.pop("qr_value", "")
        if not qr_value:
            qr_value = self._generate_qr_value(site, validated_data)

        unit = WorkUnit(site=site, qr_value=qr_value, **validated_data)
        unit.full_clean()
        unit.save()
        return unit


def _validate_unit_geometry_payload(attrs, *, unit=None):
    center_latitude = attrs.get(
        "center_latitude",
        getattr(unit, "center_latitude", None) if unit is not None else None,
    )
    center_longitude = attrs.get(
        "center_longitude",
        getattr(unit, "center_longitude", None) if unit is not None else None,
    )
    boundary_points = attrs.get(
        "boundary_points",
        getattr(unit, "boundary_points", []) if unit is not None else [],
    )

    try:
        (
            normalized_center_latitude,
            normalized_center_longitude,
            normalized_boundary_points,
        ) = normalize_work_unit_geometry(
            center_latitude,
            center_longitude,
            boundary_points,
        )
    except DjangoValidationError as error:
        if hasattr(error, "message_dict"):
            raise serializers.ValidationError(error.message_dict) from error
        raise serializers.ValidationError(error.messages) from error

    if "center_latitude" in attrs:
        attrs["center_latitude"] = normalized_center_latitude
    if "center_longitude" in attrs:
        attrs["center_longitude"] = normalized_center_longitude
    if "boundary_points" in attrs:
        attrs["boundary_points"] = normalized_boundary_points


class AssignMembersSerializer(serializers.Serializer):
    membership_ids = serializers.ListField(
        child=serializers.IntegerField(min_value=1),
        allow_empty=True,
    )

    def validate_membership_ids(self, value):
        seen = set()
        deduplicated = []
        for membership_id in value:
            if membership_id in seen:
                continue
            seen.add(membership_id)
            deduplicated.append(membership_id)
        return deduplicated


class UnassignMemberSerializer(serializers.Serializer):
    membership_id = serializers.IntegerField(min_value=1)


class PermitUploadSerializer(serializers.Serializer):
    permit_number = serializers.CharField(max_length=100)
    permit_start_date = serializers.DateField()
    permit_end_date = serializers.DateField()
    permit_file = serializers.FileField()

    def validate(self, attrs):
        if attrs["permit_end_date"] < attrs["permit_start_date"]:
            raise serializers.ValidationError(
                {"permit_end_date": "permit_end_date cannot be earlier than permit_start_date."}
            )
        return attrs


class PermitRenewalRequestCreateSerializer(serializers.Serializer):
    note = serializers.CharField()
    supporting_file = serializers.FileField(required=False, allow_null=True)
