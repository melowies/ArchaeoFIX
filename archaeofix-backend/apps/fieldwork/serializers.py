from rest_framework import serializers

from .models import ExcavationSite, FindSpot, Team, WorkUnit, WorkUnitAssignment


class ExcavationSiteSerializer(serializers.ModelSerializer):
    class Meta:
        model = ExcavationSite
        fields = (
            "id",
            "site_code",
            "name",
            "description",
            "created_at",
            "updated_at",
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
            "sector",
            "trench",
            "layer",
            "context_code",
            "qr_value",
            "description",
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


class FindSpotSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    work_unit_code = serializers.CharField(source="work_unit.unit_code", read_only=True)

    class Meta:
        model = FindSpot
        fields = (
            "id",
            "site",
            "site_code",
            "work_unit",
            "work_unit_code",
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

        if input_method == FindSpot.InputMethod.QR and not qr_value:
            raise serializers.ValidationError({"qr_value": "This field is required for QR input."})

        if input_method == FindSpot.InputMethod.MANUAL and not manual_description:
            raise serializers.ValidationError(
                {"manual_description": "This field is required for MANUAL input."}
            )

        return attrs
