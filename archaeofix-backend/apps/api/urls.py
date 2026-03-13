from django.urls import include, path

from .views import ApiRootView, HealthCheckView

urlpatterns = [
    path("", ApiRootView.as_view(), name="api-root"),
    path("health/", HealthCheckView.as_view(), name="health-check"),
    path("auth/", include("apps.accounts.urls")),
    path("fieldwork/", include("apps.fieldwork.urls")),
    path("ceramics/", include("apps.ceramics.urls")),
    path("matching/", include("apps.matching.urls")),
]
