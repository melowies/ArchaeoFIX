from django.core.exceptions import ValidationError
from django.db import models

from apps.common.models import BaseModel


class ExcavationSite(BaseModel):
    name = models.CharField(max_length=200)
    code = models.CharField(max_length=50, unique=True)
    description = models.TextField(blank=True)
    country = models.CharField(max_length=100, blank=True)
    region = models.CharField(max_length=100, blank=True)
    location_notes = models.TextField(blank=True)
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(
        max_digits=9, decimal_places=6, null=True, blank=True
    )

    class Meta:
        ordering = ("name",)
        verbose_name = "Excavation site"
        verbose_name_plural = "Excavation sites"

    def __str__(self):
        return f"{self.code} - {self.name}"


class FindSpot(BaseModel):
    site = models.ForeignKey(
        ExcavationSite,
        related_name="find_spots",
        on_delete=models.PROTECT,
    )
    code = models.CharField(max_length=50)
    name = models.CharField(max_length=150, blank=True)
    context = models.CharField(max_length=150, blank=True)
    manual_location_description = models.TextField(blank=True)
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(
        max_digits=9, decimal_places=6, null=True, blank=True
    )
    notes = models.TextField(blank=True)

    class Meta:
        ordering = ("site__name", "code")
        constraints = [
            models.UniqueConstraint(
                fields=("site", "code"),
                name="unique_find_spot_code_per_site",
            )
        ]

    def __str__(self):
        label = self.name or self.code
        return f"{self.site.code}:{label}"


class QRTag(BaseModel):
    code = models.CharField(max_length=100, unique=True)
    site = models.ForeignKey(
        ExcavationSite,
        related_name="qr_tags",
        on_delete=models.PROTECT,
    )
    find_spot = models.ForeignKey(
        FindSpot,
        related_name="qr_tags",
        on_delete=models.PROTECT,
        null=True,
        blank=True,
    )
    notes = models.TextField(blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("code",)

    def clean(self):
        if self.find_spot and self.find_spot.site_id != self.site_id:
            raise ValidationError("The selected find spot must belong to the QR tag site.")

    def __str__(self):
        return self.code
