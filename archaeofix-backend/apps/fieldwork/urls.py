from django.urls import path
from rest_framework.routers import DefaultRouter

from .views import (
	ContextLocusViewSet,
	ExcavationAccessRequestView,
	ExcavationSiteViewSet,
	FindSpotViewSet,
	QrTagViewSet,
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
router.register("context-loci", ContextLocusViewSet, basename="context-locus")
router.register("find-spots", FindSpotViewSet, basename="find-spot")
router.register("qr-tags", QrTagViewSet, basename="qr-tag")

urlpatterns = [
	path(
		"site-access-requests/",
		ExcavationAccessRequestView.as_view(),
		name="excavation-access-request",
	),
] + router.urls
