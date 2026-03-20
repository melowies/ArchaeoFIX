from datetime import date, datetime, timedelta

from django.core.management.base import BaseCommand, CommandError
from django.db import connection, transaction
from django.db.migrations.recorder import MigrationRecorder
from django.utils import timezone

from apps.accounts.models import Role, SiteInvitation, SiteMembership, User
from apps.ceramics.models import CeramicFragment, FragmentImage
from apps.fieldwork.models import (
    ExcavationSite,
    FindSpot,
    PermitRenewalRequest,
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
        "Seed a rich supervisor-focused demo dataset with multi-site memberships, "
        "mixed permit states, invitations, units, assignments, and fragment activity. "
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
            "email": "selin.arman@archaeofix.org",
            "full_name": "Selin Arman",
            "password": "ArchaeoFix-Supervisor1",
            "active_site_key": "gordion",
        },
        {
            "key": "emre",
            "role_name": Role.Name.SUPERVISOR,
            "email": "emre.korkmaz@archaeofix.org",
            "full_name": "Emre Korkmaz",
            "password": "ArchaeoFix-Supervisor1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "zeynep",
            "role_name": Role.Name.SUPERVISOR,
            "email": "zeynep.sahin@archaeofix.org",
            "full_name": "Zeynep Sahin",
            "password": "ArchaeoFix-Supervisor1",
            "active_site_key": "hattusa",
        },
        {
            "key": "ayse",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "ayse.kaya@archaeofix.org",
            "full_name": "Ayse Kaya",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "gordion",
        },
        {
            "key": "mehmet",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "mehmet.demir@archaeofix.org",
            "full_name": "Mehmet Demir",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "gordion",
        },
        {
            "key": "elif",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "elif.yalcin@archaeofix.org",
            "full_name": "Elif Yalcin",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "can",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "can.ozdemir@archaeofix.org",
            "full_name": "Can Ozdemir",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "gordion",
        },
        {
            "key": "deniz",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "deniz.arslan@archaeofix.org",
            "full_name": "Deniz Arslan",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "burcu",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "burcu.aktas@archaeofix.org",
            "full_name": "Burcu Aktas",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "hattusa",
        },
        {
            "key": "onur",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "onur.celik@archaeofix.org",
            "full_name": "Onur Celik",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "sagalassos",
        },
        {
            "key": "melis",
            "role_name": Role.Name.FIELD_STAFF,
            "email": "melis.yildiz@archaeofix.org",
            "full_name": "Melis Yildiz",
            "password": "ArchaeoFix-Field1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "kerem",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "kerem.aydin@archaeofix.org",
            "full_name": "Dr. Kerem Aydin",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "gordion",
        },
        {
            "key": "nazli",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "nazli.tuncer@archaeofix.org",
            "full_name": "Dr. Nazli Tuncer",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "catalhoyuk",
        },
        {
            "key": "murat",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "murat.ergin@archaeofix.org",
            "full_name": "Dr. Murat Ergin",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "gordion",
        },
        {
            "key": "selda",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "email": "selda.karaca@archaeofix.org",
            "full_name": "Dr. Selda Karaca",
            "password": "ArchaeoFix-Expert1",
            "active_site_key": "sagalassos",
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
            "description": "Additional active survey site used for multi-site supervisor switching flows.",
            "status": ExcavationSite.Status.ACTIVE,
            "permit_number": "PRM-HTT-2026-031",
            "permit_file": "mock-permits/hattusa-2026-survey.pdf",
            "permit_start_date": date(2026, 3, 10),
            "permit_end_date": date(2026, 11, 30),
            "created_by_key": "zeynep",
            "approved_by_key": "zeynep",
            "approved_at": demo_dt(2026, 3, 12, 10, 20),
        },
        {
            "key": "sagalassos",
            "site_code": "SAGALASSOS-2025-TERRACE",
            "name": "Sagalassos Terrace Sounding",
            "description": "Expired permit site used to validate read-only and renewal-focused supervisor behavior.",
            "status": ExcavationSite.Status.EXPIRED,
            "permit_number": "PRM-SGL-2025-008",
            "permit_file": "mock-permits/sagalassos-2025-terrace.pdf",
            "permit_start_date": date(2025, 4, 1),
            "permit_end_date": date(2025, 9, 30),
            "created_by_key": "emre",
            "approved_by_key": "emre",
            "approved_at": demo_dt(2025, 3, 28, 11, 0),
        },
    )

    TEAM_DEFINITIONS = (
        {"key": "gordion_field", "site_key": "gordion", "name": "North Mound Field Documentation"},
        {"key": "gordion_review", "site_key": "gordion", "name": "Gordion Ceramic Review"},
        {"key": "catalhoyuk_field", "site_key": "catalhoyuk", "name": "East Area Recording Team"},
        {"key": "catalhoyuk_review", "site_key": "catalhoyuk", "name": "Catalhoyuk Specialist Review"},
        {"key": "hattusa_field", "site_key": "hattusa", "name": "Survey Planning Team"},
        {"key": "hattusa_review", "site_key": "hattusa", "name": "Permit Preparation Team"},
        {"key": "sagalassos_field", "site_key": "sagalassos", "name": "Terrace Documentation Team"},
        {"key": "sagalassos_review", "site_key": "sagalassos", "name": "Archive Comparison Team"},
    )

    MEMBERSHIP_DEFINITIONS = (
        ("selin", "gordion", Role.Name.SUPERVISOR, None, "North Mound Lead"),
        ("zeynep", "gordion", Role.Name.SUPERVISOR, "selin", "Deputy Operations Lead"),
        ("ayse", "gordion", Role.Name.FIELD_STAFF, "selin", "Daily trench recording"),
        ("mehmet", "gordion", Role.Name.FIELD_STAFF, "selin", "Context logging"),
        ("can", "gordion", Role.Name.FIELD_STAFF, "selin", "QR-linked field checks"),
        ("melis", "gordion", Role.Name.FIELD_STAFF, "selin", "Photo log support"),
        ("kerem", "gordion", Role.Name.EXPERT_ARCHAEOLOGIST, "selin", "Primary ceramic reviewer"),
        ("murat", "gordion", Role.Name.EXPERT_ARCHAEOLOGIST, "selin", "Comparative diagnostics"),
        ("emre", "catalhoyuk", Role.Name.SUPERVISOR, None, "East Area Lead"),
        ("ayse", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Sector E documentation"),
        ("elif", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Find registration"),
        ("deniz", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Daily context support"),
        ("melis", "catalhoyuk", Role.Name.FIELD_STAFF, "emre", "Image synchronization"),
        ("kerem", "catalhoyuk", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Specialist review"),
        ("nazli", "catalhoyuk", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Comparative study"),
        ("zeynep", "hattusa", Role.Name.SUPERVISOR, None, "Approval workflow lead"),
        ("selin", "hattusa", Role.Name.SUPERVISOR, "zeynep", "Permit follow-up"),
        ("elif", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Survey draft records"),
        ("burcu", "hattusa", Role.Name.FIELD_STAFF, "zeynep", "Planning support"),
        ("nazli", "hattusa", Role.Name.EXPERT_ARCHAEOLOGIST, "zeynep", "Survey interpretation"),
        ("emre", "sagalassos", Role.Name.SUPERVISOR, None, "Terrace closeout lead"),
        ("can", "sagalassos", Role.Name.FIELD_STAFF, "emre", "Archive verification"),
        ("onur", "sagalassos", Role.Name.FIELD_STAFF, "emre", "Historical record audit"),
        ("murat", "sagalassos", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Expired permit review"),
        ("selda", "sagalassos", Role.Name.EXPERT_ARCHAEOLOGIST, "emre", "Reference comparison"),
    )

    INVITATION_DEFINITIONS = (
        {"email": "ayse.kaya@archaeofix.org", "site_key": "gordion", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.ACCEPTED, "team_key": "gordion_field", "invited_by_key": "selin", "accepted_by_key": "ayse"},
        {"email": "kerem.aydin@archaeofix.org", "site_key": "gordion", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.ACCEPTED, "team_key": "gordion_review", "invited_by_key": "selin", "accepted_by_key": "kerem"},
        {"email": "nazli.tuncer@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.ACCEPTED, "team_key": "catalhoyuk_review", "invited_by_key": "emre", "accepted_by_key": "nazli"},
        {"email": "new.field.one@archaeofix.org", "site_key": "gordion", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.PENDING, "team_key": "gordion_field", "invited_by_key": "selin", "accepted_by_key": None},
        {"email": "new.field.two@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.PENDING, "team_key": "catalhoyuk_field", "invited_by_key": "emre", "accepted_by_key": None},
        {"email": "new.expert.one@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.PENDING, "team_key": "catalhoyuk_review", "invited_by_key": "emre", "accepted_by_key": None},
        {"email": "expired.field@archaeofix.org", "site_key": "gordion", "role": Role.Name.FIELD_STAFF, "status": SiteInvitation.Status.EXPIRED, "team_key": "gordion_field", "invited_by_key": "selin", "accepted_by_key": None},
        {"email": "expired.expert@archaeofix.org", "site_key": "catalhoyuk", "role": Role.Name.EXPERT_ARCHAEOLOGIST, "status": SiteInvitation.Status.EXPIRED, "team_key": "catalhoyuk_review", "invited_by_key": "emre", "accepted_by_key": None},
    )

    SITE_UNIT_BLUEPRINTS = {
        "gordion": [("A1", "North Mound Recording Area", WorkUnit.Status.ACTIVE, "gordion_field"), ("A2", "Stone Alignment Sweep", WorkUnit.Status.ACTIVE, "gordion_field"), ("B1", "Ceramic Concentration Review", WorkUnit.Status.IN_REVIEW, "gordion_review"), ("C1", "Archive Comparison Ledge", WorkUnit.Status.ARCHIVED, "gordion_review"), ("D2", "Western Slope Exposure", WorkUnit.Status.ACTIVE, "gordion_field")],
        "catalhoyuk": [("E1", "East Sector Surface Grid", WorkUnit.Status.ACTIVE, "catalhoyuk_field"), ("E2", "Layer III Diagnostic Bench", WorkUnit.Status.IN_REVIEW, "catalhoyuk_review"), ("F1", "House Cluster Recording", WorkUnit.Status.ACTIVE, "catalhoyuk_field"), ("G2", "Legacy Catalog Comparison", WorkUnit.Status.ARCHIVED, "catalhoyuk_review"), ("H1", "Ash Lens Review Trench", WorkUnit.Status.IN_REVIEW, "catalhoyuk_review")],
        "hattusa": [("S1", "Upper City Planning Block", WorkUnit.Status.IN_REVIEW, "hattusa_field"), ("S2", "Permit Boundary Walkover", WorkUnit.Status.ACTIVE, "hattusa_field"), ("T1", "Prior Survey Archive Set", WorkUnit.Status.ARCHIVED, "hattusa_review"), ("T2", "Wall Alignment Notes", WorkUnit.Status.ACTIVE, "hattusa_field"), ("U1", "Application Evidence Package", WorkUnit.Status.IN_REVIEW, "hattusa_review")],
        "sagalassos": [("T1", "Terrace Edge Archive Row", WorkUnit.Status.ARCHIVED, "sagalassos_review"), ("T2", "North Terrace Cleanup", WorkUnit.Status.ACTIVE, "sagalassos_field"), ("U1", "Permit Closure Review", WorkUnit.Status.IN_REVIEW, "sagalassos_review"), ("V1", "Historical Catalog Shelf", WorkUnit.Status.ARCHIVED, "sagalassos_review"), ("W1", "Terrace Reference Strip", WorkUnit.Status.ACTIVE, "sagalassos_field")],
    }

    REQUIRED_MIGRATIONS = (
        ("accounts", "0005_sitemembership_assignment_label_and_more"),
        ("fieldwork", "0003_workunit_status_workunit_title_permitrenewalrequest"),
    )

    REQUIRED_SCHEMA = {
        User._meta.db_table: {"active_membership_id"},
        SiteMembership._meta.db_table: {
            "assignment_label",
            "summary",
            "responsibilities_notes",
        },
        WorkUnit._meta.db_table: {"status", "title"},
        PermitRenewalRequest._meta.db_table: {
            "site_id",
            "requested_by_id",
            "note",
            "status",
        },
    }

    def add_arguments(self, parser):
        parser.add_argument("--reset", action="store_true", help="Delete existing domain data before seeding.")

    def handle(self, *args, **options):
        self._ensure_schema_ready()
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
            find_spots = self._seed_find_spots(sites, units)
            self._seed_assignments(units, memberships)
            self._seed_fragments(users, sites, units, find_spots)
            self._seed_renewal_requests(users, sites)
        self._print_summary(sites, units, find_spots)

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
        FragmentImage.objects.all().delete()
        CeramicFragment.objects.all().delete()
        PermitRenewalRequest.objects.all().delete()
        WorkUnitAssignment.objects.all().delete()
        SiteInvitation.objects.all().delete()
        SiteMembership.objects.all().delete()
        FindSpot.objects.all().delete()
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
            user, _ = User.objects.update_or_create(
                email=definition["email"],
                defaults={
                    "full_name": definition["full_name"],
                    "is_active": True,
                    "is_superuser": False,
                },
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
        for index, definition in enumerate(self.MEMBERSHIP_DEFINITIONS):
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
        sector_map = {"gordion": "North Mound", "catalhoyuk": "East Area", "hattusa": "Upper City", "sagalassos": "Terrace Edge"}
        unit_index = 1
        for site_key, blueprints in self.SITE_UNIT_BLUEPRINTS.items():
            for slot, title, status_value, team_key in blueprints:
                code_prefix = sites[site_key].site_code.split("-", 1)[0]
                unit_code = f"{code_prefix}-{slot}-CTX{100 + unit_index}"
                work_unit, _ = WorkUnit.objects.update_or_create(
                    unit_code=unit_code,
                    defaults={
                        "site": sites[site_key],
                        "team": teams[team_key],
                        "title": title,
                        "sector": sector_map[site_key],
                        "trench": slot,
                        "layer": f"L{(unit_index % 4) + 1}",
                        "context_code": f"CTX-{100 + unit_index}",
                        "qr_value": f"qr:{site_key}:{slot.lower()}:{unit_index}",
                        "description": f"{title} within {sites[site_key].name}.",
                        "status": status_value,
                    },
                )
                units[(site_key, slot)] = work_unit
                unit_index += 1
        return units

    def _seed_find_spots(self, sites, units):
        find_spots = {}
        for (site_key, slot), unit in units.items():
            find_spot, _ = FindSpot.objects.update_or_create(
                site=sites[site_key],
                work_unit=unit,
                input_method=FindSpot.InputMethod.QR,
                qr_value=f"findspot:{site_key}:{slot.lower()}",
                defaults={
                    "sector": unit.sector,
                    "trench": unit.trench,
                    "layer": unit.layer,
                    "manual_description": "",
                },
            )
            find_spots[(site_key, slot)] = find_spot
        return find_spots

    def _seed_assignments(self, units, memberships):
        site_pools = {
            "gordion": {"supervisors": ["selin", "zeynep"], "field": ["ayse", "mehmet", "can", "melis"], "experts": ["kerem", "murat"]},
            "catalhoyuk": {"supervisors": ["emre"], "field": ["ayse", "elif", "deniz", "melis"], "experts": ["kerem", "nazli"]},
            "hattusa": {"supervisors": ["zeynep", "selin"], "field": ["elif", "burcu"], "experts": ["nazli"]},
            "sagalassos": {"supervisors": ["emre"], "field": ["can", "onur"], "experts": ["murat", "selda"]},
        }
        base_time = demo_dt(2026, 3, 3, 8, 30)
        for index, ((site_key, _), unit) in enumerate(units.items()):
            pool = site_pools[site_key]
            if unit.status == WorkUnit.Status.ARCHIVED:
                continue

            supervisor_key = pool["supervisors"][index % len(pool["supervisors"])]
            field_key = pool["field"][index % len(pool["field"])]
            expert_key = pool["experts"][index % len(pool["experts"])]

            self._upsert_assignment(
                unit=unit,
                user=memberships[(supervisor_key, site_key)].user,
                assignment_role=WorkUnitAssignment.AssignmentRole.SUPERVISOR,
                assigned_at=base_time + timedelta(hours=index),
            )
            self._upsert_assignment(
                unit=unit,
                user=memberships[(field_key, site_key)].user,
                assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
                assigned_at=base_time + timedelta(hours=index, minutes=20),
            )
            self._upsert_assignment(
                unit=unit,
                user=memberships[(expert_key, site_key)].user,
                assignment_role=WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
                assigned_at=base_time + timedelta(hours=index, minutes=40),
            )

    def _upsert_assignment(self, unit, user, assignment_role, assigned_at):
        WorkUnitAssignment.objects.update_or_create(
            work_unit=unit,
            user=user,
            assignment_role=assignment_role,
            defaults={"is_active": True, "assigned_at": assigned_at},
        )

    def _seed_fragments(self, users, sites, units, find_spots):
        fragment_counter = 1
        for (site_key, slot), unit in units.items():
            fragment_total = 1 if unit.status == WorkUnit.Status.ARCHIVED else 2
            for offset in range(fragment_total):
                created_by_key = self._fragment_creator_for_site(site_key, offset)
                reviewer_key = self._fragment_reviewer_for_site(site_key)
                fragment_code = f"{sites[site_key].site_code.split('-', 1)[0]}-FR-{fragment_counter:03d}"
                CeramicFragment.objects.update_or_create(
                    fragment_code=fragment_code,
                    defaults={
                        "title": f"{unit.title} Fragment {offset + 1}",
                        "description": f"Recorded from {unit.title} in {sites[site_key].name}.",
                        "material": "Ceramic",
                        "color": ("Red Slip" if offset % 2 == 0 else "Buff Ware"),
                        "condition_note": "Surface wear and rim detail captured for supervisor review.",
                        "status": self._fragment_status_for_unit(unit.status, offset),
                        "site": sites[site_key],
                        "work_unit": unit,
                        "find_spot": find_spots[(site_key, slot)],
                        "created_by": users[created_by_key],
                        "current_reviewer": users[reviewer_key] if unit.status != WorkUnit.Status.ACTIVE else None,
                    },
                )
                fragment_counter += 1

    def _seed_renewal_requests(self, users, sites):
        PermitRenewalRequest.objects.update_or_create(
            site=sites["gordion"],
            requested_by=users["selin"],
            note="Season extension requested to continue ceramic recording through late October.",
            defaults={"status": PermitRenewalRequest.Status.REVIEWED},
        )
        PermitRenewalRequest.objects.update_or_create(
            site=sites["sagalassos"],
            requested_by=users["emre"],
            note="Permit renewal requested to reopen terrace comparison work after lapse.",
            defaults={"status": PermitRenewalRequest.Status.PENDING},
        )

    def _fragment_creator_for_site(self, site_key, offset):
        creators = {
            "gordion": ["ayse", "mehmet", "can", "melis"],
            "catalhoyuk": ["ayse", "elif", "deniz", "melis"],
            "hattusa": ["elif", "burcu"],
            "sagalassos": ["can", "onur"],
        }
        site_creators = creators[site_key]
        return site_creators[offset % len(site_creators)]

    def _fragment_reviewer_for_site(self, site_key):
        reviewers = {
            "gordion": "kerem",
            "catalhoyuk": "nazli",
            "hattusa": "nazli",
            "sagalassos": "murat",
        }
        return reviewers[site_key]

    def _fragment_status_for_unit(self, unit_status, offset):
        if unit_status == WorkUnit.Status.ACTIVE:
            return (
                CeramicFragment.Status.QR_LINKED
                if offset == 0
                else CeramicFragment.Status.PHOTOS_UPLOADED
            )
        if unit_status == WorkUnit.Status.IN_REVIEW:
            return (
                CeramicFragment.Status.PENDING_REVIEW
                if offset == 0
                else CeramicFragment.Status.UNDER_REVIEW
            )
        return CeramicFragment.Status.ARCHIVED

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

    def _print_summary(self, sites, units, find_spots):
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
        self.stdout.write(f"Find spots seeded: {len(find_spots)}")
        self.stdout.write(
            f"Fragments seeded: {CeramicFragment.objects.count()} | Invitations seeded: {SiteInvitation.objects.count()}"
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
