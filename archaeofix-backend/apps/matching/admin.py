from django.contrib import admin

from .models import (
    AIMatchCandidate,
    ExpertReview,
    ExpertReviewDecisionHistory,
    FragmentEmbedding,
    ManualMatch,
)


@admin.register(FragmentEmbedding)
class FragmentEmbeddingAdmin(admin.ModelAdmin):
    list_display = ("id", "fragment", "model_name", "created_at")
    search_fields = ("fragment__fragment_code", "model_name")


@admin.register(AIMatchCandidate)
class AIMatchCandidateAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "source_fragment",
        "candidate_fragment",
        "score",
        "merge_score",
        "confidence",
        "pipeline_status",
        "rank_order",
        "suggestion_status",
        "generated_at",
    )
    list_filter = ("suggestion_status", "pipeline_status", "suggestion_source")
    search_fields = (
        "source_fragment__fragment_code",
        "candidate_fragment__fragment_code",
        "reason",
    )


@admin.register(ExpertReview)
class ExpertReviewAdmin(admin.ModelAdmin):
    list_display = ("id", "candidate", "expert_user", "decision", "reviewed_at")
    list_filter = ("decision",)
    search_fields = ("expert_user__email",)


@admin.register(ExpertReviewDecisionHistory)
class ExpertReviewDecisionHistoryAdmin(admin.ModelAdmin):
    list_display = ("id", "candidate", "expert_user", "decision", "reviewed_at")
    list_filter = ("decision",)
    search_fields = ("expert_user__email",)


@admin.register(ManualMatch)
class ManualMatchAdmin(admin.ModelAdmin):
    list_display = ("id", "fragment_a", "fragment_b", "expert_user", "is_active")
    list_filter = ("is_active",)
    search_fields = ("fragment_a__fragment_code", "fragment_b__fragment_code", "expert_user__email")
