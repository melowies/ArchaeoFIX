from django.db.models import Case, CharField, F, Value, When
from django.utils import timezone
from rest_framework import status, viewsets
from rest_framework.filters import OrderingFilter, SearchFilter
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.common.permissions import IsAuthenticatedReadOnlyOrReferenceManager

from .models import (
    ContextLocus,
    ExcavationSite,
    FindSpot,
    QrTag,
    Team,
    WorkUnit,
    WorkUnitAssignment,
)
from .serializers import (
    ContextLocusSerializer,
    ExcavationAccessRequestSerializer,
    ExcavationSiteSerializer,
    FindSpotSerializer,
    QrTagSerializer,
    TeamSerializer,
    WorkUnitAssignmentSerializer,
    WorkUnitSerializer,
)


class ExcavationAccessRequestView(APIView):
    authentication_classes = ()
    permission_classes = (AllowAny,)
    parser_classes = (MultiPartParser, FormParser)

    def post(self, request, *args, **kwargs):
        serializer = ExcavationAccessRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        site = serializer.save()
        return Response(
            ExcavationAccessRequestSerializer(site).data,
            status=status.HTTP_201_CREATED,
        )


class ExcavationSiteViewSet(viewsets.ModelViewSet):
    serializer_class = ExcavationSiteSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "site_code",
        "name",
        "description",
        "status",
        "permit_number",
        "created_by__email",
        "approved_by__email",
    )
    ordering_fields = (
        "site_code",
        "name",
        "status",
        "permit_start_date",
        "permit_end_date",
        "created_at",
        "updated_at",
    )

    def get_queryset(self):
        queryset = ExcavationSite.objects.select_related("created_by", "approved_by").annotate(
            effective_status=Case(
                When(
                    status=ExcavationSite.Status.REJECTED,
                    then=Value(ExcavationSite.Status.REJECTED),
                ),
                When(
                    status=ExcavationSite.Status.PENDING_APPROVAL,
                    then=Value(ExcavationSite.Status.PENDING_APPROVAL),
                ),
                When(
                    permit_end_date__lt=timezone.localdate(),
                    then=Value(ExcavationSite.Status.EXPIRED),
                ),
                default=F("status"),
                output_field=CharField(),
            )
        )
        status_value = self.request.query_params.get("status")
        created_by_id = self.request.query_params.get("created_by")

        if status_value:
            queryset = queryset.filter(effective_status=status_value)
        if created_by_id:
            queryset = queryset.filter(created_by_id=created_by_id)

        return queryset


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
        "title",
        "qr_value",
        "sector",
        "trench",
        "layer",
        "context_code",
        "site__site_code",
        "team__name",
    )
    ordering_fields = ("unit_code", "title", "status", "created_at", "updated_at")

    def get_queryset(self):
        queryset = WorkUnit.objects.select_related("site", "team")
        site_id = self.request.query_params.get("site")
        team_id = self.request.query_params.get("team")
        is_active = self.request.query_params.get("is_active")
        status_value = self.request.query_params.get("status")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if team_id:
            queryset = queryset.filter(team_id=team_id)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")
        if status_value:
            queryset = queryset.filter(status=status_value)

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


class ContextLocusViewSet(viewsets.ModelViewSet):
    serializer_class = ContextLocusSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "code",
        "title",
        "description",
        "site__site_code",
        "work_unit__unit_code",
    )
    ordering_fields = ("code", "created_at", "updated_at")

    def get_queryset(self):
        queryset = ContextLocus.objects.select_related("site", "work_unit")
        site_id = self.request.query_params.get("site")
        work_unit_id = self.request.query_params.get("work_unit")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if work_unit_id:
            queryset = queryset.filter(work_unit_id=work_unit_id)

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
        queryset = FindSpot.objects.select_related("site", "work_unit", "context_locus")
        site_id = self.request.query_params.get("site")
        work_unit_id = self.request.query_params.get("work_unit")
        context_locus_id = self.request.query_params.get("context_locus")
        input_method = self.request.query_params.get("input_method")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if work_unit_id:
            queryset = queryset.filter(work_unit_id=work_unit_id)
        if context_locus_id:
            queryset = queryset.filter(context_locus_id=context_locus_id)
        if input_method:
            queryset = queryset.filter(input_method=input_method)

        return queryset


class QrTagViewSet(viewsets.ModelViewSet):
    serializer_class = QrTagSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "qr_value",
        "label",
        "description",
        "site__site_code",
        "work_unit__unit_code",
        "context_locus__code",
        "find_spot__spot_code",
    )
    ordering_fields = ("target_type", "label", "created_at", "updated_at")

    def get_queryset(self):
        queryset = QrTag.objects.select_related(
            "site",
            "work_unit",
            "context_locus",
            "find_spot",
        )
        site_id = self.request.query_params.get("site")
        work_unit_id = self.request.query_params.get("work_unit")
        context_locus_id = self.request.query_params.get("context_locus")
        find_spot_id = self.request.query_params.get("find_spot")
        target_type = self.request.query_params.get("target_type")
        is_active = self.request.query_params.get("is_active")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if work_unit_id:
            queryset = queryset.filter(work_unit_id=work_unit_id)
        if context_locus_id:
            queryset = queryset.filter(context_locus_id=context_locus_id)
        if find_spot_id:
            queryset = queryset.filter(find_spot_id=find_spot_id)
        if target_type:
            queryset = queryset.filter(target_type=target_type)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")

        return queryset
