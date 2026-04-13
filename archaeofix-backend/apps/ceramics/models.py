import uuid
from pathlib import Path

from django.conf import settings
from django.core.exceptions import ValidationError
from django.db import models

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
