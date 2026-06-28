from celery import shared_task

from apps.ceramics.models import CeramicFragment

from .models import FragmentEmbedding
from .services import run_edge_contact_matching_for_fragment_id


@shared_task(bind=True)
def generate_fragment_embedding(self, fragment_id, model_name="placeholder-model"):
    try:
        fragment = CeramicFragment.objects.get(pk=fragment_id)
    except CeramicFragment.DoesNotExist:
        return {"status": "missing_fragment", "fragment_id": fragment_id}

    embedding, _ = FragmentEmbedding.objects.get_or_create(
        fragment=fragment,
        model_name=model_name,
    )

    return {
        "status": "queued_placeholder",
        "fragment_id": fragment.id,
        "embedding_id": embedding.id,
        "task_id": self.request.id,
    }


@shared_task(bind=True)
def run_edge_contact_matching_for_fragment(self, fragment_id):
    result = run_edge_contact_matching_for_fragment_id(fragment_id)
    result["task_id"] = self.request.id
    return result
