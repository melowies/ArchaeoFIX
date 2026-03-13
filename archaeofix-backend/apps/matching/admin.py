from django.contrib import admin

from .models import FragmentEmbedding, MatchSuggestion


@admin.register(FragmentEmbedding)
class FragmentEmbeddingAdmin(admin.ModelAdmin):
    list_display = ("fragment", "status", "model_name", "generated_at", "updated_at")
    list_filter = ("status", "model_name")
    search_fields = ("fragment__fragment_code", "task_id", "model_name", "model_version")


@admin.register(MatchSuggestion)
class MatchSuggestionAdmin(admin.ModelAdmin):
    list_display = ("fragment", "candidate_fragment", "similarity_score", "rank", "status")
    list_filter = ("status",)
    search_fields = ("fragment__fragment_code", "candidate_fragment__fragment_code")
