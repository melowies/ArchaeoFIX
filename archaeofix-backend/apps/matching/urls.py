from django.urls import path

from .views import FragmentMatchSuggestionListView, TriggerEmbeddingGenerationView

urlpatterns = [
    path(
        "fragments/<uuid:fragment_id>/generate-embedding/",
        TriggerEmbeddingGenerationView.as_view(),
        name="generate-fragment-embedding",
    ),
    path(
        "fragments/<uuid:fragment_id>/suggestions/",
        FragmentMatchSuggestionListView.as_view(),
        name="fragment-match-suggestions",
    ),
]
