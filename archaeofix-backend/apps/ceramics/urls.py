from rest_framework.routers import DefaultRouter

from .views import (
    BrokenEdgeCandidateViewSet,
    CeramicFragmentViewSet,
    FragmentActivityViewSet,
    FragmentImageViewSet,
)

router = DefaultRouter()
router.register("fragments", CeramicFragmentViewSet, basename="fragment")
router.register("fragment-images", FragmentImageViewSet, basename="fragment-image")
router.register("fragment-activities", FragmentActivityViewSet, basename="fragment-activity")
router.register(
    "broken-edge-candidates",
    BrokenEdgeCandidateViewSet,
    basename="broken-edge-candidate",
)

urlpatterns = router.urls
