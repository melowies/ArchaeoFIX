from rest_framework.routers import DefaultRouter

from .views import ExcavationSiteViewSet, FindSpotViewSet, QRTagViewSet

router = DefaultRouter()
router.register("sites", ExcavationSiteViewSet, basename="excavation-site")
router.register("find-spots", FindSpotViewSet, basename="find-spot")
router.register("qr-tags", QRTagViewSet, basename="qr-tag")

urlpatterns = router.urls
