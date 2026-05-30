from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from django.core.cache import cache
from django.http import HttpResponse
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.reverse import reverse
from rest_framework.views import APIView

_TILE_SOURCES = (
    "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
)
_TILE_STYLE_CACHE_KEY = "osm-standard-v1"
_TILE_CACHE_SECONDS = 60 * 60 * 24
_TILE_USER_AGENT = "ArchaeoFIX/1.0 (+https://archaeofix.local)"


class ApiRootView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def get(self, request, *args, **kwargs):
        return Response(
            {
                "health": reverse("health-check", request=request),
                "map_tiles": request.build_absolute_uri(
                    reverse(
                        "map-tile-proxy",
                        kwargs={"z": 0, "x": 0, "y": 0},
                    )
                ).replace("/0/0/0.png", "/{z}/{x}/{y}.png"),
                "auth_signup": reverse("auth-signup", request=request),
                "auth_login": reverse("auth-login", request=request),
                "auth_refresh": reverse("auth-token-refresh", request=request),
                "auth_me": reverse("auth-me", request=request),
                "auth_change_password": reverse("auth-change-password", request=request),
                "excavation_access_request": reverse(
                    "excavation-access-request",
                    request=request,
                ),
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
                "broken_edge_candidates": reverse(
                    "broken-edge-candidate-list",
                    request=request,
                ),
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


class MapTileProxyView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def get(self, request, z, x, y, *args, **kwargs):
        if not _is_valid_tile_coordinate(z, x, y):
            return Response({"detail": "Invalid tile coordinate."}, status=400)

        cache_key = f"map-tile:{_TILE_STYLE_CACHE_KEY}:{z}:{x}:{y}"
        cached_tile = cache.get(cache_key)
        if cached_tile is not None:
            return _tile_response(cached_tile)

        last_error = None
        for source in _TILE_SOURCES:
            url = source.format(z=z, x=x, y=y)
            try:
                tile_bytes = _fetch_tile(url)
            except (HTTPError, URLError, TimeoutError, OSError) as exc:
                last_error = exc
                continue

            cache.set(cache_key, tile_bytes, timeout=_TILE_CACHE_SECONDS)
            return _tile_response(tile_bytes)

        detail = "Base map tile could not be fetched."
        if last_error is not None:
            detail = f"{detail} {last_error}"
        return Response({"detail": detail}, status=502)


def _is_valid_tile_coordinate(z, x, y):
    if z < 0 or z > 19:
        return False
    max_index = (2**z) - 1
    return 0 <= x <= max_index and 0 <= y <= max_index


def _fetch_tile(url):
    request = Request(url, headers={"User-Agent": _TILE_USER_AGENT})
    with urlopen(request, timeout=8) as response:
        content_type = response.headers.get("Content-Type", "")
        if "image/" not in content_type:
            raise URLError(f"Unexpected tile content type: {content_type}")
        return response.read()


def _tile_response(tile_bytes):
    response = HttpResponse(tile_bytes, content_type="image/png")
    response["Cache-Control"] = f"public, max-age={_TILE_CACHE_SECONDS}"
    return response
