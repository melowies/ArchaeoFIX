from rest_framework import serializers

from apps.accounts.models import Role
from apps.ceramics.models import CeramicFragment
from apps.matching.models import AIMatchCandidate


class ExpertQueueQuerySerializer(serializers.Serializer):
    search = serializers.CharField(required=False, allow_blank=True)
    status = serializers.ChoiceField(
        required=False,
        choices=(
            ("pending", "Pending"),
            ("in_review", "In Review"),
            ("matched", "Matched"),
            ("needs_attention", "Needs Attention"),
        ),
    )
    priority = serializers.ChoiceField(
        required=False,
        choices=(
            ("high", "High"),
            ("medium", "Medium"),
            ("low", "Low"),
        ),
    )
    ai_only = serializers.BooleanField(required=False)


class ExpertActivityQuerySerializer(serializers.Serializer):
    date = serializers.DateField(required=False)
    date_from = serializers.DateField(required=False)
    date_to = serializers.DateField(required=False)
    person = serializers.CharField(required=False, allow_blank=True)
    role = serializers.ChoiceField(
        required=False,
        choices=(
            ("ALL", "All"),
            (Role.Name.FIELD_STAFF, "Field Staff"),
            (Role.Name.EXPERT_ARCHAEOLOGIST, "Expert Archaeologist"),
            ("EXPERT", "Expert"),
        ),
    )
    activity_type = serializers.CharField(required=False, allow_blank=True)
    unit_code = serializers.CharField(required=False, allow_blank=True)

    def validate(self, attrs):
        date_value = attrs.get("date")
        date_from = attrs.get("date_from")
        date_to = attrs.get("date_to")

        if date_value and (date_from or date_to):
            raise serializers.ValidationError(
                "Use either a single date or a date range, not both."
            )

        if date_from and date_to and date_from > date_to:
            raise serializers.ValidationError(
                {"date_to": "End date must be on or after the start date."}
            )

        if attrs.get("role") == "EXPERT":
            attrs["role"] = Role.Name.EXPERT_ARCHAEOLOGIST

        return attrs


class ExpertMatchExplorerQuerySerializer(serializers.Serializer):
    mode = serializers.ChoiceField(
        required=False,
        choices=(
            ("ai", "AI Suggestions"),
            ("manual", "Manual Search"),
        ),
        default="ai",
    )
    search = serializers.CharField(required=False, allow_blank=True)
    site = serializers.IntegerField(required=False, min_value=1)
    unit = serializers.IntegerField(required=False, min_value=1)
    material = serializers.CharField(required=False, allow_blank=True)
    context = serializers.CharField(required=False, allow_blank=True)
    date_from = serializers.DateField(required=False)
    date_to = serializers.DateField(required=False)

    def validate(self, attrs):
        date_from = attrs.get("date_from")
        date_to = attrs.get("date_to")
        if date_from and date_to and date_from > date_to:
            raise serializers.ValidationError(
                {"date_to": "End date must be on or after the start date."}
            )
        return attrs


class ExpertComparisonQuerySerializer(serializers.Serializer):
    candidate_id = serializers.PrimaryKeyRelatedField(
        queryset=AIMatchCandidate.objects.select_related(
            "source_fragment",
            "candidate_fragment",
            "surfaced_by",
        ),
        required=False,
    )
    candidate_fragment_id = serializers.PrimaryKeyRelatedField(
        queryset=CeramicFragment.objects.select_related(
            "site",
            "work_unit",
            "find_spot",
            "find_spot__context_locus",
            "created_by",
            "current_reviewer",
        ),
        source="candidate_fragment",
        required=False,
    )

    def validate(self, attrs):
        if not attrs.get("candidate_id") and not attrs.get("candidate_fragment"):
            raise serializers.ValidationError(
                "Provide either candidate_id or candidate_fragment_id."
            )
        return attrs


class ExpertDecisionSerializer(serializers.Serializer):
    candidate_id = serializers.PrimaryKeyRelatedField(
        queryset=AIMatchCandidate.objects.select_related(
            "source_fragment",
            "candidate_fragment",
            "surfaced_by",
        ),
        required=False,
    )
    candidate_fragment_id = serializers.PrimaryKeyRelatedField(
        queryset=CeramicFragment.objects.select_related(
            "site",
            "work_unit",
            "find_spot",
            "find_spot__context_locus",
            "created_by",
            "current_reviewer",
        ),
        source="candidate_fragment",
        required=False,
    )
    decision = serializers.ChoiceField(
        choices=(
            ("ACCEPT", "Accept"),
            ("REJECT", "Reject"),
            ("NEEDS_MORE_REVIEW", "Needs More Review"),
        )
    )
    note = serializers.CharField(required=False, allow_blank=True, allow_null=True)

    def validate(self, attrs):
        if not attrs.get("candidate_id") and not attrs.get("candidate_fragment"):
            raise serializers.ValidationError(
                "Provide either candidate_id or candidate_fragment_id."
            )
        return attrs
