from rest_framework import viewsets
from rest_framework.filters import OrderingFilter, SearchFilter
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser

from apps.common.permissions import IsAuthenticatedReadOnlyOrFragmentEditor

from .models import BrokenEdgeCandidate, CeramicFragment, FragmentActivity, FragmentImage
from .serializers import (
    BrokenEdgeCandidateSerializer,
    CeramicFragmentSerializer,
    FragmentActivitySerializer,
    FragmentImageSerializer,
)


class CeramicFragmentViewSet(viewsets.ModelViewSet):
    serializer_class = CeramicFragmentSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrFragmentEditor,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "fragment_code",
        "title",
        "description",
        "material",
        "color",
        "condition_note",
    )
    ordering_fields = ("fragment_code", "created_at", "updated_at")

    def get_queryset(self):
        queryset = (
            CeramicFragment.objects.select_related(
                "site",
                "work_unit",
                "find_spot",
                "created_by",
                "current_reviewer",
            )
            .prefetch_related("images")
            .all()
        )
        site_id = self.request.query_params.get("site")
        work_unit_id = self.request.query_params.get("work_unit")
        find_spot_id = self.request.query_params.get("find_spot")
        status_value = self.request.query_params.get("status")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if work_unit_id:
            queryset = queryset.filter(work_unit_id=work_unit_id)
        if find_spot_id:
            queryset = queryset.filter(find_spot_id=find_spot_id)
        if status_value:
            queryset = queryset.filter(status=status_value)

        return queryset

    def perform_create(self, serializer):
        serializer.save(created_by=self.request.user)


class FragmentImageViewSet(viewsets.ModelViewSet):
    serializer_class = FragmentImageSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrFragmentEditor,)
    parser_classes = (MultiPartParser, FormParser, JSONParser)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("fragment__fragment_code", "caption")
    ordering_fields = ("image_order", "created_at", "updated_at")

    def get_queryset(self):
        queryset = FragmentImage.objects.select_related("fragment", "uploaded_by")
        fragment_id = self.request.query_params.get("fragment")
        if fragment_id:
            queryset = queryset.filter(fragment_id=fragment_id)
        return queryset

    def perform_create(self, serializer):
        serializer.save(uploaded_by=self.request.user)


class FragmentActivityViewSet(viewsets.ReadOnlyModelViewSet):
    serializer_class = FragmentActivitySerializer
    permission_classes = (IsAuthenticatedReadOnlyOrFragmentEditor,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "fragment__fragment_code",
        "action",
        "description",
        "actor__email",
    )
    ordering_fields = ("created_at", "updated_at")

    def get_queryset(self):
        queryset = FragmentActivity.objects.select_related("fragment", "site", "actor")
        site_id = self.request.query_params.get("site")
        fragment_id = self.request.query_params.get("fragment")
        action = self.request.query_params.get("action")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if fragment_id:
            queryset = queryset.filter(fragment_id=fragment_id)
        if action:
            queryset = queryset.filter(action=action)

        return queryset


class BrokenEdgeCandidateViewSet(viewsets.ModelViewSet):
    serializer_class = BrokenEdgeCandidateSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrFragmentEditor,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = (
        "fragment__fragment_code",
        "candidate_code",
        "local_id",
        "proposal_family",
        "review_status",
    )
    ordering_fields = ("score", "generated_at", "created_at", "updated_at")

    def get_queryset(self):
        queryset = BrokenEdgeCandidate.objects.select_related(
            "fragment",
            "image",
            "reviewed_by",
        )
        fragment_id = self.request.query_params.get("fragment")
        review_status = self.request.query_params.get("review_status")
        proposal_family = self.request.query_params.get("proposal_family")

        if fragment_id:
            queryset = queryset.filter(fragment_id=fragment_id)
        if review_status:
            queryset = queryset.filter(review_status=review_status)
        if proposal_family:
            queryset = queryset.filter(proposal_family=proposal_family)

        return queryset
