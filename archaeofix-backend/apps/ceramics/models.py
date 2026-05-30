import uuid
from decimal import Decimal
from pathlib import Path

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.utils import timezone

from apps.common.models import BaseModel


def fragment_image_upload_to(instance, filename):
    extension = Path(filename).suffix.lower()
    return f"fragments/{instance.fragment_id}/{uuid.uuid4()}{extension}"


class CeramicFragment(BaseModel):
    class CaptureSource(models.TextChoices):
        QR = "QR", "QR"
        MANUAL = "MANUAL", "Manual"

    class Part(models.TextChoices):
        RIM = "RIM", "Rim"
        BODY = "BODY", "Body"
        BASE = "BASE", "Base"
        HANDLE = "HANDLE", "Handle"
        SPOUT = "SPOUT", "Spout"
        OTHER = "OTHER", "Other"

    class Status(models.TextChoices):
        DRAFT = "DRAFT", "Draft"
        PHOTOS_UPLOADED = "PHOTOS_UPLOADED", "Photos Uploaded"
        QR_LINKED = "QR_LINKED", "QR Linked"
        PENDING_REVIEW = "PENDING_REVIEW", "Pending Review"
        AI_SUGGESTED = "AI_SUGGESTED", "AI Suggested"
        UNDER_REVIEW = "UNDER_REVIEW", "Under Review"
        MATCHED = "MATCHED", "Matched"
        FINALIZED = "FINALIZED", "Finalized"
        ARCHIVED = "ARCHIVED", "Archived"

    fragment_code = models.CharField(max_length=80, unique=True)
    title = models.CharField(max_length=150)
    description = models.TextField(blank=True)
    material = models.CharField(max_length=100)
    color = models.CharField(max_length=100)
    condition_note = models.TextField(blank=True)
    fragment_part = models.CharField(
        max_length=20,
        choices=Part.choices,
        blank=True,
    )
    field_note = models.TextField(blank=True)
    captured_qr_value = models.CharField(max_length=255, blank=True)
    capture_source = models.CharField(
        max_length=20,
        choices=CaptureSource.choices,
        default=CaptureSource.MANUAL,
    )
    status = models.CharField(
        max_length=24,
        choices=Status.choices,
        default=Status.DRAFT,
        db_index=True,
    )
    site = models.ForeignKey(
        "fieldwork.ExcavationSite",
        related_name="fragments",
        on_delete=models.PROTECT,
    )
    work_unit = models.ForeignKey(
        "fieldwork.WorkUnit",
        related_name="fragments",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    find_spot = models.ForeignKey(
        "fieldwork.FindSpot",
        related_name="fragments",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="created_fragments",
        on_delete=models.PROTECT,
    )
    current_reviewer = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="reviewing_fragments",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    submitted_for_review_at = models.DateTimeField(null=True, blank=True)
    finalized_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ("-created_at", "fragment_code")

    def clean(self):
        if self.work_unit_id and self.work_unit.site_id != self.site_id:
            raise ValidationError("Selected work unit must belong to the same site as the fragment.")

        if self.find_spot_id and self.find_spot.site_id != self.site_id:
            raise ValidationError("Selected find spot must belong to the same site as the fragment.")

        if (
            self.work_unit_id
            and self.find_spot_id
            and self.find_spot.work_unit_id
            and self.find_spot.work_unit_id != self.work_unit_id
        ):
            raise ValidationError(
                "When find spot has a work unit, it must match the fragment work unit."
            )

    def __str__(self):
        return self.fragment_code


class FragmentImage(BaseModel):
    fragment = models.ForeignKey(
        CeramicFragment,
        related_name="images",
        on_delete=models.CASCADE,
    )
    file_path = models.ImageField(upload_to=fragment_image_upload_to)
    is_primary = models.BooleanField(default=False)
    caption = models.CharField(max_length=255, blank=True)
    image_order = models.PositiveIntegerField(default=0)
    uploaded_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="uploaded_fragment_images",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )

    class Meta:
        ordering = ("fragment__fragment_code", "image_order", "created_at")
        constraints = [
            models.UniqueConstraint(
                fields=("fragment", "image_order"),
                name="unique_fragment_image_order",
            )
        ]

    def __str__(self):
        return f"{self.fragment.fragment_code} image #{self.image_order}"


