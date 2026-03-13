from rest_framework.routers import DefaultRouter

from .views import CeramicFragmentViewSet, FragmentImageViewSet

router = DefaultRouter()
router.register("fragments", CeramicFragmentViewSet, basename="fragment")
router.register("fragment-images", FragmentImageViewSet, basename="fragment-image")

urlpatterns = router.urls
