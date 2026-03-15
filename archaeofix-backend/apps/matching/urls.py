from rest_framework.routers import DefaultRouter

from .views import (
    AIMatchCandidateViewSet,
    ExpertReviewViewSet,
    FragmentEmbeddingViewSet,
    ManualMatchViewSet,
)

router = DefaultRouter()
router.register("fragment-embeddings", FragmentEmbeddingViewSet, basename="fragment-embedding")
router.register("ai-match-candidates", AIMatchCandidateViewSet, basename="ai-match-candidate")
router.register("expert-reviews", ExpertReviewViewSet, basename="expert-review")
router.register("manual-matches", ManualMatchViewSet, basename="manual-match")

urlpatterns = router.urls
