from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from pgvector.django import CosineDistance, HnswIndex, VectorField

from apps.common.models import BaseModel

EMBEDDING_DIMENSIONS = 768


class FragmentEmbeddingQuerySet(models.QuerySet):
    def available(self):
        return self.exclude(embedding__isnull=True)

    def nearest_neighbors(self, vector, limit=5):
        return (
            self.available()
            .annotate(distance=CosineDistance("embedding", vector))
            .order_by("distance")[:limit]
        )


class FragmentEmbedding(BaseModel):
    class Status(models.TextChoices):
        PENDING = "pending", "Pending"
        QUEUED = "queued", "Queued"
        PROCESSING = "processing", "Processing"
        COMPLETED = "completed", "Completed"
        FAILED = "failed", "Failed"

    fragment = models.OneToOneField(
        "ceramics.CeramicFragment",
        related_name="embedding",
        on_delete=models.CASCADE,
    )
    embedding = VectorField(dimensions=EMBEDDING_DIMENSIONS, null=True, blank=True)
    status = models.CharField(
        max_length=20,
        choices=Status.choices,
        default=Status.PENDING,
        db_index=True,
    )
    model_name = models.CharField(max_length=100, default="placeholder-backend-pipeline")
    model_version = models.CharField(max_length=50, blank=True)
    task_id = models.CharField(max_length=255, blank=True)
    generated_at = models.DateTimeField(null=True, blank=True)
    metadata = models.JSONField(default=dict, blank=True)
    last_error = models.TextField(blank=True)

    objects = FragmentEmbeddingQuerySet.as_manager()

    class Meta:
        ordering = ("-updated_at",)
        indexes = [
            HnswIndex(
                name="fragment_embedding_hnsw",
                fields=["embedding"],
                m=16,
                ef_construction=64,
                opclasses=["vector_cosine_ops"],
            )
        ]

    def __str__(self):
        return f"Embedding for {self.fragment.fragment_code}"


class MatchSuggestion(BaseModel):
    class Status(models.TextChoices):
        SUGGESTED = "suggested", "Suggested"
        REVIEWED = "reviewed", "Reviewed"
        ACCEPTED = "accepted", "Accepted"
        REJECTED = "rejected", "Rejected"

    fragment = models.ForeignKey(
        "ceramics.CeramicFragment",
        related_name="match_suggestions",
        on_delete=models.CASCADE,
    )
    candidate_fragment = models.ForeignKey(
        "ceramics.CeramicFragment",
        related_name="candidate_match_suggestions",
        on_delete=models.CASCADE,
    )
    similarity_score = models.DecimalField(
        max_digits=6,
        decimal_places=5,
        validators=[MinValueValidator(0), MaxValueValidator(1)],
    )
    rank = models.PositiveSmallIntegerField(default=1)
    status = models.CharField(
        max_length=20,
        choices=Status.choices,
        default=Status.SUGGESTED,
    )
    reasoning = models.TextField(blank=True)
    reviewed_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="reviewed_match_suggestions",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    reviewed_at = models.DateTimeField(null=True, blank=True)
    metadata = models.JSONField(default=dict, blank=True)

    class Meta:
        ordering = ("rank", "-similarity_score")
        constraints = [
            models.UniqueConstraint(
                fields=("fragment", "candidate_fragment"),
                name="unique_fragment_match_candidate",
            )
        ]

    def clean(self):
        if self.fragment_id and self.fragment_id == self.candidate_fragment_id:
            raise ValidationError("A fragment cannot be suggested as a match to itself.")

    def __str__(self):
        return f"{self.fragment.fragment_code} -> {self.candidate_fragment.fragment_code}"
