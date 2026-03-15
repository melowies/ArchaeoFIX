from rest_framework.routers import DefaultRouter

from .views import (
	ExcavationSiteViewSet,
	FindSpotViewSet,
	TeamViewSet,
	WorkUnitAssignmentViewSet,
	WorkUnitViewSet,
)

router = DefaultRouter()
router.register("sites", ExcavationSiteViewSet, basename="excavation-site")
router.register("teams", TeamViewSet, basename="team")
router.register("work-units", WorkUnitViewSet, basename="work-unit")
router.register(
	"work-unit-assignments",
	WorkUnitAssignmentViewSet,
	basename="work-unit-assignment",
)
router.register("find-spots", FindSpotViewSet, basename="find-spot")

urlpatterns = router.urls
