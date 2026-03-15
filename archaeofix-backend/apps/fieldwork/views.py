from rest_framework import viewsets
from rest_framework.filters import OrderingFilter, SearchFilter

from apps.common.permissions import IsAuthenticatedReadOnlyOrReferenceManager

from .models import ExcavationSite, FindSpot, Team, WorkUnit, WorkUnitAssignment
from .serializers import (
    ExcavationSiteSerializer,
    FindSpotSerializer,
    TeamSerializer,
    WorkUnitAssignmentSerializer,
    WorkUnitSerializer,
)


class ExcavationSiteViewSet(viewsets.ModelViewSet):
    queryset = ExcavationSite.objects.all()
    serializer_class = ExcavationSiteSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("site_code", "name", "description")
    ordering_fields = ("site_code", "name", "created_at", "updated_at")


class TeamViewSet(viewsets.ModelViewSet):
    serializer_class = TeamSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("name", "description", "site__site_code", "site__name")
    ordering_fields = ("name", "created_at", "updated_at")

    def get_queryset(self):
        queryset = Team.objects.select_related("site")
        site_id = self.request.query_params.get("site")
        is_active = self.request.query_params.get("is_active")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")

        return queryset


class WorkUnitViewSet(viewsets.ModelViewSet):
    serializer_class = WorkUnitSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "unit_code",
        "qr_value",
        "sector",
        "trench",
        "layer",
        "context_code",
        "site__site_code",
        "team__name",
    )
    ordering_fields = ("unit_code", "created_at", "updated_at")

    def get_queryset(self):
        queryset = WorkUnit.objects.select_related("site", "team")
        site_id = self.request.query_params.get("site")
        team_id = self.request.query_params.get("team")
        is_active = self.request.query_params.get("is_active")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if team_id:
            queryset = queryset.filter(team_id=team_id)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")

        return queryset


class WorkUnitAssignmentViewSet(viewsets.ModelViewSet):
    serializer_class = WorkUnitAssignmentSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("work_unit__unit_code", "user__email", "assignment_role")
    ordering_fields = ("assigned_at", "created_at", "updated_at")

    def get_queryset(self):
        queryset = WorkUnitAssignment.objects.select_related("work_unit", "user")
        work_unit_id = self.request.query_params.get("work_unit")
        user_id = self.request.query_params.get("user")
        is_active = self.request.query_params.get("is_active")

        if work_unit_id:
            queryset = queryset.filter(work_unit_id=work_unit_id)
        if user_id:
            queryset = queryset.filter(user_id=user_id)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")

        return queryset


class FindSpotViewSet(viewsets.ModelViewSet):
    serializer_class = FindSpotSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "site__site_code",
        "work_unit__unit_code",
        "input_method",
        "qr_value",
        "manual_description",
    )
    ordering_fields = ("created_at", "updated_at")

    def get_queryset(self):
        queryset = FindSpot.objects.select_related("site", "work_unit")
        site_id = self.request.query_params.get("site")
        work_unit_id = self.request.query_params.get("work_unit")
        input_method = self.request.query_params.get("input_method")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if work_unit_id:
            queryset = queryset.filter(work_unit_id=work_unit_id)
        if input_method:
            queryset = queryset.filter(input_method=input_method)

        return queryset
