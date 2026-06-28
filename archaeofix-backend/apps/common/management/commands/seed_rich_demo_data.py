import hashlib
from datetime import date, datetime, timedelta

from django.core.management.base import BaseCommand, CommandError
from django.db import connection, transaction
from django.db.migrations.recorder import MigrationRecorder
from django.utils import timezone

from apps.accounts.models import Role, SiteInvitation, SiteMembership, User
from apps.ceramics.models import CeramicFragment, FragmentActivity, FragmentImage
from apps.fieldwork.models import (
    ContextLocus,
    ExcavationSite,
    FindSpot,
    PermitRenewalRequest,
    QrTag,
    Team,
    WorkUnit,
    WorkUnitAssignment,
)


def demo_dt(year, month, day, hour=9, minute=0):
    return timezone.make_aware(datetime(year, month, day, hour, minute))


def _role_display(role_name):
    return role_name.replace("_", " ").title()


class Command(BaseCommand):
    help = (
        "Seed a rich demo dataset with multi-site memberships, mixed permit "
        "states, supervisor coverage, field staff assignments, fragment "
        "activity, and realistic mobile-ready field data. "
        "Use --reset to wipe existing domain data first."
    )

    ROLE_DEFINITIONS = (
        (Role.Name.FIELD_STAFF, "Field personnel supporting excavation operations."),
        (
            Role.Name.EXPERT_ARCHAEOLOGIST,
            "Specialist archaeologist responsible for expert review and interpretation.",
        ),
        (Role.Name.SUPERVISOR, "Site supervisor with operational oversight."),
    )

    USER_DEFINITIONS = (
        {
            "key": "selin",
            "role_name": Role.Name.SUPERVISOR,
            "email": "supervisor.1@archaeofix.org",
            "full_name": "Supervisor 1",
            "password": "ArchaeoFix-Supervisor1",
            "active_site_key": "gordion",
            "legacy_emails": ("supervisor.legacy.1@archaeofix.org",),
            "legacy_full_names": ("Supervisor Legacy 1",),
        },
        {
            "key": "emre",
            "role_name": Role.Name.SUPERVISOR,
            "email": "supervisor.2@archaeofix.org",
            "full_name": "Supervisor 2",
            "password": "ArchaeoFix-Supervisor1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "zeynep",
            "role_name": Role.Name.SUPERVISOR,
            "email": "supervisor.3@archaeofix.org",
            "full_name": "Supervisor 3",
            "password": "ArchaeoFix-Supervisor1",
            "active_site_key": "hattusa",
        },
        {
            "key": "ayse",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.1@archaeofix.org",
            "full_name": "Field Staff 1",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "gordion",
        },
        {
            "key": "mehmet",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.2@archaeofix.org",
            "full_name": "Field Staff 2",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "gordion",
        },
        {
            "key": "elif",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.3@archaeofix.org",
            "full_name": "Field Staff 3",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "can",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.4@archaeofix.org",
            "full_name": "Field Staff 4",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "gordion",
        },
        {
            "key": "deniz",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.5@archaeofix.org",
            "full_name": "Field Staff 5",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "burcu",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.6@archaeofix.org",
            "full_name": "Field Staff 6",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "hattusa",
        },
        {
            "key": "onur",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.7@archaeofix.org",
            "full_name": "Field Staff 7",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "hattusa",
        },
        {
            "key": "melis",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "field.staff.8@archaeofix.org",
            "full_name": "Field Staff 8",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "kerem",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "expert.1@archaeofix.org",
            "full_name": "Expert 1",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "gordion",
        },
        {
            "key": "nazli",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "expert.2@archaeofix.org",
            "full_name": "Expert 2",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "murat",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "expert.3@archaeofix.org",
            "full_name": "Expert 3",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "gordion",
        },
        {
            "key": "selda",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "expert.4@archaeofix.org",
            "full_name": "Expert 4",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "hattusa",
        },
        {
            "key": "derya",
            "role_name": Role.Name.SUPERVISOR,
            "email": "mixed.role.1@archaeofix.org",
            "full_name": "Mixed Role 1",
            "password": "ArchaeoFix-Mixed1",
            "active_site_key": "gordion",
        },
    )

    SITE_DEFINITIONS = (
        {
            "key": "gordion",
            "site_code": "GORDION-2026-NORTH",
            "name": "Gordion North Mound Excavation",
            "description": "Primary active excavation site for supervisor dashboard and team operations.",
            "status": ExcavationSite.Status.ACTIVE,
            "permit_number": "PRM-GDN-2026-014",
            "permit_file": "mock-permits/gordion-2026-north.pdf",
            "permit_start_date": date(2026, 3, 1),
            "permit_end_date": date(2026, 10, 31),
            "created_by_key": "selin",
            "approved_by_key": "selin",
            "approved_at": demo_dt(2026, 3, 2, 10, 30),
        },
        {
            "key": "catalhoyuk",
            "site_code": "CATALHOYUK-2026-EAST",
            "name": "Catalhoyuk East Research Area",
            "description": "Secondary active site used for switch-site, invitation, and unit state coverage.",
            "status": ExcavationSite.Status.ACTIVE,
            "permit_number": "PRM-CHY-2026-022",
            "permit_file": "mock-permits/catalhoyuk-2026-east.pdf",
            "permit_start_date": date(2026, 2, 15),
            "permit_end_date": date(2026, 9, 20),
            "created_by_key": "emre",
            "approved_by_key": "emre",
            "approved_at": demo_dt(2026, 2, 17, 9, 45),
        },
        {
            "key": "hattusa",
            "site_code": "HATTUSA-2026-SURVEY",
            "name": "Hattusa Upper City Survey",
            "description": "Third active demo site used for AI review coverage and site switching.",
            "status": ExcavationSite.Status.ACTIVE,
            "permit_number": "PRM-HTT-2026-031",
            "permit_file": "mock-permits/hattusa-2026-survey.pdf",
            "permit_start_date": date(2026, 4, 10),
            "permit_end_date": date(2026, 11, 30),
            "created_by_key": "zeynep",
            "approved_by_key": "zeynep",
            "approved_at": demo_dt(2026, 4, 12, 10, 15),
        },
    )

    TEAM_DEFINITIONS = (
        {"key": "gordion_field", "site_key": "gordion", "name": "North Mound Field Documentation"},
        {"key": "gordion_review", "site_key": "gordion", "name": "Gordion Ceramic Review"},
        {"key": "catalhoyuk_field", "site_key": "catalhoyuk", "name": "East Area Recording Team"},
        {"key": "catalhoyuk_review", "site_key": "catalhoyuk", "name": "Catalhoyuk Specialist Review"},
        {"key": "hattusa_field", "site_key": "hattusa", "name": "Survey Planning Team"},
        {"key": "hattusa_review", "site_key": "hattusa", "name": "Permit Preparation Team"},
    )

    QR_SUFFIX_ALPHABET = "abcdefghijklmnopqrstuvwxyz"

    MEMBERSHIP_DEFINITIONS = (
        ("selin", "gordion", Role.Name.SUPERVISOR, None, "North Mound Lead"),
        ("zeynep", "gordion", Role.Name.SUPERVISOR, "selin", "Deputy Operations Lead"),
        ("ayse", "gordion", Role.Name.FIELD_STAFF, "selin", "Daily trench recording"),
        ("mehmet", "gordion", Role.Name.FIELD_STAFF, "selin", "Context logging"),
        ("can", "gordion", Role.Name.FIELD_STAFF, "selin", "QR-linked field checks"),
        ("melis", "gordion", Role.Name.FIELD_STAFF, "selin", "Photo log support"),
        ("kerem", "gordion", Role.Name.EXPERT_ARCHAEOLOGIST, "selin", "Primary ceramic reviewer"),
        ("murat", "gordion", Role.Name.EXPERT_ARCHAEOLOGIST, "selin", "Comparative diagnostics"),
        ("derya", "gordion", Role.Name.SUPERVISOR, "selin", "Cross-site operations lead"),
        ("emre", "catalhoyuk", Role.Name.SUPERVISOR, None, "East Area Lead"),
        ("selin", "catalhoyuk", Role.Name.SUPERVISOR, "emre", "Cross-site operations support"),
        ("ayse", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Sector E documentation"),
        ("mehmet", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Cross-site recording support"),
        ("elif", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Find registration"),
        ("deniz", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Daily context support"),
        ("melis", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Image synchronization"),
        ("derya", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Cross-site documentation support"),
        ("kerem", "catalhoyuk", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Specialist review"),
        ("nazli", "catalhoyuk", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Comparative study"),
        ("zeynep", "hattusa", Role.Name.SUPERVISOR, None, "Approval workflow lead"),
        ("selin", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Permit field follow-up"),
        ("emre", "hattusa", Role.Name.SUPERVISOR, "zeynep", "Upper City operations support"),
        ("elif", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Survey draft records"),
        ("burcu", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Planning support"),
        ("can", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Archive verification"),
        ("onur", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Historical record audit"),
        ("nazli", "hattusa", Role.Name.EXPERT_ARCHAEOLOGIST, "zeynep", "Survey interpretation"),
        ("murat", "hattusa", Role.Name.EXPERT_ARCHAEOLOGIST, "zeynep", "Survey ceramic review"),
        ("selda", "hattusa", Role.Name.EXPERT_ARCHAEOLOGIST, "zeynep", "Reference comparison"),
    )

    # Extra memberships used by the mobile site-switch flow. The default active
    # membership still matches USER_DEFINITIONS, but every demo account can move
    # to another site where its effective role changes.
    ROLE_TRANSITION_MEMBERSHIP_DEFINITIONS = (
        ("emre", "gordion", Role.Name.EXPERT_ARCHAEOLOGIST, "selin", "External ceramic review"),
        ("zeynep", "catalhoyuk", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Permit-era diagnostics"),
        ("derya", "hattusa", Role.Name.EXPERT_ARCHAEOLOGIST, "zeynep", "Mixed-role transition reviewer"),
        ("ayse", "hattusa", Role.Name.EXPERT_ARCHAEOLOGIST, "zeynep", "Field-to-expert review practice"),
        ("mehmet", "hattusa", Role.Name.SUPERVISOR, "zeynep", "Temporary survey lead"),
        ("elif", "gordion", Role.Name.EXPERT_ARCHAEOLOGIST, "selin", "Field-to-expert join checks"),
        ("can", "catalhoyuk", Role.Name.SUPERVISOR, "emre", "Temporary unit supervisor"),
        ("deniz", "gordion", Role.Name.EXPERT_ARCHAEOLOGIST, "selin", "Cross-site specialist check"),
        ("burcu", "catalhoyuk", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Survey specialist exchange"),
        ("onur", "gordion", Role.Name.SUPERVISOR, "selin", "Planning supervisor rotation"),
        ("melis", "hattusa", Role.Name.EXPERT_ARCHAEOLOGIST, "zeynep", "Image-review specialist rotation"),
        ("kerem", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Expert-to-field survey audit"),
        ("nazli", "gordion", Role.Name.FIELD_STAFF, "selin", "Expert-to-field recording pass"),
        ("murat", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Expert-to-field context audit"),
        ("selda", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Expert-to-field comparison pass"),
    )

    INVITATION_DEFINITIONS = (
        {"email": "field.staff.1@archaeofix.org", "site_key": "gordion", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.ACCEPTED, "team_key": "gordion_field", "invited_by_key": "selin", "accepted_by_key": "ayse"},
        {"email": "expert.1@archaeofix.org", "site_key": "gordion", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.ACCEPTED, "team_key": "gordion_review", "invited_by_key": "selin", "accepted_by_key": "kerem"},
        {"email": "expert.2@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.ACCEPTED, "team_key": "catalhoyuk_review", "invited_by_key": "emre", "accepted_by_key": "nazli"},
        {"email": "pending.field.1@archaeofix.org", "site_key": "gordion", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.PENDING, "team_key": "gordion_field", "invited_by_key": "selin", "accepted_by_key": None},
        {"email": "pending.field.2@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.PENDING, "team_key": "catalhoyuk_field", "invited_by_key": "emre", "accepted_by_key": None},
        {"email": "pending.expert.1@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.PENDING, "team_key": "catalhoyuk_review", "invited_by_key": "emre", "accepted_by_key": None},
        {"email": "expired.field@archaeofix.org", "site_key": "gordion", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.EXPIRED, "team_key": "gordion_field", "invited_by_key": "selin", "accepted_by_key": None},
        {"email": "expired.expert@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.EXPIRED, "team_key": "catalhoyuk_review", "invited_by_key": "emre", "accepted_by_key": None},
    )

    SITE_UNIT_BLUEPRINTS = {
        "gordion": [("A1", "North Mound Recording Area", WorkUnit.Status.ACTIVE, "gordion_field"), ("A2", "Stone Alignment Sweep", WorkUnit.Status.ACTIVE, "gordion_field"), ("B1", "Ceramic Concentration Review", WorkUnit.Status.ACTIVE, "gordion_review"), ("C1", "Archive Comparison Ledge", WorkUnit.Status.ACTIVE, "gordion_review"), ("D2", "Western Slope Exposure", WorkUnit.Status.ACTIVE, "gordion_field"), ("E1", "North Gate Sampling Queue", WorkUnit.Status.IN_REVIEW, "gordion_review"), ("F1", "Archive Sherd Holding Bench", WorkUnit.Status.ARCHIVED, "gordion_review")],
        "catalhoyuk": [("E1", "East Sector Surface Grid", WorkUnit.Status.ACTIVE, "catalhoyuk_field"), ("E2", "Layer III Diagnostic Bench", WorkUnit.Status.ACTIVE, "catalhoyuk_review"), ("F1", "House Cluster Recording", WorkUnit.Status.ACTIVE, "catalhoyuk_field"), ("G2", "Legacy Catalog Comparison", WorkUnit.Status.ACTIVE, "catalhoyuk_review"), ("H1", "Ash Lens Review Trench", WorkUnit.Status.ACTIVE, "catalhoyuk_review"), ("I1", "Oven Fill Specialist Queue", WorkUnit.Status.IN_REVIEW, "catalhoyuk_review"), ("J1", "Legacy Photo Sorting Shelf", WorkUnit.Status.ARCHIVED, "catalhoyuk_review")],
        "hattusa": [("S1", "Upper City Planning Block", WorkUnit.Status.ACTIVE, "hattusa_field"), ("S2", "Permit Boundary Walkover", WorkUnit.Status.ACTIVE, "hattusa_field"), ("T1", "Prior Survey Archive Set", WorkUnit.Status.ACTIVE, "hattusa_review"), ("T2", "Wall Alignment Notes", WorkUnit.Status.ACTIVE, "hattusa_field"), ("U1", "Application Evidence Package", WorkUnit.Status.ACTIVE, "hattusa_review"), ("V1", "Gate Terrace Review Queue", WorkUnit.Status.IN_REVIEW, "hattusa_review"), ("W1", "Archive Wall Segment Shelf", WorkUnit.Status.ARCHIVED, "hattusa_review")],
    }

    ASSIGNMENT_BLUEPRINTS = {
        ("gordion", "A1"): {"supervisors": ["selin"], "field": ["ayse", "can", "nazli"], "experts": ["kerem", "deniz"]},
        ("gordion", "A2"): {"supervisors": ["selin"], "field": ["ayse", "mehmet"], "experts": ["murat", "elif"]},
        ("gordion", "B1"): {"supervisors": ["zeynep"], "field": ["can", "melis"], "experts": ["kerem"]},
        ("gordion", "D2"): {"supervisors": ["zeynep"], "field": ["ayse", "can"], "experts": ["murat"]},
        ("catalhoyuk", "E1"): {"supervisors": ["emre", "can"], "field": ["elif", "ayse", "mehmet", "murat"], "experts": ["kerem", "zeynep"]},
        ("catalhoyuk", "E2"): {"supervisors": ["emre"], "field": ["elif", "deniz"], "experts": ["nazli", "burcu"]},
        ("catalhoyuk", "F1"): {"supervisors": ["emre"], "field": ["elif", "melis", "selda"], "experts": ["kerem"]},
        ("catalhoyuk", "H1"): {"supervisors": ["emre"], "field": ["deniz", "melis"], "experts": ["nazli"]},
        ("hattusa", "S1"): {"supervisors": ["zeynep", "mehmet"], "field": ["elif"], "experts": ["nazli", "ayse"]},
        ("hattusa", "S2"): {"supervisors": ["zeynep", "emre"], "field": ["burcu", "selin"], "experts": ["nazli", "selda"]},
        ("hattusa", "T2"): {"supervisors": ["zeynep"], "field": ["burcu", "elif", "onur"], "experts": ["nazli", "melis"]},
        ("hattusa", "U1"): {"supervisors": ["emre"], "field": ["can", "onur"], "experts": ["nazli", "derya", "murat"]},
    }

    SITE_CREATOR_ROTATIONS = {
        "gordion": ["ayse", "can", "mehmet", "ayse", "can", "melis"],
        "catalhoyuk": ["elif", "elif", "deniz", "melis", "ayse"],
        "hattusa": ["elif", "burcu", "can", "onur", "selin"],
    }

    LEGACY_SITE_RETIREMENTS = {
        "AI-DEMO-GORDION": "gordion",
        "AI-DEMO-CATALHOYUK": "catalhoyuk",
        "AI-DEMO-HATTUSA": "hattusa",
        "SAGALASSOS-2025-TERRACE": "hattusa",
    }

    RETIRED_FRAGMENT_CODE_PREFIXES = ("AI-DEMO-FR-", "SAGALASSOS-FR-")

    REQUIRED_MIGRATIONS = (
        ("accounts", "0005_sitemembership_assignment_label_and_more"),
        ("fieldwork", "0004_findspot_operational_note_findspot_spot_code_and_more"),
        ("ceramics", "0002_ceramicfragment_capture_source_and_more"),
    )

    REQUIRED_SCHEMA = {
        User._meta.db_table: {"active_membership_id"},
        SiteMembership._meta.db_table: {
            "assignment_label",
            "summary",
            "responsibilities_notes",
        },
        WorkUnit._meta.db_table: {"status", "title"},
        FindSpot._meta.db_table: {
            "context_locus_id",
            "spot_code",
            "title",
            "operational_note",
        },
        ContextLocus._meta.db_table: {
            "site_id",
            "work_unit_id",
            "code",
        },
        QrTag._meta.db_table: {
            "site_id",
            "target_type",
            "qr_value",
        },
        CeramicFragment._meta.db_table: {
            "capture_source",
            "field_note",
            "fragment_part",
            "submitted_for_review_at",
            "finalized_at",
        },
        FragmentActivity._meta.db_table: {
            "fragment_id",
            "site_id",
            "action",
            "description",
        },
        PermitRenewalRequest._meta.db_table: {
            "site_id",
            "requested_by_id",
            "note",
            "status",
        },
    }

    def add_arguments(self, parser):
        parser.add_argument("--reset", action="store_true", help="Delete existing domain data before seeding.")
        parser.add_argument(
            "--confirm-destructive-reset",
            action="store_true",
            help="Required with --reset because it deletes fragments, photos, reviews, sites, and users.",
        )

    def handle(self, *args, **options):
        self._ensure_schema_ready()
        if options["reset"] and not options["confirm_destructive_reset"]:
            raise CommandError(
                "--reset deletes fragments, photo records, review decisions, "
                "site data, memberships, and non-superuser demo accounts. "
                "Rerun with --confirm-destructive-reset only if you have a backup "
                "or intentionally want to wipe these records."
            )
        with transaction.atomic():
            if options["reset"]:
                self._reset_domain_data()
            roles = self._seed_roles()
            users = self._seed_users()
            sites = self._seed_sites(users)
            teams = self._seed_teams(sites)
            memberships = self._seed_memberships(users, sites, roles)
            self._set_active_memberships(users, memberships)
            self._seed_invitations(users, sites, teams, roles)
            units = self._seed_units(sites, teams)
            self._archive_unseeded_demo_units(sites, units)
            contexts = self._seed_context_loci(sites, units)
            find_spots = self._seed_find_spots(sites, units, contexts)
            self._seed_qr_tags(sites, units, contexts, find_spots)
            self._seed_assignments(units, memberships)
            self._seed_fragments(users, sites, units, contexts, find_spots)
            self._seed_renewal_requests(users, sites)
            self._retire_removed_demo_sites(sites, find_spots)
            self._delete_retired_demo_fragments()
        self._print_summary(sites, units, contexts, find_spots)

    def _ensure_schema_ready(self):
        missing_migrations = self._missing_required_migrations()
        missing_schema = self._missing_required_schema()

        if not missing_migrations and not missing_schema:
            return

        message_lines = [
            "seed_rich_demo_data requires the latest database schema before it can run.",
        ]

        if missing_migrations:
            formatted = ", ".join(f"{app}.{name}" for app, name in missing_migrations)
            message_lines.append(f"Missing migrations: {formatted}")

        if missing_schema:
            message_lines.append("Missing tables or columns:")
            for table_name, missing_columns in missing_schema.items():
                if missing_columns is None:
                    message_lines.append(f"  - {table_name} (table is missing)")
                    continue
                columns = ", ".join(missing_columns)
                message_lines.append(f"  - {table_name}: {columns}")

        message_lines.append("Run `python manage.py migrate` and retry.")
        raise CommandError("\n".join(message_lines))

    def _missing_required_migrations(self):
        migration_table = MigrationRecorder.Migration._meta.db_table
        existing_tables = set(connection.introspection.table_names())
        if migration_table not in existing_tables:
            return list(self.REQUIRED_MIGRATIONS)

        applied_migrations = set(
            MigrationRecorder.Migration.objects.values_list("app", "name")
        )
        return [
            migration
            for migration in self.REQUIRED_MIGRATIONS
            if migration not in applied_migrations
        ]

    def _missing_required_schema(self):
        existing_tables = set(connection.introspection.table_names())
        missing_schema = {}

        with connection.cursor() as cursor:
            for table_name, required_columns in self.REQUIRED_SCHEMA.items():
                if table_name not in existing_tables:
                    missing_schema[table_name] = None
                    continue

                existing_columns = {
                    column.name
                    for column in connection.introspection.get_table_description(
                        cursor, table_name
                    )
                }
                missing_columns = sorted(required_columns - existing_columns)
                if missing_columns:
                    missing_schema[table_name] = missing_columns

        return missing_schema

    def _reset_domain_data(self):
        FragmentActivity.objects.all().delete()
        FragmentImage.objects.all().delete()
        CeramicFragment.objects.all().delete()
        PermitRenewalRequest.objects.all().delete()
        WorkUnitAssignment.objects.all().delete()
        QrTag.objects.all().delete()
        SiteInvitation.objects.all().delete()
        SiteMembership.objects.all().delete()
        FindSpot.objects.all().delete()
        ContextLocus.objects.all().delete()
        WorkUnit.objects.all().delete()
        Team.objects.all().delete()
        ExcavationSite.objects.all().delete()
        User.objects.filter(is_superuser=False).delete()

    def _seed_roles(self):
        roles = {}
        for name, description in self.ROLE_DEFINITIONS:
            roles[name], _ = Role.objects.update_or_create(
                name=name,
                defaults={"description": description},
            )
        return roles

    def _seed_users(self):
        users = {}
        for definition in self.USER_DEFINITIONS:
            user = User.objects.filter(email=definition["email"]).first()

            if user is None:
                legacy_emails = tuple(definition.get("legacy_emails", ()))
                if legacy_emails:
                    user = User.objects.filter(email__in=legacy_emails).order_by("id").first()

            if user is None:
                legacy_full_names = tuple(definition.get("legacy_full_names", ()))
                if legacy_full_names:
                    user = User.objects.filter(full_name__in=legacy_full_names).order_by("id").first()

            is_new_user = user is None
            if user is None:
                user = User(email=definition["email"])

            user.email = definition["email"]
            user.full_name = definition["full_name"]
            user.is_active = True
            user.is_superuser = False
            if is_new_user:
                user.save()
            else:
                user.save(
                    update_fields=("email", "full_name", "is_active", "is_superuser", "updated_at")
                )
            user.set_password(definition["password"])
            user.save(update_fields=("password", "updated_at"))
            users[definition["key"]] = user
        return users

    def _seed_sites(self, users):
        sites = {}
        for definition in self.SITE_DEFINITIONS:
            approved_by = users.get(definition["approved_by_key"]) if definition["approved_by_key"] else None
            site, _ = ExcavationSite.objects.update_or_create(
                site_code=definition["site_code"],
                defaults={
                    "name": definition["name"],
                    "description": definition["description"],
                    "status": definition["status"],
                    "permit_number": definition["permit_number"],
                    "permit_file": definition["permit_file"],
                    "permit_start_date": definition["permit_start_date"],
                    "permit_end_date": definition["permit_end_date"],
                    "created_by": users[definition["created_by_key"]],
                    "approved_by": approved_by,
                    "approved_at": definition["approved_at"],
                },
            )
            sites[definition["key"]] = site
        return sites

    def _seed_teams(self, sites):
        teams = {}
        for definition in self.TEAM_DEFINITIONS:
            team, _ = Team.objects.update_or_create(
                site=sites[definition["site_key"]],
                name=definition["name"],
                defaults={
                    "description": f"{definition['name']} operations for {sites[definition['site_key']].name}.",
                    "is_active": True,
                },
            )
            teams[definition["key"]] = team
        return teams

    def _seed_memberships(self, users, sites, roles):
        memberships = {}
        base_time = demo_dt(2026, 3, 1, 8, 0)
        definitions = (
            self.MEMBERSHIP_DEFINITIONS
            + self.ROLE_TRANSITION_MEMBERSHIP_DEFINITIONS
        )
        for index, definition in enumerate(definitions):
            user_key, site_key, role_name, invited_by_key, assignment_label = definition
            assigned_at = base_time + timedelta(hours=index * 3)
            activated_at = assigned_at + timedelta(hours=1)
            membership, _ = SiteMembership.objects.update_or_create(
                user=users[user_key],
                site=sites[site_key],
                defaults={
                    "role": roles[role_name],
                    "invited_by": users.get(invited_by_key) if invited_by_key else None,
                    "is_active": True,
                    "assigned_at": assigned_at,
                    "activated_at": activated_at,
                    "deactivated_at": None,
                    "assignment_label": assignment_label,
                    "summary": self._membership_summary(role_name),
                    "responsibilities_notes": self._membership_notes(role_name, sites[site_key].name),
                },
            )
            memberships[(user_key, site_key)] = membership
        return memberships

    def _set_active_memberships(self, users, memberships):
        for definition in self.USER_DEFINITIONS:
            membership = memberships[(definition["key"], definition["active_site_key"])]
            user = users[definition["key"]]
            user.active_membership = membership
            user.save(update_fields=("active_membership", "updated_at"))

    def _seed_invitations(self, users, sites, teams, roles):
        accepted_base = demo_dt(2026, 3, 4, 14, 0)
        pending_base = demo_dt(2026, 3, 10, 11, 0)
        for index, definition in enumerate(self.INVITATION_DEFINITIONS):
            status_value = definition["status"]
            created_at = accepted_base + timedelta(hours=index * 4)
            expires_at = pending_base + timedelta(days=14 - index)
            if status_value == SiteInvitation.Status.EXPIRED:
                expires_at = demo_dt(2026, 3, 8, 17, 0) - timedelta(days=index)

            invitation, _ = SiteInvitation.objects.update_or_create(
                site=sites[definition["site_key"]],
                email=definition["email"],
                role=roles[definition["role"]],
                defaults={
                    "invited_by": users[definition["invited_by_key"]],
                    "status": status_value,
                    "expires_at": expires_at,
                    "accepted_at": created_at if status_value == SiteInvitation.Status.ACCEPTED else None,
                    "accepted_by": users.get(definition["accepted_by_key"]) if definition["accepted_by_key"] else None,
                    "team": teams[definition["team_key"]],
                    "message": f"{_role_display(definition['role'])} invitation for {sites[definition['site_key']].name}.",
                },
            )
            if invitation.created_at != created_at:
                SiteInvitation.objects.filter(pk=invitation.pk).update(created_at=created_at)

    def _seed_units(self, sites, teams):
        units = {}
        generated_qr_values = set()
        sector_map = {"gordion": "North Mound", "catalhoyuk": "East Area", "hattusa": "Upper City"}
        unit_index = 1
        for site_key, blueprints in self.SITE_UNIT_BLUEPRINTS.items():
            for slot, title, status_value, team_key in blueprints:
                code_prefix = sites[site_key].site_code.split("-", 1)[0]
                unit_code = f"{code_prefix}-{slot}-CTX{100 + unit_index}"
                qr_value = (
                    f"qr:{site_key}:{slot.lower()}:"
                    f"{self._randomish_qr_suffix(site_key, slot, unit_index, 'unit')}"
                )
                self._remember_unique_qr_value(
                    generated_qr_values,
                    qr_value,
                    f"{site_key} {slot} unit",
                )
                work_unit = self._upsert_work_unit(
                    site=sites[site_key],
                    team=teams[team_key],
                    unit_code=unit_code,
                    qr_value=qr_value,
                    title=title,
                    sector=sector_map[site_key],
                    trench=slot,
                    layer=f"L{(unit_index % 4) + 1}",
                    context_code=f"CTX-{100 + unit_index}",
                    description=f"{title} within {sites[site_key].name}.",
                    status=status_value,
                )
                units[(site_key, slot)] = work_unit
                unit_index += 1
        return units

    def _remember_unique_qr_value(self, seen_values, qr_value, source):
        if qr_value in seen_values:
            raise CommandError(f"Duplicate QR value generated for {source}: {qr_value}")
        seen_values.add(qr_value)

    def _randomish_qr_suffix(self, *parts, length=12):
        seed = ":".join(str(part).lower() for part in parts)
        digest = hashlib.sha256(seed.encode("utf-8")).digest()
        return "".join(
            self.QR_SUFFIX_ALPHABET[byte % len(self.QR_SUFFIX_ALPHABET)]
            for byte in digest[:length]
        )

    def _qr_slot_slug(self, value):
        slug = "".join(character.lower() for character in value if character.isalnum())
        return slug or "unit"

    def _archive_unseeded_demo_units(self, sites, units):
        current_unit_ids = {unit.id for unit in units.values()}
        for site_key, site in sites.items():
            legacy_units = WorkUnit.objects.filter(
                site=site,
                qr_value__startswith=f"qr:{site_key}:",
            ).exclude(pk__in=current_unit_ids).order_by("unit_code", "id")
            for legacy_index, unit in enumerate(legacy_units, start=1):
                slot = self._qr_slot_slug(
                    unit.trench or unit.unit_code or f"legacy{legacy_index}"
                )
                suffix = self._randomish_qr_suffix(
                    site_key,
                    slot,
                    unit.unit_code,
                    unit.pk,
                    "archived-unit",
                )
                unit.qr_value = (
                    f"qr:{site_key}:{slot}:"
                    f"{suffix}"
                )
                unit.status = WorkUnit.Status.ARCHIVED
                unit.is_active = False
                unit.updated_at = timezone.now()
                unit.full_clean()
                unit.save(update_fields=("qr_value", "status", "is_active", "updated_at"))

    def _upsert_work_unit(self, **defaults):
        unit_code = defaults["unit_code"]
        qr_value = defaults["qr_value"]
        unit_by_code = WorkUnit.objects.filter(unit_code=unit_code).first()
        unit_by_qr = WorkUnit.objects.filter(qr_value=qr_value).first()

        with transaction.atomic():
            canonical = unit_by_code or unit_by_qr
            legacy = None
            if (
                unit_by_code is not None
                and unit_by_qr is not None
                and unit_by_code.pk != unit_by_qr.pk
            ):
                canonical = unit_by_code
                legacy = unit_by_qr

            if canonical is None:
                canonical = WorkUnit()

            if legacy is not None:
                self._merge_work_units(canonical, legacy)

            for field, value in defaults.items():
                setattr(canonical, field, value)
            canonical.full_clean()
            canonical.save()

        return canonical

    def _merge_work_units(self, canonical, legacy):
        if canonical.pk == legacy.pk:
            return canonical

        for assignment in legacy.assignments.select_related("user"):
            duplicate_assignment = WorkUnitAssignment.objects.filter(
                work_unit=canonical,
                user=assignment.user,
                assignment_role=assignment.assignment_role,
            ).exclude(pk=assignment.pk).first()
            if duplicate_assignment is not None:
                assignment.delete()
                continue

            assignment.work_unit = canonical
            assignment.save(update_fields=("work_unit", "updated_at"))

        for context in legacy.context_loci.all():
            duplicate_context = ContextLocus.objects.filter(
                site=context.site,
                work_unit=canonical,
                code=context.code,
            ).exclude(pk=context.pk).first()
            if duplicate_context is not None:
                self._merge_context_loci(duplicate_context, context, canonical)
                continue

            context.work_unit = canonical
            context.save(update_fields=("work_unit", "updated_at"))

        FindSpot.objects.filter(work_unit=legacy).update(work_unit=canonical)
        QrTag.objects.filter(work_unit=legacy).update(work_unit=canonical)
        CeramicFragment.objects.filter(work_unit=legacy).update(work_unit=canonical)
        legacy.delete()
        return canonical

    def _merge_context_loci(self, canonical, legacy, canonical_unit):
        FindSpot.objects.filter(context_locus=legacy).update(
            context_locus=canonical,
            work_unit=canonical_unit,
        )
        QrTag.objects.filter(context_locus=legacy).update(
            context_locus=canonical,
            work_unit=canonical_unit,
        )
        legacy.delete()
        return canonical

    def _seed_context_loci(self, sites, units):
        contexts = {}
        for (site_key, slot), unit in units.items():
            for index in range(2):
                context_code = f"{unit.context_code}-L{index + 1}"
                context, _ = ContextLocus.objects.update_or_create(
                    site=sites[site_key],
                    work_unit=unit,
                    code=context_code,
                    defaults={
                        "title": f"{unit.title} Locus {index + 1}",
                        "description": (
                            f"Operational context {index + 1} for {unit.title} at "
                            f"{sites[site_key].name}."
                        ),
                    },
                )
                contexts[(site_key, slot, index + 1)] = context
        return contexts

    def _seed_find_spots(self, sites, units, contexts):
        find_spots = {}
        for (site_key, slot, context_index), context in contexts.items():
            unit = units[(site_key, slot)]
            input_method = (
                FindSpot.InputMethod.QR
                if context_index == 1
                else FindSpot.InputMethod.MANUAL
            )
            spot_code = f"{slot}-FS{context_index}"
            find_spot, _ = FindSpot.objects.update_or_create(
                site=sites[site_key],
                work_unit=unit,
                context_locus=context,
                spot_code=spot_code,
                defaults={
                    "title": f"{unit.title} Spot {context_index}",
                    "operational_note": (
                        f"Use {spot_code} for day-level fragment recording in "
                        f"{context.code}."
                    ),
                    "input_method": input_method,
                    "qr_value": (
                        f"findspot:{site_key}:{slot.lower()}:"
                        f"{self._randomish_qr_suffix(site_key, slot, context_index, 'findspot')}"
                        if input_method == FindSpot.InputMethod.QR
                        else ""
                    ),
                    "sector": unit.sector,
                    "trench": unit.trench,
                    "layer": unit.layer,
                    "manual_description": (
                        ""
                        if input_method == FindSpot.InputMethod.QR
                        else f"Manual find spot {spot_code} for {context.code}"
                    ),
                },
            )
            find_spots[(site_key, slot, context_index)] = find_spot
        return find_spots

    def _seed_qr_tags(self, sites, units, contexts, find_spots):
        seeded_values = set()
        for (site_key, slot), unit in units.items():
            qr_tag = (
                QrTag.objects.filter(
                    site=sites[site_key],
                    target_type=QrTag.TargetType.UNIT,
                    work_unit=unit,
                )
                .order_by("id")
                .first()
            )
            if qr_tag is None:
                qr_tag = QrTag(
                    site=sites[site_key],
                    work_unit=unit,
                    target_type=QrTag.TargetType.UNIT,
                )
            qr_tag.context_locus = None
            qr_tag.find_spot = None
            qr_tag.qr_value = unit.qr_value
            qr_tag.label = f"{unit.unit_code} Unit Tag"
            qr_tag.description = f"Operational QR for {unit.title}."
            qr_tag.is_active = True
            qr_tag.full_clean()
            qr_tag.save()
            self._remember_unique_qr_value(
                seeded_values,
                unit.qr_value,
                f"{unit.unit_code} unit tag",
            )

        for key, context in contexts.items():
            site_key, slot, context_index = key
            qr_value = (
                f"qr:{site_key}:{slot.lower()}:context:"
                f"{self._randomish_qr_suffix(site_key, slot, context_index, 'context')}"
            )
            self._remember_unique_qr_value(
                seeded_values,
                qr_value,
                f"{context.code} context tag",
            )
            QrTag.objects.update_or_create(
                qr_value=qr_value,
                defaults={
                    "site": sites[site_key],
                    "work_unit": units[(site_key, slot)],
                    "context_locus": context,
                    "find_spot": None,
                    "target_type": QrTag.TargetType.CONTEXT_LOCUS,
                    "label": f"{context.code} Context Tag",
                    "description": f"Context QR for {context.title}.",
                    "is_active": True,
                },
            )

            find_spot = find_spots[key]
            qr_value = (
                f"qr:{site_key}:{slot.lower()}:spot:"
                f"{self._randomish_qr_suffix(site_key, slot, context_index, 'spot')}"
            )
            self._remember_unique_qr_value(
                seeded_values,
                qr_value,
                f"{find_spot.spot_code} find spot tag",
            )
            QrTag.objects.update_or_create(
                qr_value=qr_value,
                defaults={
                    "site": sites[site_key],
                    "work_unit": units[(site_key, slot)],
                    "context_locus": context,
                    "find_spot": find_spot,
                    "target_type": QrTag.TargetType.FIND_SPOT,
                    "label": f"{find_spot.spot_code} Spot Tag",
                    "description": f"Find spot QR for {find_spot.title}.",
                    "is_active": True,
                },
            )

        QrTag.objects.exclude(qr_value__in=seeded_values).delete()

    def _seed_assignments(self, units, memberships):
        WorkUnitAssignment.objects.update(is_active=False)
        base_time = demo_dt(2026, 3, 3, 8, 30)
        role_map = {
            "supervisors": WorkUnitAssignment.AssignmentRole.SUPERVISOR,
            "field": WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            "experts": WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
        }

        for index, ((site_key, slot), assignment_groups) in enumerate(
            self.ASSIGNMENT_BLUEPRINTS.items()
        ):
            unit = units[(site_key, slot)]
            for group_index, (group_name, user_keys) in enumerate(assignment_groups.items()):
                for member_index, user_key in enumerate(user_keys):
                    self._upsert_assignment(
                        unit=unit,
                        user=memberships[(user_key, site_key)].user,
                        assignment_role=role_map[group_name],
                        assigned_at=base_time
                        + timedelta(hours=index * 2, minutes=(group_index * 20) + (member_index * 7)),
                    )

    def _upsert_assignment(self, unit, user, assignment_role, assigned_at):
        WorkUnitAssignment.objects.update_or_create(
            work_unit=unit,
            user=user,
            assignment_role=assignment_role,
            defaults={"is_active": True, "assigned_at": assigned_at},
        )

    def _seed_fragments(self, users, sites, units, contexts, find_spots):
        fragment_counter = 1
        for unit_index, ((site_key, slot), unit) in enumerate(units.items()):
            fragment_total = 4
            for offset in range(fragment_total):
                created_by_key = self._fragment_creator_for_site(site_key, unit_index + offset)
                reviewer_key = self._fragment_reviewer_for_site(site_key)
                context_index = (offset % 2) + 1
                context = contexts[(site_key, slot, context_index)]
                find_spot = find_spots[(site_key, slot, context_index)]
                status_value, submitted_for_review_at, finalized_at = self._fragment_status_for_offset(
                    unit.status,
                    offset,
                )
                created_at = demo_dt(2026, 3, 6, 8, 0) + timedelta(hours=(fragment_counter - 1) * 4)
                capture_source = (
                    CeramicFragment.CaptureSource.QR
                    if (fragment_counter + offset) % 2 == 0
                    else CeramicFragment.CaptureSource.MANUAL
                )
                fragment_code = f"{sites[site_key].site_code.split('-', 1)[0]}-FR-{fragment_counter:03d}"
                fragment, _ = CeramicFragment.objects.update_or_create(
                    fragment_code=fragment_code,
                    defaults={
                        "title": f"{unit.title} Fragment {offset + 1}",
                        "description": f"Recorded from {context.code} in {sites[site_key].name}.",
                        "material": "Ceramic",
                        "color": ("Red Slip" if offset % 2 == 0 else "Buff Ware"),
                        "condition_note": "Surface wear and field handling noted during recording.",
                        "fragment_part": self._fragment_part_for_offset(offset),
                        "field_note": (
                            f"Visible inclusions and soil context logged in {context.code}; "
                            f"spot {find_spot.spot_code} checked by {users[created_by_key].full_name}."
                        ),
                        "capture_source": capture_source,
                        "status": status_value,
                        "site": sites[site_key],
                        "work_unit": unit,
                        "find_spot": find_spot,
                        "created_by": users[created_by_key],
                        "current_reviewer": (
                            users[reviewer_key]
                            if status_value
                            in (
                                CeramicFragment.Status.PENDING_REVIEW,
                                CeramicFragment.Status.UNDER_REVIEW,
                                CeramicFragment.Status.FINALIZED,
                            )
                            else None
                        ),
                        "submitted_for_review_at": submitted_for_review_at,
                        "finalized_at": finalized_at,
                    },
                )
                CeramicFragment.objects.filter(pk=fragment.pk).update(
                    created_at=created_at,
                    updated_at=finalized_at or submitted_for_review_at or created_at + timedelta(hours=2),
                )
                fragment.refresh_from_db()
                fragment.images.all().delete()
                fragment.activities.all().delete()
                self._seed_fragment_images(fragment, offset)
                self._seed_fragment_activity(fragment, users[created_by_key], created_at)
                fragment_counter += 1

    def _seed_renewal_requests(self, users, sites):
        PermitRenewalRequest.objects.update_or_create(
            site=sites["gordion"],
            requested_by=users["selin"],
            note="Season extension requested to continue ceramic recording through late October.",
            defaults={"status": PermitRenewalRequest.Status.REVIEWED},
        )
        PermitRenewalRequest.objects.update_or_create(
            site=sites["hattusa"],
            requested_by=users["zeynep"],
            note="Permit renewal requested to extend Upper City survey recording after the AI review pass.",
            defaults={"status": PermitRenewalRequest.Status.PENDING},
        )

    def _retire_removed_demo_sites(self, sites, find_spots):
        find_spots_by_site = {}
        for (site_key, _slot, _context_index), find_spot in find_spots.items():
            find_spots_by_site.setdefault(site_key, []).append(find_spot)

        for legacy_site_code, target_site_key in self.LEGACY_SITE_RETIREMENTS.items():
            target_site = sites[target_site_key]
            if target_site.site_code == legacy_site_code:
                continue

            legacy_site = ExcavationSite.objects.filter(
                site_code=legacy_site_code
            ).first()
            if legacy_site is None:
                continue

            target_spots = find_spots_by_site.get(target_site_key) or list(
                target_site.find_spots.select_related("work_unit").order_by("id")
            )
            if not target_spots:
                continue

            for index, fragment in enumerate(
                CeramicFragment.objects.filter(site=legacy_site).order_by("id")
            ):
                target_spot = target_spots[index % len(target_spots)]
                fragment.site = target_site
                fragment.work_unit = target_spot.work_unit
                fragment.find_spot = target_spot
                fragment.save(
                    update_fields=("site", "work_unit", "find_spot", "updated_at")
                )
                FragmentActivity.objects.filter(fragment=fragment).update(
                    site=target_site
                )

            legacy_memberships = SiteMembership.objects.filter(site=legacy_site)
            for membership in legacy_memberships.select_related("user"):
                if membership.user.active_membership_id != membership.id:
                    continue
                replacement = SiteMembership.objects.filter(
                    user=membership.user,
                    site=target_site,
                    is_active=True,
                ).first()
                if replacement is not None:
                    membership.user.active_membership = replacement
                    membership.user.save(
                        update_fields=("active_membership", "updated_at")
                    )

            FragmentActivity.objects.filter(site=legacy_site).update(site=target_site)
            PermitRenewalRequest.objects.filter(site=legacy_site).delete()
            SiteInvitation.objects.filter(site=legacy_site).delete()
            legacy_memberships.delete()
            QrTag.objects.filter(site=legacy_site).delete()
            FindSpot.objects.filter(site=legacy_site).delete()
            ContextLocus.objects.filter(site=legacy_site).delete()
            WorkUnit.objects.filter(site=legacy_site).delete()
            Team.objects.filter(site=legacy_site).delete()
            legacy_site.delete()

    def _delete_retired_demo_fragments(self):
        for prefix in self.RETIRED_FRAGMENT_CODE_PREFIXES:
            CeramicFragment.objects.filter(fragment_code__startswith=prefix).delete()

    def _fragment_creator_for_site(self, site_key, offset):
        site_creators = self.SITE_CREATOR_ROTATIONS[site_key]
        return site_creators[offset % len(site_creators)]

    def _fragment_reviewer_for_site(self, site_key):
        reviewers = {
            "gordion": "kerem",
            "catalhoyuk": "nazli",
            "hattusa": "selda",
        }
        return reviewers[site_key]

    def _fragment_status_for_offset(self, unit_status, offset):
        base_time = demo_dt(2026, 3, 8, 10, 0) + timedelta(days=offset)
        if unit_status == WorkUnit.Status.ARCHIVED:
            return (
                CeramicFragment.Status.FINALIZED,
                base_time,
                base_time + timedelta(days=1),
            )

        patterns = (
            (CeramicFragment.Status.DRAFT, None, None),
            (CeramicFragment.Status.PENDING_REVIEW, base_time, None),
            (
                CeramicFragment.Status.FINALIZED,
                base_time,
                base_time + timedelta(days=1, hours=2),
            ),
            (CeramicFragment.Status.UNDER_REVIEW, base_time + timedelta(hours=4), None),
        )
        return patterns[offset % len(patterns)]

    def _fragment_part_for_offset(self, offset):
        parts = (
            CeramicFragment.Part.RIM,
            CeramicFragment.Part.BODY,
            CeramicFragment.Part.BASE,
            CeramicFragment.Part.HANDLE,
        )
        return parts[offset % len(parts)]

    def _seed_fragment_images(self, fragment, offset):
        labels = ["Fragment", "Context"]
        image_count = 2 if offset % 3 != 0 else 1
        for image_index in range(image_count):
            image = FragmentImage.objects.create(
                fragment=fragment,
                file_path=(
                    f"demo/fragments/{fragment.fragment_code.lower()}-"
                    f"{image_index + 1}.jpg"
                ),
                is_primary=image_index == 0,
                caption=labels[image_index if image_index < len(labels) else 0],
                image_order=image_index,
                uploaded_by=fragment.created_by,
            )
            image_time = fragment.created_at + timedelta(minutes=5 + (image_index * 8))
            FragmentImage.objects.filter(pk=image.pk).update(
                created_at=image_time,
                updated_at=image_time,
            )

    def _seed_fragment_activity(self, fragment, actor, created_at):
        self._create_activity_record(
            fragment=fragment,
            actor=actor,
            action=FragmentActivity.Action.CREATED,
            description=f"{fragment.fragment_code} created.",
            timestamp=created_at,
        )
        self._create_activity_record(
            fragment=fragment,
            actor=actor,
            action=FragmentActivity.Action.PHOTO_ADDED,
            description=f"Primary photo attached to {fragment.fragment_code}.",
            timestamp=created_at + timedelta(minutes=10),
        )

        workflow_status = fragment.status
        if workflow_status == CeramicFragment.Status.DRAFT:
            self._create_activity_record(
                fragment=fragment,
                actor=actor,
                action=FragmentActivity.Action.DRAFT_SAVED,
                description=f"{fragment.fragment_code} saved as draft.",
                timestamp=created_at + timedelta(minutes=25),
            )
        else:
            self._create_activity_record(
                fragment=fragment,
                actor=actor,
                action=FragmentActivity.Action.SUBMITTED_FOR_REVIEW,
                description=f"{fragment.fragment_code} submitted for review.",
                timestamp=fragment.submitted_for_review_at or created_at + timedelta(hours=2),
            )

        if workflow_status == CeramicFragment.Status.FINALIZED:
            self._create_activity_record(
                fragment=fragment,
                actor=fragment.current_reviewer or actor,
                action=FragmentActivity.Action.FINALIZED,
                description=f"{fragment.fragment_code} finalized after review.",
                timestamp=fragment.finalized_at or created_at + timedelta(days=1),
            )

    def _create_activity_record(self, fragment, actor, action, description, timestamp):
        activity = FragmentActivity.objects.create(
            fragment=fragment,
            site=fragment.site,
            actor=actor,
            action=action,
            description=description,
            metadata={},
        )
        FragmentActivity.objects.filter(pk=activity.pk).update(
            created_at=timestamp,
            updated_at=timestamp,
        )

    def _membership_summary(self, role_name):
        return {
            Role.Name.SUPERVISOR: "Supervisor account for site coordination and approval context.",
            Role.Name.FIELD_STAFF: "Field staff membership for recording, logging, and trench support.",
            Role.Name.EXPERT_ARCHAEOLOGIST: "Expert membership for specialist ceramic review and interpretation.",
        }[role_name]

    def _membership_notes(self, role_name, site_name):
        return {
            Role.Name.SUPERVISOR: f"Oversees permits, unit planning, and team management for {site_name}.",
            Role.Name.FIELD_STAFF: f"Supports day-to-day excavation workflows, QR checks, and recording at {site_name}.",
            Role.Name.EXPERT_ARCHAEOLOGIST: f"Provides expert review, matching feedback, and diagnostics for {site_name}.",
        }[role_name]

    def _print_summary(self, sites, units, contexts, find_spots):
        role_sections = (
            (Role.Name.SUPERVISOR, "Supervisors"),
            (Role.Name.FIELD_STAFF, "Field Staff"),
            (Role.Name.EXPERT_ARCHAEOLOGIST, "Expert Archaeologists"),
        )
        self.stdout.write(self.style.SUCCESS("ArchaeoFIX rich demo data ready."))
        self.stdout.write("Seeded user totals:")
        for role_name, label in role_sections:
            count = sum(
                1
                for definition in self.USER_DEFINITIONS
                if definition["role_name"] == role_name
            )
            self.stdout.write(f"  {label}: {count}")
        self.stdout.write(f"  Total: {len(self.USER_DEFINITIONS)}")
        self.stdout.write("Site states:")
        for definition in self.SITE_DEFINITIONS:
            self.stdout.write(
                f"  {definition['site_code']} -> {definition['status']} ({definition['permit_start_date']} to {definition['permit_end_date']})"
            )
        self.stdout.write(f"Work units seeded: {len(units)}")
        self.stdout.write(f"Contexts/Loci seeded: {len(contexts)}")
        self.stdout.write(f"QR tags seeded: {QrTag.objects.count()}")
        self.stdout.write(f"Find spots seeded: {len(find_spots)}")
        self.stdout.write(
            "Fragments seeded: "
            f"{CeramicFragment.objects.count()} | Photos seeded: {FragmentImage.objects.count()} "
            f"| Activity items seeded: {FragmentActivity.objects.count()} "
            f"| Invitations seeded: {SiteInvitation.objects.count()}"
        )
        self.stdout.write("Available demo logins:")
        for role_name, label in role_sections:
            self.stdout.write(f"  {label}:")
            for definition in self.USER_DEFINITIONS:
                if definition["role_name"] != role_name:
                    continue
                self.stdout.write(
                    f"    {definition['email']} / {definition['password']}"
                )
        self.stdout.write("Role transition coverage:")
        transition_count = len(self.ROLE_TRANSITION_MEMBERSHIP_DEFINITIONS)
        self.stdout.write(
            f"  {transition_count} extra cross-site memberships; every demo login has at least two roles."
        )
