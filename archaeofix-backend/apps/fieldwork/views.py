from rest_framework import viewsets
from rest_framework.filters import OrderingFilter, SearchFilter

from apps.common.permissions import IsAuthenticatedReadOnlyOrReferenceManager

from .models import ExcavationSite, FindSpot, QRTag
from .serializers import ExcavationSiteSerializer, FindSpotSerializer, QRTagSerializer


class ExcavationSiteViewSet(viewsets.ModelViewSet):
    queryset = ExcavationSite.objects.all()
    serializer_class = ExcavationSiteSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("name", "code", "country", "region")
    ordering_fields = ("name", "created_at", "updated_at")


class FindSpotViewSet(viewsets.ModelViewSet):
    serializer_class = FindSpotSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("code", "name", "context", "manual_location_description")
    ordering_fields = ("code", "created_at", "updated_at")

    def get_queryset(self):
        queryset = FindSpot.objects.select_related("site").all()
        site_id = self.request.query_params.get("site")
        if site_id:
            queryset = queryset.filter(site_id=site_id)
        return queryset


class QRTagViewSet(viewsets.ModelViewSet):
    serializer_class = QRTagSerializer
    permission_classes = (IsAuthenticatedReadOnlyOrReferenceManager,)
    filter_backends = (SearchFilter, OrderingFilter)
    search_fields = ("code", "site__code", "find_spot__code", "find_spot__name")
    ordering_fields = ("code", "created_at", "updated_at")

    def get_queryset(self):
        queryset = QRTag.objects.select_related("site", "find_spot").all()
        site_id = self.request.query_params.get("site")
        find_spot_id = self.request.query_params.get("find_spot")
        is_active = self.request.query_params.get("is_active")

        if site_id:
            queryset = queryset.filter(site_id=site_id)
        if find_spot_id:
            queryset = queryset.filter(find_spot_id=find_spot_id)
        if is_active is not None:
            queryset = queryset.filter(is_active=is_active.lower() == "true")

        return queryset
