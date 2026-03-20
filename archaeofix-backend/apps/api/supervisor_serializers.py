from rest_framework import serializers

from apps.accounts.models import Role
from apps.fieldwork.models import Team, WorkUnit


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
    status = serializers.ChoiceField(choices=WorkUnit.Status.choices, required=False)

    def validate(self, attrs):
        if not attrs:
            raise serializers.ValidationError("At least one field must be provided.")
        return attrs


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
