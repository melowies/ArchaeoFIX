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
                "auth_login": reverse("auth-login", request=request),
                "auth_refresh": reverse("auth-token-refresh", request=request),
                "auth_me": reverse("auth-me", request=request),
                "sites": reverse("excavation-site-list", request=request),
                "find_spots": reverse("find-spot-list", request=request),
                "qr_tags": reverse("qr-tag-list", request=request),
                "fragments": reverse("fragment-list", request=request),
                "fragment_images": reverse("fragment-image-list", request=request),
                "matching_templates": {
                    "generate_embedding": "/api/v1/matching/fragments/{fragment_id}/generate-embedding/",
                    "suggestions": "/api/v1/matching/fragments/{fragment_id}/suggestions/",
                },
            }
        )


class HealthCheckView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def get(self, request, *args, **kwargs):
        return Response({"status": "ok", "service": "archaeofix-backend"})
