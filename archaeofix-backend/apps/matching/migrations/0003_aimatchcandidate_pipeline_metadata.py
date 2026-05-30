import django.core.validators
from django.db import migrations, models

import apps.matching.models


class Migration(migrations.Migration):

    dependencies = [
        ("matching", "0002_aimatchcandidate_suggestion_source_and_more"),
    ]

    operations = [
        migrations.AddField(
            model_name="aimatchcandidate",
            name="confidence",
            field=models.DecimalField(
                blank=True,
                decimal_places=5,
                max_digits=6,
                null=True,
                validators=[
                    django.core.validators.MinValueValidator(0),
                    django.core.validators.MaxValueValidator(1),
                ],
            ),
        ),
        migrations.AddField(
            model_name="aimatchcandidate",
            name="merge_score",
            field=models.DecimalField(
                blank=True,
                decimal_places=5,
                max_digits=6,
                null=True,
                validators=[
                    django.core.validators.MinValueValidator(0),
                    django.core.validators.MaxValueValidator(1),
                ],
            ),
        ),
        migrations.AddField(
            model_name="aimatchcandidate",
            name="pipeline_payload",
            field=models.JSONField(blank=True, default=dict),
        ),
        migrations.AddField(
            model_name="aimatchcandidate",
            name="pipeline_status",
            field=models.CharField(blank=True, db_index=True, max_length=40),
        ),
        migrations.AddField(
            model_name="aimatchcandidate",
            name="pipeline_version",
            field=models.CharField(blank=True, max_length=80),
        ),
        migrations.AddField(
            model_name="aimatchcandidate",
            name="reconstruction_preview",
            field=models.ImageField(
                blank=True,
                null=True,
                upload_to=apps.matching.models.match_preview_upload_to,
            ),
        ),
        migrations.AddField(
            model_name="aimatchcandidate",
            name="reconstruction_score",
            field=models.DecimalField(
                blank=True,
                decimal_places=5,
                max_digits=6,
                null=True,
                validators=[
                    django.core.validators.MinValueValidator(0),
                    django.core.validators.MaxValueValidator(1),
                ],
            ),
        ),
    ]
