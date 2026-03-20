from django.urls import include, path

from .views import ApiRootView, HealthCheckView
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

urlpatterns = [
    path("", ApiRootView.as_view(), name="api-root"),
    path("health/", HealthCheckView.as_view(), name="health-check"),
    path("auth/", include("apps.accounts.urls")),
    path("supervisor/dashboard/", SupervisorDashboardView.as_view(), name="supervisor-dashboard"),
    path("sites/memberships/", SiteMembershipsView.as_view(), name="current-user-memberships"),
    path("sites/switch/", SiteSwitchView.as_view(), name="site-switch"),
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
