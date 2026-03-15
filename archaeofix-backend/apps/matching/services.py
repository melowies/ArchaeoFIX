from django.db import transaction

from .models import FragmentEmbedding
from .tasks import generate_fragment_embedding


def queue_fragment_embedding_generation(fragment, model_name="placeholder-model"):
    with transaction.atomic():
        embedding, _ = FragmentEmbedding.objects.get_or_create(
            fragment=fragment,
            model_name=model_name,
        )

        async_result = generate_fragment_embedding.delay(fragment.id, model_name)

    return async_result, embedding
