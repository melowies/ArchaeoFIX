from django.db import migrations


def seed_roles(apps, schema_editor):
    Role = apps.get_model("accounts", "Role")
    roles = [
        (
            "FIELD_STAFF",
            "Field personnel working directly in excavation operations.",
        ),
        (
            "EXPERT_ARCHAEOLOGIST",
            "Specialist archaeologist responsible for expert interpretation.",
        ),
        (
            "SUPERVISOR",
            "Supervisor role with broader operational oversight.",
        ),
    ]

    for name, description in roles:
        Role.objects.get_or_create(name=name, defaults={"description": description})


def unseed_roles(apps, schema_editor):
    Role = apps.get_model("accounts", "Role")
    Role.objects.filter(
        name__in=["FIELD_STAFF", "EXPERT_ARCHAEOLOGIST", "SUPERVISOR"]
    ).delete()


class Migration(migrations.Migration):
    dependencies = [
        ("accounts", "0002_initial"),
    ]

    operations = [
        migrations.RunPython(seed_roles, unseed_roles),
    ]
