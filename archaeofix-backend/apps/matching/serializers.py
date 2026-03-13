from rest_framework import serializers

from .models import FragmentEmbedding, MatchSuggestion


class FragmentEmbeddingSerializer(serializers.ModelSerializer):
    fragment_code = serializers.CharField(source="fragment.fragment_code", read_only=True)

    class Meta:
        model = FragmentEmbedding
        fields = (
            "id",
            "fragment",
            "fragment_code",
            "status",
            "model_name",
            "model_version",
            "task_id",
            "generated_at",
            "metadata",
            "last_error",
            "created_at",
            "updated_at",
        )


class MatchSuggestionSerializer(serializers.ModelSerializer):
    fragment_code = serializers.CharField(source="fragment.fragment_code", read_only=True)
    candidate_fragment_code = serializers.CharField(
        source="candidate_fragment.fragment_code",
        read_only=True,
    )
    candidate_fragment_title = serializers.CharField(
        source="candidate_fragment.title",
        read_only=True,
    )
    reviewed_by_email = serializers.EmailField(source="reviewed_by.email", read_only=True)

    class Meta:
        model = MatchSuggestion
        fields = (
            "id",
            "fragment",
            "fragment_code",
            "candidate_fragment",
            "candidate_fragment_code",
            "candidate_fragment_title",
            "similarity_score",
            "rank",
            "status",
            "reasoning",
            "reviewed_by",
            "reviewed_by_email",
            "reviewed_at",
            "metadata",
            "created_at",
            "updated_at",
        )
