from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.reverse import reverse
from rest_framework.views import APIView


class ApiRootView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def get(self, request, *args, **kwargs):
        return Response(
            {
                "health": reverse("health-check", request=request),
                "auth_signup": reverse("auth-signup", request=request),
                "auth_login": reverse("auth-login", request=request),
                "auth_refresh": reverse("auth-token-refresh", request=request),
                "auth_me": reverse("auth-me", request=request),
                "auth_change_password": reverse("auth-change-password", request=request),
                "field_home": reverse("field-home", request=request),
                "expert_dashboard": reverse("expert-dashboard", request=request),
                "expert_queue": reverse("expert-queue", request=request),
                "expert_activity": reverse("expert-activity", request=request),
                "supervisor_dashboard": reverse("supervisor-dashboard", request=request),
                "current_user_memberships": reverse("current-user-memberships", request=request),
                "site_switch": reverse("site-switch", request=request),
                "current_site_assigned_units": reverse(
                    "current-site-assigned-units",
                    request=request,
                ),
                "current_site_location_options": reverse(
                    "current-site-location-options",
                    request=request,
                ),
                "current_site_qr_resolve": reverse(
                    "current-site-qr-resolve",
                    request=request,
                ),
                "current_site_my_fragments": reverse(
                    "current-site-my-fragments",
                    request=request,
                ),
                "current_site_team": reverse("current-site-team", request=request),
                "current_site_invitations": reverse("current-site-invitations", request=request),
                "current_site_units": reverse("current-site-units", request=request),
                "current_site_settings": reverse("current-site-settings", request=request),
                "current_site_permit_upload": reverse("current-site-permit-upload", request=request),
                "current_site_permit_renew_request": reverse(
                    "current-site-permit-renew-request",
                    request=request,
                ),
                "invitations": reverse("invitation-list", request=request),
                "roles": reverse("role-list", request=request),
                "site_memberships": reverse("site-membership-list", request=request),
                "sites": reverse("excavation-site-list", request=request),
                "teams": reverse("team-list", request=request),
                "work_units": reverse("work-unit-list", request=request),
                "work_unit_assignments": reverse(
                    "work-unit-assignment-list", request=request
                ),
                "find_spots": reverse("find-spot-list", request=request),
                "context_loci": reverse("context-locus-list", request=request),
                "qr_tags": reverse("qr-tag-list", request=request),
                "fragments": reverse("fragment-list", request=request),
                "fragment_images": reverse("fragment-image-list", request=request),
                "fragment_activities": reverse("fragment-activity-list", request=request),
                "fragment_embeddings": reverse("fragment-embedding-list", request=request),
                "ai_match_candidates": reverse("ai-match-candidate-list", request=request),
                "expert_reviews": reverse("expert-review-list", request=request),
                "manual_matches": reverse("manual-match-list", request=request),
            }
        )


class HealthCheckView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def get(self, request, *args, **kwargs):
        return Response({"status": "ok", "service": "archaeofix-backend"})
