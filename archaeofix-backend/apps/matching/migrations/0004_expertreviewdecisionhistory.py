import django.db.models.deletion
import django.utils.timezone
from django.conf import settings
from django.db import migrations, models


def backfill_decision_history(apps, schema_editor):
    ExpertReview = apps.get_model("matching", "ExpertReview")
    ExpertReviewDecisionHistory = apps.get_model(
        "matching",
        "ExpertReviewDecisionHistory",
    )
    rows = [
        ExpertReviewDecisionHistory(
            candidate_id=review.candidate_id,
            expert_user_id=review.expert_user_id,
            decision=review.decision,
            note=review.note,
            reviewed_at=review.reviewed_at,
            created_at=review.created_at,
            updated_at=review.updated_at,
        )
        for review in ExpertReview.objects.all().iterator()
    ]
    ExpertReviewDecisionHistory.objects.bulk_create(rows, batch_size=500)


class Migration(migrations.Migration):

    dependencies = [
        ("matching", "0003_aimatchcandidate_pipeline_metadata"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="ExpertReviewDecisionHistory",
            fields=[
                ("id", models.BigAutoField(primary_key=True, serialize=False)),
                ("created_at", models.DateTimeField(auto_now_add=True, db_index=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                (
                    "decision",
                    models.CharField(
                        choices=[
                            ("APPROVED", "Approved"),
                            ("REJECTED", "Rejected"),
                            ("NEEDS_REVIEW", "Needs Review"),
                        ],
                        max_length=20,
                    ),
                ),
                ("note", models.TextField(blank=True)),
                (
                    "reviewed_at",
                    models.DateTimeField(default=django.utils.timezone.now),
                ),
                (
                    "candidate",
                    models.ForeignKey(
                        on_delete=django.db.models.deletion.CASCADE,
                        related_name="decision_history",
                        to="matching.aimatchcandidate",
                    ),
                ),
                (
                    "expert_user",
                    models.ForeignKey(
                        on_delete=django.db.models.deletion.PROTECT,
                        related_name="expert_review_decision_history",
                        to=settings.AUTH_USER_MODEL,
                    ),
                ),
            ],
            options={
                "ordering": ("-reviewed_at", "-id"),
            },
        ),
        migrations.RunPython(
            backfill_decision_history,
            reverse_code=migrations.RunPython.noop,
        ),
    ]
