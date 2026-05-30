from decimal import Decimal

import django.core.validators
import django.db.models.deletion
import django.utils.timezone
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("ceramics", "0003_ceramicfragment_captured_qr_value"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="BrokenEdgeCandidate",
            fields=[
                (
                    "id",
                    models.BigAutoField(primary_key=True, serialize=False),
                ),
                ("created_at", models.DateTimeField(auto_now_add=True, db_index=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("candidate_code", models.CharField(db_index=True, max_length=180)),
                ("local_id", models.CharField(blank=True, max_length=32)),
                (
                    "extraction_version",
                    models.CharField(
                        default="break_edge_candidate_extraction:v1",
                        max_length=80,
                    ),
                ),
                ("source_mask_path", models.CharField(blank=True, max_length=500)),
                ("source_contour_path", models.CharField(blank=True, max_length=500)),
                ("start_contour_index", models.PositiveIntegerField(default=0)),
                ("end_contour_index", models.PositiveIntegerField(default=0)),
                ("contour_points", models.JSONField(blank=True, default=list)),
                ("simplified_points", models.JSONField(blank=True, default=list)),
                ("metrics", models.JSONField(blank=True, default=dict)),
                ("score_components", models.JSONField(blank=True, default=dict)),
                (
                    "score",
                    models.DecimalField(
                        decimal_places=5,
                        default=Decimal("0"),
                        max_digits=6,
                        validators=[
                            django.core.validators.MinValueValidator(0),
                            django.core.validators.MaxValueValidator(1),
                        ],
                    ),
                ),
                (
                    "proposal_family",
                    models.CharField(
                        choices=[
                            ("JAGGED", "Jagged"),
                            ("LONG_STRAIGHT", "Long straight"),
                            ("MIXED", "Mixed"),
                            ("UNKNOWN", "Unknown"),
                        ],
                        default="UNKNOWN",
                        max_length=24,
                    ),
                ),
                ("proposal_source", models.CharField(blank=True, max_length=80)),
                (
                    "review_status",
                    models.CharField(
                        choices=[
                            ("AUTO_GENERATED", "Auto-generated"),
                            ("APPROVED", "Approved"),
                            ("REJECTED", "Rejected"),
                            ("UNCERTAIN", "Uncertain"),
                        ],
                        db_index=True,
                        default="AUTO_GENERATED",
                        max_length=24,
                    ),
                ),
                ("review_note", models.TextField(blank=True)),
                ("reviewed_at", models.DateTimeField(blank=True, null=True)),
                (
                    "generated_at",
                    models.DateTimeField(default=django.utils.timezone.now),
                ),
                ("source_payload", models.JSONField(blank=True, default=dict)),
                (
                    "fragment",
                    models.ForeignKey(
                        on_delete=django.db.models.deletion.CASCADE,
                        related_name="broken_edge_candidates",
                        to="ceramics.ceramicfragment",
                    ),
                ),
                (
                    "image",
                    models.ForeignKey(
                        blank=True,
                        null=True,
                        on_delete=django.db.models.deletion.SET_NULL,
                        related_name="broken_edge_candidates",
                        to="ceramics.fragmentimage",
                    ),
                ),
                (
                    "reviewed_by",
                    models.ForeignKey(
                        blank=True,
                        null=True,
                        on_delete=django.db.models.deletion.SET_NULL,
                        related_name="reviewed_broken_edge_candidates",
                        to=settings.AUTH_USER_MODEL,
                    ),
                ),
            ],
            options={
                "ordering": ("fragment", "review_status", "-score", "candidate_code"),
            },
        ),
        migrations.AddConstraint(
            model_name="brokenedgecandidate",
            constraint=models.UniqueConstraint(
                fields=("fragment", "candidate_code"),
                name="unique_broken_edge_candidate_per_fragment",
            ),
        ),
        migrations.AddIndex(
            model_name="brokenedgecandidate",
            index=models.Index(
                fields=("fragment", "review_status"),
                name="brkedge_fragment_status_idx",
            ),
        ),
        migrations.AddIndex(
            model_name="brokenedgecandidate",
            index=models.Index(
                fields=("fragment", "-score"),
                name="brkedge_fragment_score_idx",
            ),
        ),
    ]
