from django.urls import path
from rest_framework.routers import DefaultRouter

from .views import (
    CurrentUserView,
    CustomTokenObtainPairView,
    CustomTokenRefreshView,
    RoleViewSet,
    SignUpView,
    SiteInvitationViewSet,
    SiteMembershipViewSet,
)

router = DefaultRouter()
router.register("invitations", SiteInvitationViewSet, basename="invitation")
router.register("roles", RoleViewSet, basename="role")
router.register("site-memberships", SiteMembershipViewSet, basename="site-membership")

urlpatterns = [
    path("signup/", SignUpView.as_view(), name="auth-signup"),
    path("login/", CustomTokenObtainPairView.as_view(), name="auth-login"),
    path("refresh/", CustomTokenRefreshView.as_view(), name="auth-token-refresh"),
    path("me/", CurrentUserView.as_view(), name="auth-me"),
] + router.urls
