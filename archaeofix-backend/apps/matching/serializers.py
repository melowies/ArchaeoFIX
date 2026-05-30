from rest_framework import serializers

from .models import AIMatchCandidate, ExpertReview, FragmentEmbedding, ManualMatch


class FragmentEmbeddingSerializer(serializers.ModelSerializer):
    fragment_code = serializers.CharField(source="fragment.fragment_code", read_only=True)

    class Meta:
        model = FragmentEmbedding
        fields = (
            "id",
            "fragment",
            "fragment_code",
            "model_name",
            "vector_data",
            "created_at",
            "updated_at",
        )


class AIMatchCandidateSerializer(serializers.ModelSerializer):
    source_fragment_code = serializers.CharField(
        source="source_fragment.fragment_code", read_only=True
    )
    candidate_fragment_code = serializers.CharField(
        source="candidate_fragment.fragment_code", read_only=True
    )
    surfaced_by_email = serializers.EmailField(source="surfaced_by.email", read_only=True)

    class Meta:
        model = AIMatchCandidate
        fields = (
            "id",
            "source_fragment",
            "source_fragment_code",
            "candidate_fragment",
            "candidate_fragment_code",
            "score",
            "merge_score",
            "confidence",
            "reconstruction_score",
            "suggestion_source",
            "surfaced_by",
            "surfaced_by_email",
            "rank_order",
            "reason",
            "suggestion_status",
            "pipeline_status",
            "pipeline_version",
            "pipeline_payload",
            "reconstruction_preview",
            "generated_at",
            "created_at",
            "updated_at",
        )


class ExpertReviewSerializer(serializers.ModelSerializer):
    candidate_source_fragment_code = serializers.CharField(
        source="candidate.source_fragment.fragment_code", read_only=True
    )
    candidate_fragment_code = serializers.CharField(
        source="candidate.candidate_fragment.fragment_code", read_only=True
    )
    expert_user_email = serializers.EmailField(source="expert_user.email", read_only=True)

    class Meta:
        model = ExpertReview
        fields = (
            "id",
            "candidate",
            "candidate_source_fragment_code",
            "candidate_fragment_code",
            "expert_user",
            "expert_user_email",
            "decision",
            "note",
            "reviewed_at",
            "created_at",
            "updated_at",
        )


class ManualMatchSerializer(serializers.ModelSerializer):
    fragment_a_code = serializers.CharField(source="fragment_a.fragment_code", read_only=True)
    fragment_b_code = serializers.CharField(source="fragment_b.fragment_code", read_only=True)
    expert_user_email = serializers.EmailField(source="expert_user.email", read_only=True)

    class Meta:
        model = ManualMatch
        fields = (
            "id",
            "fragment_a",
            "fragment_a_code",
            "fragment_b",
            "fragment_b_code",
            "expert_user",
            "expert_user_email",
            "note",
            "is_active",
            "created_at",
            "updated_at",
        )
