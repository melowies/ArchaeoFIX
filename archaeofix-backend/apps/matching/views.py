from django.shortcuts import get_object_or_404
from rest_framework import status
from rest_framework.generics import ListAPIView
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.ceramics.models import CeramicFragment
from apps.common.permissions import (
    IsAuthenticatedAndReferenceManager,
)

from .models import MatchSuggestion
from .serializers import FragmentEmbeddingSerializer, MatchSuggestionSerializer
from .services import queue_fragment_embedding_generation


class TriggerEmbeddingGenerationView(APIView):
    permission_classes = (IsAuthenticatedAndReferenceManager,)

    def post(self, request, fragment_id, *args, **kwargs):
        fragment = get_object_or_404(CeramicFragment, pk=fragment_id)
        async_result, embedding = queue_fragment_embedding_generation(fragment)

        return Response(
            {
                "status": "queued",
                "task_id": async_result.id,
                "fragment_id": str(fragment.id),
                "embedding": FragmentEmbeddingSerializer(embedding).data,
            },
            status=status.HTTP_202_ACCEPTED,
        )


class FragmentMatchSuggestionListView(ListAPIView):
    serializer_class = MatchSuggestionSerializer
    permission_classes = (IsAuthenticated,)

    def get_queryset(self):
        fragment = get_object_or_404(CeramicFragment, pk=self.kwargs["fragment_id"])
        return MatchSuggestion.objects.select_related(
            "fragment",
            "candidate_fragment",
            "reviewed_by",
        ).filter(fragment=fragment)
