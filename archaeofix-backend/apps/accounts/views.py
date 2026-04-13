from rest_framework import mixins, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.filters import OrderingFilter, SearchFilter
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.views import TokenObtainPairView, TokenRefreshView

from apps.common.permissions import IsAuthenticatedReadOnlyOrReferenceManager

from .models import Role, SiteInvitation, SiteMembership
from .serializers import (
    AuthSessionSerializer,
    ChangePasswordSerializer,
    CurrentUserProfileUpdateSerializer,
    CustomTokenObtainPairSerializer,
    CustomTokenRefreshSerializer,
    ForgotPasswordSerializer,
    ResetPasswordSerializer,
    RoleSerializer,
    SignUpSerializer,
    SiteInvitationAcceptSerializer,
    SiteInvitationAcceptanceResultSerializer,
    SiteInvitationCreateSerializer,
    SiteInvitationSerializer,
    SiteMembershipSerializer,
    SiteMembershipRoleUpdateSerializer,
    UserSerializer,
)
from .services import cancel_site_invitation, expire_pending_invitations, get_active_membership_for_user


class CustomTokenObtainPairView(TokenObtainPairView):
    permission_classes = [AllowAny]
    serializer_class = CustomTokenObtainPairSerializer


class CustomTokenRefreshView(TokenRefreshView):
    permission_classes = [AllowAny]
    serializer_class = CustomTokenRefreshSerializer


class SignUpView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request, *args, **kwargs):
        serializer = SignUpSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        return Response(UserSerializer(user).data, status=status.HTTP_201_CREATED)


class CurrentUserView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        return Response(AuthSessionSerializer(request.user).data)

    def patch(self, request, *args, **kwargs):
        serializer = CurrentUserProfileUpdateSerializer(
            data=request.data,
            context={"request": request},
        )
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        return Response(AuthSessionSerializer(user).data)


class ChangePasswordView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, *args, **kwargs):
        serializer = ChangePasswordSerializer(
            data=request.data,
            context={"request": request},
        )
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response({"detail": "Password updated successfully."})


class ForgotPasswordView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request, *args, **kwargs):
        serializer = ForgotPasswordSerializer(
            data=request.data,
            context={"request": request},
        )
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(
            {
                "detail": (
                    "If an active account exists for that email address, a password "
                    "reset email has been requested."
                )
            }
        )


class ResetPasswordView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request, *args, **kwargs):
        serializer = ResetPasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response({"detail": "Password reset successfully."})


class RoleViewSet(viewsets.ModelViewSet):
    queryset = Role.objects.all()
    serializer_class = RoleSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("name", "description")
    ordering_fields = ("name", "created_at", "updated_at")


class SiteMembershipViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = SiteMembership.objects.select_related("user", "site", "role", "invited_by")
    serializer_class = SiteMembershipSerializer
    permission_classes = (IsAuthenticated,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "user__email",
        "site__site_code",
        "site__name",
        "role__name",
        "invited_by__email",
    )
    ordering_fields = ("assigned_at", "activated_at", "deactivated_at", "created_at", "updated_at")

    def get_queryset(self):
        queryset = self.queryset
        site_id = self.request.query_params.get("site")
        user_id = self.request.query_params.get("user")
        invited_by_id = self.request.query_params.get("invited_by")
        is_active = self.request.query_params.get("is_active")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if user_id:
            queryset = queryset.filter(user_id=user_id)
        if invited_by_id:
            queryset = queryset.filter(invited_by_id=invited_by_id)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")

        return queryset

    @action(detail=True, methods=["patch"], url_path="role")
    def role(self, request, *args, **kwargs):
        membership = self.get_object()
        serializer = SiteMembershipRoleUpdateSerializer(
            data=request.data,
            context={"request": request, "membership": membership},
        )
        serializer.is_valid(raise_exception=True)
        membership = serializer.save()
        return Response(SiteMembershipSerializer(membership).data)


class SiteInvitationViewSet(mixins.ListModelMixin, mixins.CreateModelMixin, viewsets.GenericViewSet):
    queryset = SiteInvitation.objects.select_related(
        "site",
        "role",
        "invited_by",
        "accepted_by",
        "team",
    )
    permission_classes = (IsAuthenticated,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "email",
        "status",
        "role__name",
        "site__site_code",
        "site__name",
        "invited_by__email",
    )
    ordering_fields = ("expires_at", "accepted_at", "created_at", "updated_at")

    def get_serializer_class(self):
        if self.action == "create":
            return SiteInvitationCreateSerializer
        if self.action == "accept":
            return SiteInvitationAcceptSerializer
        return SiteInvitationSerializer

    def list(self, request, *args, **kwargs):
        active_membership = get_active_membership_for_user(request.user)
        if active_membership is None or active_membership.role.name != Role.Name.SUPERVISOR:
            raise PermissionDenied("Only the active site supervisor can view invitations.")

        site_id = request.query_params.get("site_id") or active_membership.site_id
        if str(site_id) != str(active_membership.site_id):
            raise PermissionDenied(
                "You can only view invitations for your active supervisor site."
            )

        expire_pending_invitations(SiteInvitation.objects.filter(site_id=site_id))
        queryset = self.filter_queryset(self.get_queryset().filter(site_id=site_id))
        page = self.paginate_queryset(queryset)
        if page is not None:
            serializer = self.get_serializer(page, many=True)
            return self.get_paginated_response(serializer.data)

        serializer = self.get_serializer(queryset, many=True)
        return Response(serializer.data)

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        invitation = serializer.save()
        response_serializer = SiteInvitationSerializer(invitation)
        headers = self.get_success_headers(response_serializer.data)
        return Response(response_serializer.data, status=status.HTTP_201_CREATED, headers=headers)

    @action(detail=False, methods=["post"], url_path="accept")
    def accept(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        try:
            result = serializer.save()
        except ValidationError as exc:
            return Response(exc.detail, status=status.HTTP_400_BAD_REQUEST)
        return Response(SiteInvitationAcceptanceResultSerializer(result).data)

    @action(detail=True, methods=["post"], url_path="cancel")
    def cancel(self, request, *args, **kwargs):
        invitation = self.get_object()
        try:
            invitation = cancel_site_invitation(cancelled_by=request.user, invitation=invitation)
        except ValidationError as exc:
            return Response(exc.detail, status=status.HTTP_400_BAD_REQUEST)
        return Response(SiteInvitationSerializer(invitation).data)
