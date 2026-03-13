from django.db import transaction

from apps.ceramics.models import CeramicFragment

from .models import FragmentEmbedding
from .tasks import generate_fragment_embedding


def queue_fragment_embedding_generation(fragment):
    with transaction.atomic():
        embedding, _ = FragmentEmbedding.objects.get_or_create(
            fragment=fragment,
            defaults={"status": FragmentEmbedding.Status.QUEUED},
        )

        metadata = dict(embedding.metadata or {})
        metadata["queued_from_api"] = True

        embedding.status = FragmentEmbedding.Status.QUEUED
        embedding.last_error = ""
        embedding.metadata = metadata
        embedding.save(update_fields=["status", "last_error", "metadata", "updated_at"])

        if fragment.status != CeramicFragment.Status.QUEUED_FOR_MATCHING:
            fragment.status = CeramicFragment.Status.QUEUED_FOR_MATCHING
            fragment.save(update_fields=["status", "updated_at"])

        async_result = generate_fragment_embedding.delay(str(fragment.id))
        embedding.task_id = async_result.id
        embedding.save(update_fields=["task_id", "updated_at"])

    return async_result, embedding
