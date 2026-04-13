from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("fieldwork", "0004_findspot_operational_note_findspot_spot_code_and_more"),
    ]

    operations = [
        migrations.AddField(
            model_name="workunit",
            name="boundary_points",
            field=models.JSONField(blank=True, default=list),
        ),
        migrations.AddField(
            model_name="workunit",
            name="center_latitude",
            field=models.DecimalField(
                blank=True,
                decimal_places=6,
                max_digits=9,
                null=True,
            ),
        ),
        migrations.AddField(
            model_name="workunit",
            name="center_longitude",
            field=models.DecimalField(
                blank=True,
                decimal_places=6,
                max_digits=9,
                null=True,
            ),
        ),
    ]
