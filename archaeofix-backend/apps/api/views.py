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
                "fragments": reverse("fragment-list", request=request),
                "fragment_images": reverse("fragment-image-list", request=request),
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
