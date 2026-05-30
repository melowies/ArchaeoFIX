from django.urls import include, path

from .views import ApiRootView, HealthCheckView, MapTileProxyView
from .supervisor_views import (
    CurrentSiteInvitationsView,
    CurrentSitePermitRenewRequestView,
    CurrentSitePermitUploadView,
    CurrentSiteSettingsView,
    CurrentSiteTeamDetailView,
    CurrentSiteTeamView,
    CurrentSiteUnitAssignMembersView,
    CurrentSiteUnitDetailView,
    CurrentSiteUnitUnassignMemberView,
    CurrentSiteUnitsView,
    SiteMembershipsView,
    SiteSwitchView,
    SupervisorDashboardView,
)
from .field_staff_views import (
    CurrentSiteAssignedUnitsView,
    CurrentSiteFragmentBasicInfoView,
    CurrentSiteFragmentDetailView,
    CurrentSiteFragmentEditMenuSummaryView,
    CurrentSiteFragmentFieldNoteView,
    CurrentSiteFragmentLocationView,
    CurrentSiteFragmentPhotoDetailView,
    CurrentSiteFragmentPhotoReorderView,
    CurrentSiteFragmentPhotosView,
    CurrentSiteFragmentSaveDraftView,
    CurrentSiteFragmentSubmitForReviewView,
    CurrentSiteLocationOptionsView,
    CurrentSiteMyFragmentsView,
    CurrentSiteQrResolveView,
    FieldHomeView,
)
from .expert_views import (
    ExpertActivityView,
    ExpertBrokenEdgeCandidateReviewView,
    ExpertBrokenEdgeCandidatesView,
    ExpertCaseReviewView,
    ExpertComparisonView,
    ExpertDashboardView,
    ExpertDecisionView,
    ExpertMatchExplorerView,
    ExpertQueueView,
)

urlpatterns = [
    path("", ApiRootView.as_view(), name="api-root"),
    path("health/", HealthCheckView.as_view(), name="health-check"),
    path(
        "map/tiles/<int:z>/<int:x>/<int:y>.png",
        MapTileProxyView.as_view(),
        name="map-tile-proxy",
    ),
    path("auth/", include("apps.accounts.urls")),
    path("field/home/", FieldHomeView.as_view(), name="field-home"),
    path("expert/dashboard/", ExpertDashboardView.as_view(), name="expert-dashboard"),
    path("expert/queue/", ExpertQueueView.as_view(), name="expert-queue"),
    path("expert/activity/", ExpertActivityView.as_view(), name="expert-activity"),
    path(
        "expert/fragments/<int:fragment_id>/case-review/",
        ExpertCaseReviewView.as_view(),
        name="expert-case-review",
    ),
    path(
        "expert/fragments/<int:fragment_id>/broken-edges/",
        ExpertBrokenEdgeCandidatesView.as_view(),
        name="expert-broken-edge-candidates",
    ),
    path(
        "expert/fragments/<int:fragment_id>/broken-edges/<int:candidate_id>/",
        ExpertBrokenEdgeCandidateReviewView.as_view(),
        name="expert-broken-edge-candidate-review",
    ),
    path(
        "expert/fragments/<int:fragment_id>/match-explorer/",
        ExpertMatchExplorerView.as_view(),
        name="expert-match-explorer",
    ),
    path(
        "expert/fragments/<int:fragment_id>/comparison/",
        ExpertComparisonView.as_view(),
        name="expert-comparison",
    ),
    path(
        "expert/fragments/<int:fragment_id>/decision/",
        ExpertDecisionView.as_view(),
        name="expert-decision",
    ),
    path("supervisor/dashboard/", SupervisorDashboardView.as_view(), name="supervisor-dashboard"),
    path("sites/memberships/", SiteMembershipsView.as_view(), name="current-user-memberships"),
    path("sites/switch/", SiteSwitchView.as_view(), name="site-switch"),
    path(
        "sites/current/units/assigned/",
        CurrentSiteAssignedUnitsView.as_view(),
        name="current-site-assigned-units",
    ),
    path(
        "sites/current/location/options/",
        CurrentSiteLocationOptionsView.as_view(),
        name="current-site-location-options",
    ),
    path(
        "sites/current/qr/resolve/",
        CurrentSiteQrResolveView.as_view(),
        name="current-site-qr-resolve",
    ),
    path(
        "sites/current/fragments/mine/",
        CurrentSiteMyFragmentsView.as_view(),
        name="current-site-my-fragments",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/",
        CurrentSiteFragmentDetailView.as_view(),
        name="current-site-fragment-detail",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/location/",
        CurrentSiteFragmentLocationView.as_view(),
        name="current-site-fragment-location",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/basic-info/",
        CurrentSiteFragmentBasicInfoView.as_view(),
        name="current-site-fragment-basic-info",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/field-note/",
        CurrentSiteFragmentFieldNoteView.as_view(),
        name="current-site-fragment-field-note",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/photos/",
        CurrentSiteFragmentPhotosView.as_view(),
        name="current-site-fragment-photos",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/photos/<int:photo_id>/",
        CurrentSiteFragmentPhotoDetailView.as_view(),
        name="current-site-fragment-photo-detail",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/photos/reorder/",
        CurrentSiteFragmentPhotoReorderView.as_view(),
        name="current-site-fragment-photo-reorder",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/submit-for-review/",
        CurrentSiteFragmentSubmitForReviewView.as_view(),
        name="current-site-fragment-submit-for-review",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/save-draft/",
        CurrentSiteFragmentSaveDraftView.as_view(),
        name="current-site-fragment-save-draft",
    ),
    path(
        "sites/current/fragments/<int:fragment_id>/edit-menu-summary/",
        CurrentSiteFragmentEditMenuSummaryView.as_view(),
        name="current-site-fragment-edit-menu-summary",
    ),
    path("sites/current/team/", CurrentSiteTeamView.as_view(), name="current-site-team"),
    path(
        "sites/current/team/<int:membership_id>/",
        CurrentSiteTeamDetailView.as_view(),
        name="current-site-team-detail",
    ),
    path(
        "sites/current/invitations/",
        CurrentSiteInvitationsView.as_view(),
        name="current-site-invitations",
    ),
    path("sites/current/units/", CurrentSiteUnitsView.as_view(), name="current-site-units"),
    path(
        "sites/current/units/<int:unit_id>/",
        CurrentSiteUnitDetailView.as_view(),
        name="current-site-unit-detail",
    ),
    path(
        "sites/current/units/<int:unit_id>/assign-members/",
        CurrentSiteUnitAssignMembersView.as_view(),
        name="current-site-unit-assign-members",
    ),
    path(
        "sites/current/units/<int:unit_id>/unassign-member/",
        CurrentSiteUnitUnassignMemberView.as_view(),
        name="current-site-unit-unassign-member",
    ),
    path(
        "sites/current/settings/",
        CurrentSiteSettingsView.as_view(),
        name="current-site-settings",
    ),
    path(
        "sites/current/permit/upload/",
        CurrentSitePermitUploadView.as_view(),
        name="current-site-permit-upload",
    ),
    path(
        "sites/current/permit/renew-request/",
        CurrentSitePermitRenewRequestView.as_view(),
        name="current-site-permit-renew-request",
    ),
    path("fieldwork/", include("apps.fieldwork.urls")),
    path("ceramics/", include("apps.ceramics.urls")),
    path("matching/", include("apps.matching.urls")),
]
