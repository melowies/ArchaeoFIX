import uuid
from pathlib import Path

from django.conf import settings
from django.db import models
from django.utils import timezone

from apps.common.models import BaseModel


def fragment_image_upload_to(instance, filename):
    extension = Path(filename).suffix.lower()
    return f"fragments/{instance.fragment_id}/{uuid.uuid4()}{extension}"


class CeramicFragment(BaseModel):
    class Status(models.TextChoices):
        DRAFT = "draft", "Draft"
        DOCUMENTED = "documented", "Documented"
        QUEUED_FOR_MATCHING = "queued_for_matching", "Queued For Matching"
        PROCESSED = "processed", "Processed"

    fragment_code = models.CharField(max_length=80, unique=True)
    title = models.CharField(max_length=150)
    description = models.TextField(blank=True)
    find_spot = models.ForeignKey(
        "fieldwork.FindSpot",
        related_name="fragments",
        on_delete=models.PROTECT,
    )
    qr_tag = models.OneToOneField(
        "fieldwork.QRTag",
        related_name="fragment",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="created_fragments",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    recorded_at = models.DateTimeField(default=timezone.now)
    status = models.CharField(
        max_length=24,
        choices=Status.choices,
        default=Status.DOCUMENTED,
        db_index=True,
    )
    material = models.CharField(max_length=100, default="ceramic")
    ware_type = models.CharField(max_length=120, blank=True)
    fabric_description = models.TextField(blank=True)
    surface_treatment = models.CharField(max_length=120, blank=True)
    color = models.CharField(max_length=120, blank=True)
    preservation_state = models.CharField(max_length=120, blank=True)
    period = models.CharField(max_length=120, blank=True)
    height_mm = models.DecimalField(max_digits=8, decimal_places=2, null=True, blank=True)
    width_mm = models.DecimalField(max_digits=8, decimal_places=2, null=True, blank=True)
    thickness_mm = models.DecimalField(
        max_digits=8, decimal_places=2, null=True, blank=True
    )
    weight_g = models.DecimalField(max_digits=8, decimal_places=2, null=True, blank=True)
    is_diagnostic = models.BooleanField(default=False)
    notes = models.TextField(blank=True)

    class Meta:
        ordering = ("-recorded_at", "fragment_code")

    def __str__(self):
        return self.fragment_code


class FragmentImage(BaseModel):
    fragment = models.ForeignKey(
        CeramicFragment,
        related_name="images",
        on_delete=models.CASCADE,
    )
    image = models.ImageField(upload_to=fragment_image_upload_to)
    caption = models.CharField(max_length=255, blank=True)
    is_primary = models.BooleanField(default=False)
    uploaded_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        related_name="uploaded_fragment_images",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )

    class Meta:
        ordering = ("fragment__fragment_code", "created_at")

    def __str__(self):
        return f"{self.fragment.fragment_code} image"
