from rest_framework import viewsets
from rest_framework.filters import OrderingFilter, SearchFilter
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser

from apps.common.permissions import IsAuthenticatedReadOnlyOrFragmentEditor

from .models import CeramicFragment, FragmentImage
from .serializers import CeramicFragmentSerializer, FragmentImageSerializer


class CeramicFragmentViewSet(viewsets.ModelViewSet):
    serializer_class = CeramicFragmentSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrFragmentEditor,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("fragment_code", "title", "description", "notes")
    ordering_fields = ("fragment_code", "recorded_at", "created_at", "updated_at")

    def get_queryset(self):
        queryset = (
            CeramicFragment.objects.select_related(
                "find_spot",
                "find_spot__site",
                "qr_tag",
                "created_by",
                "embedding",
            )
            .prefetch_related("images", "match_suggestions")
            .all()
        )
        site_id = self.request.query_params.get("site")
        find_spot_id = self.request.query_params.get("find_spot")
        status_value = self.request.query_params.get("status")

        if site_id:
            queryset = queryset.filter(find_spot__site_id=site_id)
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
    ordering_fields = ("created_at", "updated_at")

    def get_queryset(self):
        queryset = FragmentImage.objects.select_related("fragment", "uploaded_by").all()
        fragment_id = self.request.query_params.get("fragment")
        if fragment_id:
            queryset = queryset.filter(fragment_id=fragment_id)
        return queryset

    def perform_create(self, serializer):
        serializer.save(uploaded_by=self.request.user)
