from django.utils import timezone
from rest_framework import serializers

from .models import (
    ContextLocus,
    ExcavationSite,
    FindSpot,
    PermitRenewalRequest,
    QrTag,
    Team,
    WorkUnit,
    WorkUnitAssignment,
)
from .services import get_effective_site_status, is_site_permit_expiring_soon


class ExcavationSiteSerializer(serializers.ModelSerializer):
    created_by_email = serializers.EmailField(source="created_by.email", read_only=True)
    approved_by_email = serializers.EmailField(source="approved_by.email", read_only=True)
    is_permit_expiring_soon = serializers.SerializerMethodField()

    class Meta:
        model = ExcavationSite
        fields = (
            "id",
            "site_code",
            "name",
            "description",
            "status",
            "permit_number",
            "permit_file",
            "permit_start_date",
            "permit_end_date",
            "is_permit_expiring_soon",
            "created_by",
            "created_by_email",
            "approved_by",
            "approved_by_email",
            "approved_at",
            "rejection_reason",
            "created_at",
            "updated_at",
        )

    def get_is_permit_expiring_soon(self, obj):
        return is_site_permit_expiring_soon(obj)

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data["status"] = get_effective_site_status(instance)
        return data

    def validate(self, attrs):
        permit_start_date = attrs.get("permit_start_date")
        if permit_start_date is None and self.instance is not None:
            permit_start_date = self.instance.permit_start_date

        permit_end_date = attrs.get("permit_end_date")
        if permit_end_date is None and self.instance is not None:
            permit_end_date = self.instance.permit_end_date

        status = attrs.get("status")
        if status is None and self.instance is not None:
            status = self.instance.status

        approved_by = attrs.get("approved_by")
        if approved_by is None and self.instance is not None:
            approved_by = self.instance.approved_by

        approved_at = attrs.get("approved_at")
        if approved_at is None and self.instance is not None:
            approved_at = self.instance.approved_at

        if permit_start_date and permit_end_date and permit_end_date < permit_start_date:
            raise serializers.ValidationError(
                {
                    "permit_end_date": (
                        "permit_end_date cannot be earlier than permit_start_date."
                    )
                }
            )

        if bool(approved_by) != bool(approved_at):
            raise serializers.ValidationError(
                {"approved_at": "approved_by and approved_at must be set together."}
            )

        if (
            status == ExcavationSite.Status.ACTIVE
            and permit_end_date
            and permit_end_date < timezone.localdate()
        ):
            raise serializers.ValidationError(
                {"status": "A site with an expired permit cannot remain ACTIVE."}
            )

        return attrs


class ExcavationAccessRequestSerializer(serializers.ModelSerializer):
    requester_email = serializers.EmailField(
        required=False,
        allow_blank=True,
        write_only=True,
    )
    requester_name = serializers.CharField(required=False, allow_blank=True, write_only=True)

    class Meta:
        model = ExcavationSite
        fields = (
            "id",
            "site_code",
            "name",
            "requester_email",
            "requester_name",
            "permit_number",
            "permit_file",
            "permit_start_date",
            "permit_end_date",
            "status",
            "created_at",
        )
        read_only_fields = ("id", "status", "created_at")

    def validate_site_code(self, value):
        site_code = value.strip().upper()
        if not site_code:
            raise serializers.ValidationError("Site code cannot be blank.")
        if ExcavationSite.objects.filter(site_code__iexact=site_code).exists():
            raise serializers.ValidationError(
                "An excavation site with this code already exists."
            )
        return site_code

    def validate_name(self, value):
        name = value.strip()
        if not name:
            raise serializers.ValidationError("Excavation site name cannot be blank.")
        return name

    def validate_permit_number(self, value):
        permit_number = value.strip()
        if not permit_number:
            raise serializers.ValidationError("Permit number cannot be blank.")
        return permit_number

    def validate(self, attrs):
        permit_start_date = attrs.get("permit_start_date")
        permit_end_date = attrs.get("permit_end_date")
        if permit_start_date and permit_end_date and permit_end_date < permit_start_date:
            raise serializers.ValidationError(
                {"permit_end_date": "permit_end_date cannot be earlier than permit_start_date."}
            )
        return attrs

    def create(self, validated_data):
        requester_email = validated_data.pop("requester_email", "").strip()
        requester_name = validated_data.pop("requester_name", "").strip()
        requester_label = " ".join(
            part
            for part in (
                requester_name,
                f"<{requester_email}>" if requester_email else "",
            )
            if part
        )
        description = (
            f"Self-service excavation access request submitted by {requester_label}."
            if requester_label
            else "Self-service excavation access request submitted from the mobile app."
        )
        return ExcavationSite.objects.create(
            **validated_data,
            description=description,
            status=ExcavationSite.Status.PENDING_APPROVAL,
        )


class TeamSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.site_code", read_only=True)

    class Meta:
        model = Team
        fields = (
            "id",
            "site",
            "site_code",
            "name",
            "description",
            "is_active",
            "created_at",
            "updated_at",
        )


class WorkUnitSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    team_name = serializers.CharField(source="team.name", read_only=True)

    class Meta:
        model = WorkUnit
        fields = (
            "id",
            "site",
            "site_code",
            "team",
            "team_name",
            "unit_code",
            "title",
            "sector",
            "trench",
            "layer",
            "context_code",
            "qr_value",
            "description",
            "center_latitude",
            "center_longitude",
            "boundary_points",
            "status",
            "is_active",
            "created_at",
            "updated_at",
        )

    def validate(self, attrs):
        site = attrs.get("site") or getattr(self.instance, "site", None)
        team = attrs.get("team") or getattr(self.instance, "team", None)
        if site and team and team.site_id != site.id:
            raise serializers.ValidationError(
                {"team": "Selected team must belong to the selected site."}
            )
        return attrs


class WorkUnitAssignmentSerializer(serializers.ModelSerializer):
    work_unit_code = serializers.CharField(source="work_unit.unit_code", read_only=True)
    user_email = serializers.EmailField(source="user.email", read_only=True)

    class Meta:
        model = WorkUnitAssignment
        fields = (
            "id",
            "work_unit",
            "work_unit_code",
            "user",
            "user_email",
            "assignment_role",
            "is_active",
            "assigned_at",
            "created_at",
            "updated_at",
        )

    def validate(self, attrs):
        from apps.accounts.models import SiteMembership

        work_unit = attrs.get("work_unit") or getattr(self.instance, "work_unit", None)
        user = attrs.get("user") or getattr(self.instance, "user", None)

        if (
            work_unit
            and user
            and not SiteMembership.objects.filter(
                user=user,
                site=work_unit.site,
                is_active=True,
            ).exists()
        ):
            raise serializers.ValidationError(
                {"user": "User must have an active site membership for this work unit site."}
            )

        return attrs


class ContextLocusSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    work_unit_code = serializers.CharField(source="work_unit.unit_code", read_only=True)

    class Meta:
        model = ContextLocus
        fields = (
            "id",
            "site",
            "site_code",
            "work_unit",
            "work_unit_code",
            "code",
            "title",
            "description",
            "created_at",
            "updated_at",
        )

    def validate(self, attrs):
        site = attrs.get("site") or getattr(self.instance, "site", None)
        work_unit = attrs.get("work_unit") or getattr(self.instance, "work_unit", None)

        if site and work_unit and work_unit.site_id != site.id:
            raise serializers.ValidationError(
                {"work_unit": "Selected work unit must belong to the selected site."}
            )

        return attrs


class FindSpotSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    work_unit_code = serializers.CharField(source="work_unit.unit_code", read_only=True)
    context_locus_code = serializers.CharField(
        source="context_locus.code",
        read_only=True,
    )

    class Meta:
        model = FindSpot
        fields = (
            "id",
            "site",
            "site_code",
            "work_unit",
            "work_unit_code",
            "context_locus",
            "context_locus_code",
            "spot_code",
            "title",
            "operational_note",
            "input_method",
            "qr_value",
            "sector",
            "trench",
            "layer",
            "manual_description",
            "latitude",
            "longitude",
            "created_at",
            "updated_at",
        )

    def validate(self, attrs):
        site = attrs.get("site") or getattr(self.instance, "site", None)
        work_unit = attrs.get("work_unit") or getattr(self.instance, "work_unit", None)
        context_locus = attrs.get("context_locus") or getattr(
            self.instance,
            "context_locus",
            None,
        )
        input_method = attrs.get("input_method") or getattr(self.instance, "input_method", None)
        qr_value = attrs.get("qr_value")
        if qr_value is None and self.instance is not None:
            qr_value = self.instance.qr_value
        manual_description = attrs.get("manual_description")
        if manual_description is None and self.instance is not None:
            manual_description = self.instance.manual_description

        if site and work_unit and work_unit.site_id != site.id:
            raise serializers.ValidationError(
                {"work_unit": "Selected work unit must belong to the selected site."}
            )

        if site and context_locus and context_locus.site_id != site.id:
            raise serializers.ValidationError(
                {
                    "context_locus": (
                        "Selected context/locus must belong to the selected site."
                    )
                }
            )

        if work_unit and context_locus and context_locus.work_unit_id != work_unit.id:
            raise serializers.ValidationError(
                {
                    "context_locus": (
                        "Selected context/locus must belong to the selected work unit."
                    )
                }
            )

        if input_method == FindSpot.InputMethod.QR and not qr_value:
            raise serializers.ValidationError({"qr_value": "This field is required for QR input."})

        if input_method == FindSpot.InputMethod.MANUAL and not manual_description:
            raise serializers.ValidationError(
                {"manual_description": "This field is required for MANUAL input."}
            )

        return attrs


class QrTagSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    work_unit_code = serializers.CharField(source="work_unit.unit_code", read_only=True)
    context_locus_code = serializers.CharField(
        source="context_locus.code",
        read_only=True,
    )
    find_spot_code = serializers.CharField(source="find_spot.spot_code", read_only=True)

    class Meta:
        model = QrTag
        fields = (
            "id",
            "site",
            "site_code",
            "work_unit",
            "work_unit_code",
            "context_locus",
            "context_locus_code",
            "find_spot",
            "find_spot_code",
            "target_type",
            "qr_value",
            "label",
            "description",
            "is_active",
            "created_at",
            "updated_at",
        )


class PermitRenewalRequestSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    requested_by_email = serializers.EmailField(source="requested_by.email", read_only=True)

    class Meta:
        model = PermitRenewalRequest
        fields = (
            "id",
            "site",
            "site_code",
            "requested_by",
            "requested_by_email",
            "note",
            "supporting_file",
            "status",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("requested_by",)
