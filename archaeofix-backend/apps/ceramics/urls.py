from rest_framework.routers import DefaultRouter

from .views import CeramicFragmentViewSet, FragmentActivityViewSet, FragmentImageViewSet

router = DefaultRouter()
router.register("fragments", CeramicFragmentViewSet, basename="fragment")
router.register("fragment-images", FragmentImageViewSet, basename="fragment-image")
router.register("fragment-activities", FragmentActivityViewSet, basename="fragment-activity")

urlpatterns = router.urls
