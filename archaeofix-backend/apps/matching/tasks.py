from celery import shared_task
from django.utils import timezone

from apps.ceramics.models import CeramicFragment

from .models import FragmentEmbedding


@shared_task(bind=True)
def generate_fragment_embedding(self, fragment_id):
    try:
        fragment = CeramicFragment.objects.get(pk=fragment_id)
    except CeramicFragment.DoesNotExist:
        return {"status": "missing_fragment", "fragment_id": fragment_id}

    embedding, _ = FragmentEmbedding.objects.get_or_create(fragment=fragment)
    metadata = dict(embedding.metadata or {})
    metadata["placeholder"] = True
    metadata["notes"] = (
        "Replace this placeholder with OpenCV preprocessing and PyTorch inference."
    )

    embedding.status = FragmentEmbedding.Status.PROCESSING
    embedding.task_id = self.request.id or embedding.task_id
    embedding.last_error = ""
    embedding.metadata = metadata
    embedding.save(update_fields=["status", "task_id", "last_error", "metadata", "updated_at"])

    try:
        # Future pipeline:
        # 1. Load fragment images
        # 2. Run OpenCV preprocessing
        # 3. Generate an embedding with a PyTorch model
        # 4. Persist the vector and produce MatchSuggestion rows
        embedding.status = FragmentEmbedding.Status.COMPLETED
        embedding.model_version = embedding.model_version or "placeholder-v1"
        embedding.generated_at = timezone.now()
        embedding.save(update_fields=["status", "model_version", "generated_at", "updated_at"])

        fragment.status = CeramicFragment.Status.PROCESSED
        fragment.save(update_fields=["status", "updated_at"])

        return {
            "status": "completed",
            "fragment_id": str(fragment.id),
            "embedding_id": str(embedding.id),
        }
    except Exception as exc:
        embedding.status = FragmentEmbedding.Status.FAILED
        embedding.last_error = str(exc)
        embedding.save(update_fields=["status", "last_error", "updated_at"])
        raise
