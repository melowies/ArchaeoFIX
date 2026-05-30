from rest_framework import viewsets
from rest_framework.filters import OrderingFilter, SearchFilter

from apps.common.permissions import IsAuthenticatedReadOnlyOrReferenceManager

from .models import AIMatchCandidate, ExpertReview, FragmentEmbedding, ManualMatch
from .serializers import (
    AIMatchCandidateSerializer,
    ExpertReviewSerializer,
    FragmentEmbeddingSerializer,
    ManualMatchSerializer,
)


class FragmentEmbeddingViewSet(viewsets.ModelViewSet):
    serializer_class = FragmentEmbeddingSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("fragment__fragment_code", "model_name")
    ordering_fields = ("created_at", "updated_at")

    def get_queryset(self):
        queryset = FragmentEmbedding.objects.select_related("fragment")
        fragment_id = self.request.query_params.get("fragment")
        model_name = self.request.query_params.get("model_name")

        if fragment_id:
            queryset = queryset.filter(fragment_id=fragment_id)
        if model_name:
            queryset = queryset.filter(model_name=model_name)

        return queryset


class AIMatchCandidateViewSet(viewsets.ModelViewSet):
    serializer_class = AIMatchCandidateSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "source_fragment__fragment_code",
        "candidate_fragment__fragment_code",
        "reason",
        "pipeline_status",
        "pipeline_version",
    )
    ordering_fields = (
        "generated_at",
        "rank_order",
        "score",
        "merge_score",
        "confidence",
        "reconstruction_score",
    )

    def get_queryset(self):
        queryset = AIMatchCandidate.objects.select_related(
            "source_fragment",
            "candidate_fragment",
            "surfaced_by",
        )
        source_fragment_id = self.request.query_params.get("source_fragment")
        suggestion_status = self.request.query_params.get("suggestion_status")
        suggestion_source = self.request.query_params.get("suggestion_source")
        surfaced_by_id = self.request.query_params.get("surfaced_by")
        pipeline_status = self.request.query_params.get("pipeline_status")

        if source_fragment_id:
            queryset = queryset.filter(source_fragment_id=source_fragment_id)
        if suggestion_status:
            queryset = queryset.filter(suggestion_status=suggestion_status)
        if suggestion_source:
            queryset = queryset.filter(suggestion_source=suggestion_source)
        if surfaced_by_id:
            queryset = queryset.filter(surfaced_by_id=surfaced_by_id)
        if pipeline_status:
            queryset = queryset.filter(pipeline_status=pipeline_status)

        return queryset


class ExpertReviewViewSet(viewsets.ModelViewSet):
    serializer_class = ExpertReviewSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "candidate__source_fragment__fragment_code",
        "candidate__candidate_fragment__fragment_code",
        "expert_user__email",
        "note",
    )
    ordering_fields = ("reviewed_at", "created_at", "updated_at")

    def get_queryset(self):
        queryset = ExpertReview.objects.select_related(
            "candidate",
            "candidate__source_fragment",
            "candidate__candidate_fragment",
            "expert_user",
        )
        candidate_id = self.request.query_params.get("candidate")
        expert_user_id = self.request.query_params.get("expert_user")

        if candidate_id:
            queryset = queryset.filter(candidate_id=candidate_id)
        if expert_user_id:
            queryset = queryset.filter(expert_user_id=expert_user_id)

        return queryset


class ManualMatchViewSet(viewsets.ModelViewSet):
    serializer_class = ManualMatchSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "fragment_a__fragment_code",
        "fragment_b__fragment_code",
        "expert_user__email",
        "note",
    )
    ordering_fields = ("created_at", "updated_at")

    def get_queryset(self):
        queryset = ManualMatch.objects.select_related("fragment_a", "fragment_b", "expert_user")
        expert_user_id = self.request.query_params.get("expert_user")
        is_active = self.request.query_params.get("is_active")

        if expert_user_id:
            queryset = queryset.filter(expert_user_id=expert_user_id)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")

        return queryset
