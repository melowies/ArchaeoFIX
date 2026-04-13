from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("matching", "0001_initial"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.AddField(
            model_name="aimatchcandidate",
            name="suggestion_source",
            field=models.CharField(
                choices=[("AI", "AI Surfaced"), ("EXPERT", "Expert Surfaced")],
                default="AI",
                max_length=20,
            ),
        ),
        migrations.AddField(
            model_name="aimatchcandidate",
            name="surfaced_by",
            field=models.ForeignKey(
                blank=True,
                null=True,
                on_delete=models.SET_NULL,
                related_name="surfaced_match_candidates",
                to=settings.AUTH_USER_MODEL,
            ),
        ),
    ]
