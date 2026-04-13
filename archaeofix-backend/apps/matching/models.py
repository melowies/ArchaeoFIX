from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.utils import timezone
from pgvector.django import VectorField

from apps.common.models import BaseModel


class FragmentEmbedding(BaseModel):
    fragment = models.ForeignKey(
        "ceramics.CeramicFragment",
        related_name="embeddings",
        on_delete=models.CASCADE,
    )
    model_name = models.CharField(max_length=100)
    vector_data = VectorField(dimensions=768, null=True, blank=True)

    class Meta:
        ordering = ("-created_at",)
        constraints = [
            models.UniqueConstraint(
                fields=("fragment", "model_name"),
                name="unique_fragment_embedding_model",
            )
        ]

    def __str__(self):
        return f"{self.fragment.fragment_code} - {self.model_name}"


class AIMatchCandidate(BaseModel):
    class SuggestionSource(models.TextChoices):
        AI = "AI", "AI Surfaced"
        EXPERT = "EXPERT", "Expert Surfaced"

    class SuggestionStatus(models.TextChoices):
        PENDING = "PENDING", "Pending"
        REVIEWED = "REVIEWED", "Reviewed"

    source_fragment = models.ForeignKey(
        "ceramics.CeramicFragment",
        related_name="ai_match_suggestions",
        on_delete=models.CASCADE,
    )
    candidate_fragment = models.ForeignKey(
        "ceramics.CeramicFragment",
        related_name="ai_candidate_for",
        on_delete=models.CASCADE,
    )
    score = models.DecimalField(
        max_digits=6,
        decimal_places=5,
        validators=[MinValueValidator(0), MaxValueValidator(1)],
    )
    suggestion_source = models.CharField(
        max_length=20,
        choices=SuggestionSource.choices,
        default=SuggestionSource.AI,
    )
    surfaced_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="surfaced_match_candidates",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    rank_order = models.PositiveIntegerField(default=1)
    reason = models.TextField(blank=True)
    suggestion_status = models.CharField(
        max_length=20,
        choices=SuggestionStatus.choices,
        default=SuggestionStatus.PENDING,
    )
    generated_at = models.DateTimeField(default=timezone.now)

    class Meta:
        ordering = ("source_fragment", "rank_order", "-score")
        constraints = [
            models.UniqueConstraint(
                fields=("source_fragment", "candidate_fragment"),
                name="unique_ai_candidate_pair",
            )
        ]

    def clean(self):
        if self.source_fragment_id == self.candidate_fragment_id:
            raise ValidationError("A fragment cannot be a match candidate for itself.")

    def __str__(self):
        return (
            f"{self.source_fragment.fragment_code} -> "
            f"{self.candidate_fragment.fragment_code}"
        )


class ExpertReview(BaseModel):
    class Decision(models.TextChoices):
        APPROVED = "APPROVED", "Approved"
        REJECTED = "REJECTED", "Rejected"
        NEEDS_REVIEW = "NEEDS_REVIEW", "Needs Review"

    candidate = models.ForeignKey(
        AIMatchCandidate,
        related_name="expert_reviews",
        on_delete=models.CASCADE,
    )
    expert_user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="expert_reviews",
        on_delete=models.PROTECT,
    )
    decision = models.CharField(max_length=20, choices=Decision.choices)
    note = models.TextField(blank=True)
    reviewed_at = models.DateTimeField(default=timezone.now)

    class Meta:
        ordering = ("-reviewed_at",)
        constraints = [
            models.UniqueConstraint(
                fields=("candidate", "expert_user"),
                name="unique_expert_review_per_candidate",
            )
        ]

    def __str__(self):
        return f"Review {self.candidate_id} by {self.expert_user.email}"


class ManualMatch(BaseModel):
    fragment_a = models.ForeignKey(
        "ceramics.CeramicFragment",
        related_name="manual_match_as_a",
        on_delete=models.CASCADE,
    )
    fragment_b = models.ForeignKey(
        "ceramics.CeramicFragment",
        related_name="manual_match_as_b",
        on_delete=models.CASCADE,
    )
    expert_user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="manual_matches",
        on_delete=models.PROTECT,
    )
    note = models.TextField(blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("-created_at",)
        constraints = [
            models.UniqueConstraint(
                fields=("fragment_a", "fragment_b", "expert_user"),
                name="unique_manual_match_directional",
            )
        ]

    def clean(self):
        if self.fragment_a_id == self.fragment_b_id:
            raise ValidationError("fragment_a and fragment_b cannot be the same fragment.")

        reverse_exists = ManualMatch.objects.filter(
            fragment_a_id=self.fragment_b_id,
            fragment_b_id=self.fragment_a_id,
            expert_user_id=self.expert_user_id,
        )
        if self.pk:
            reverse_exists = reverse_exists.exclude(pk=self.pk)

        if reverse_exists.exists():
            raise ValidationError("A reverse manual match already exists for this expert.")

    def __str__(self):
        return f"{self.fragment_a.fragment_code} <-> {self.fragment_b.fragment_code}"
