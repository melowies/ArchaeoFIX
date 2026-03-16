from rest_framework import status, viewsets
from rest_framework.filters import OrderingFilter, SearchFilter
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.views import TokenObtainPairView, TokenRefreshView

from apps.common.permissions import IsAuthenticatedReadOnlyOrReferenceManager

from .models import Role, SiteMembership
from .serializers import (
    CustomTokenObtainPairSerializer,
    RoleSerializer,
    SignUpSerializer,
    SiteMembershipSerializer,
    UserSerializer,
)


class CustomTokenObtainPairView(TokenObtainPairView):
    permission_classes = [AllowAny]
    serializer_class = CustomTokenObtainPairSerializer


class CustomTokenRefreshView(TokenRefreshView):
    permission_classes = [AllowAny]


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
        return Response(UserSerializer(request.user).data)


class RoleViewSet(viewsets.ModelViewSet):
    queryset = Role.objects.all()
    serializer_class = RoleSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("name", "description")
    ordering_fields = ("name", "created_at", "updated_at")


class SiteMembershipViewSet(viewsets.ModelViewSet):
    serializer_class = SiteMembershipSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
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
        queryset = SiteMembership.objects.select_related("user", "site", "role", "invited_by")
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