class FragmentActivity(BaseModel):
    class Action(models.TextChoices):
        CREATED = "CREATED", "Created"
        DRAFT_SAVED = "DRAFT_SAVED", "Draft Saved"
        SUBMITTED_FOR_REVIEW = "SUBMITTED_FOR_REVIEW", "Submitted For Review"
        LOCATION_UPDATED = "LOCATION_UPDATED", "Location Updated"
        BASIC_INFO_UPDATED = "BASIC_INFO_UPDATED", "Basic Info Updated"
        FIELD_NOTE_UPDATED = "FIELD_NOTE_UPDATED", "Field Note Updated"
        PHOTO_ADDED = "PHOTO_ADDED", "Photo Added"
        PHOTO_REMOVED = "PHOTO_REMOVED", "Photo Removed"
        PHOTOS_REORDERED = "PHOTOS_REORDERED", "Photos Reordered"
        FINALIZED = "FINALIZED", "Finalized"

    fragment = models.ForeignKey(
        CeramicFragment,
        related_name="activities",
        on_delete=models.CASCADE,
    )
    site = models.ForeignKey(
        "fieldwork.ExcavationSite",
        related_name="fragment_activities",
        on_delete=models.CASCADE,
    )
    actor = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="fragment_activities",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    action = models.CharField(max_length=40, choices=Action.choices)
    description = models.CharField(max_length=255)
    metadata = models.JSONField(default=dict, blank=True)

    class Meta:
        ordering = ("-created_at", "-id")
        indexes = [
            models.Index(fields=("site", "created_at"), name="fragact_site_created_idx"),
            models.Index(fields=("fragment", "created_at"), name="fragact_fragment_created_idx"),
        ]

    def clean(self):
        if self.fragment_id and self.site_id and self.fragment.site_id != self.site_id:
            raise ValidationError("Fragment activity site must match the fragment site.")

    def __str__(self):
        return f"{self.fragment.fragment_code} - {self.action}"


class BrokenEdgeCandidate(BaseModel):
    class ReviewStatus(models.TextChoices):
        AUTO_GENERATED = "AUTO_GENERATED", "Auto-generated"
        APPROVED = "APPROVED", "Approved"
        REJECTED = "REJECTED", "Rejected"
        UNCERTAIN = "UNCERTAIN", "Uncertain"

    class ProposalFamily(models.TextChoices):
        JAGGED = "JAGGED", "Jagged"
        LONG_STRAIGHT = "LONG_STRAIGHT", "Long straight"
        MIXED = "MIXED", "Mixed"
        UNKNOWN = "UNKNOWN", "Unknown"

    fragment = models.ForeignKey(
        CeramicFragment,
        related_name="broken_edge_candidates",
        on_delete=models.CASCADE,
    )
    image = models.ForeignKey(
        FragmentImage,
        related_name="broken_edge_candidates",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    candidate_code = models.CharField(max_length=180, db_index=True)
    local_id = models.CharField(max_length=32, blank=True)
    extraction_version = models.CharField(
        max_length=80,
        default="break_edge_candidate_extraction:v1",
    )
    source_mask_path = models.CharField(max_length=500, blank=True)
    source_contour_path = models.CharField(max_length=500, blank=True)
    start_contour_index = models.PositiveIntegerField(default=0)
    end_contour_index = models.PositiveIntegerField(default=0)
    contour_points = models.JSONField(default=list, blank=True)
    simplified_points = models.JSONField(default=list, blank=True)
    metrics = models.JSONField(default=dict, blank=True)
    score_components = models.JSONField(default=dict, blank=True)
    score = models.DecimalField(
        max_digits=6,
        decimal_places=5,
        default=Decimal("0"),
        validators=[MinValueValidator(0), MaxValueValidator(1)],
    )
    proposal_family = models.CharField(
        max_length=24,
        choices=ProposalFamily.choices,
        default=ProposalFamily.UNKNOWN,
    )
    proposal_source = models.CharField(max_length=80, blank=True)
    review_status = models.CharField(
        max_length=24,
        choices=ReviewStatus.choices,
        default=ReviewStatus.AUTO_GENERATED,
        db_index=True,
    )
    review_note = models.TextField(blank=True)
    reviewed_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="reviewed_broken_edge_candidates",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    reviewed_at = models.DateTimeField(null=True, blank=True)
    generated_at = models.DateTimeField(default=timezone.now)
    source_payload = models.JSONField(default=dict, blank=True)

    class Meta:
        ordering = ("fragment", "review_status", "-score", "candidate_code")
        constraints = [
            models.UniqueConstraint(
                fields=("fragment", "candidate_code"),
                name="unique_broken_edge_candidate_per_fragment",
            )
        ]
        indexes = [
            models.Index(
                fields=("fragment", "review_status"),
                name="brkedge_fragment_status_idx",
            ),
            models.Index(fields=("fragment", "-score"), name="brkedge_fragment_score_idx"),
        ]

    def clean(self):
        if self.image_id and self.image.fragment_id != self.fragment_id:
            raise ValidationError("Broken-edge candidate image must belong to the same fragment.")

    def __str__(self):
        return f"{self.fragment.fragment_code} - {self.candidate_code}"
