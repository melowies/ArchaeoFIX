import uuid
from datetime import date, datetime

from django.contrib.auth.hashers import make_password
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from apps.accounts.models import Role, SiteInvitation, SiteMembership, User
from apps.ceramics.models import CeramicFragment, FragmentImage
from apps.fieldwork.models import ExcavationSite, FindSpot, Team, WorkUnit, WorkUnitAssignment
from apps.matching.models import AIMatchCandidate, ExpertReview, FragmentEmbedding, ManualMatch


def demo_datetime(year, month, day, hour=9, minute=0):
    return timezone.make_aware(datetime(year, month, day, hour, minute))


class Command(BaseCommand):
    help = (
        "Seed deterministic demo data for supervisor-led onboarding, permit lifecycle, "
        "and invitation workflows. Use --reset to wipe app-domain records first."
    )

    ROLE_DEFINITIONS = (
        (
            Role.Name.FIELD_STAFF,
            "Field personnel working directly in excavation operations.",
        ),
        (
            Role.Name.EXPERT_ARCHAEOLOGIST,
            "Specialist archaeologist responsible for expert interpretation.",
        ),
        (
            Role.Name.SUPERVISOR,
            "Supervisor role with broader operational oversight.",
        ),
    )

    USER_DEFINITIONS = (
        {
            "key": "admin",
            "email": "seed.admin@example.com",
            "full_name": "Admin 1",
            "password": "ArchaeoFix-Admin1",
            "is_superuser": True,
        },
        {
            "key": "supervisor",
            "email": "seed.supervisor@example.com",
            "full_name": "Supervisor 1",
            "password": "ArchaeoFix-Supervisor1",
            "is_superuser": False,
        },
        {
            "key": "field_staff",
            "email": "seed.field.staff@example.com",
            "full_name": "Field Staff 1",
            "password": "ArchaeoFix-Field1",
            "is_superuser": False,
        },
        {
            "key": "expert_archaeologist",
            "email": "seed.expert.archaeologist@example.com",
            "full_name": "Expert 1",
            "password": "ArchaeoFix-Expert1",
            "is_superuser": False,
        },
    )

    SITE_DEFINITIONS = (
        {
            "key": "active",
            "site_code": "GORDION-ACTIVE",
            "name": "Gordion North Mound Excavation",
            "description": (
                "Supervisor-created active site used for end-to-end onboarding, "
                "membership, and trench assignment testing."
            ),
            "status": ExcavationSite.Status.ACTIVE,
            "permit_number": "PRM-FAKE-2026-GDN-001",
            "permit_file": "mock-permits/gordion-active-permit.pdf",
            "permit_start_date": date(2026, 3, 1),
            "permit_end_date": date(2026, 10, 31),
            "created_by_key": "supervisor",
            "approved_by_key": "admin",
            "approved_at": demo_datetime(2026, 3, 2, 10, 30),
            "rejection_reason": None,
        },
        {
            "key": "pending",
            "site_code": "HATTUSA-PENDING",
            "name": "Hattusa Upper City Survey",
            "description": (
                "Pending site awaiting admin review so approval-state UI and supervisor "
                "follow-up flows can be exercised."
            ),
            "status": ExcavationSite.Status.PENDING_APPROVAL,
            "permit_number": "PRM-FAKE-2026-HTT-017",
            "permit_file": "mock-permits/hattusa-pending-application.pdf",
            "permit_start_date": date(2026, 6, 1),
            "permit_end_date": date(2026, 11, 30),
            "created_by_key": "supervisor",
            "approved_by_key": None,
            "approved_at": None,
            "rejection_reason": None,
        },
        {
            "key": "expired",
            "site_code": "SAGALASSOS-EXPIRED",
            "name": "Sagalassos Terrace Sounding",
            "description": (
                "Expired site used to verify permit expiry handling and limited-access "
                "site lifecycle states."
            ),
            "status": ExcavationSite.Status.EXPIRED,
            "permit_number": "PRM-FAKE-2025-SGL-004",
            "permit_file": "mock-permits/sagalassos-expired-permit.pdf",
            "permit_start_date": date(2025, 4, 1),
            "permit_end_date": date(2025, 9, 30),
            "created_by_key": "supervisor",
            "approved_by_key": "admin",
            "approved_at": demo_datetime(2025, 3, 28, 11, 0),
            "rejection_reason": None,
        },
    )

    TEAM_DEFINITIONS = (
        {
            "key": "field_documentation",
            "site_key": "active",
            "name": "Field Documentation Team",
            "description": (
                "Team responsible for trench recording, ceramic logging, and context "
                "verification across the active permit window."
            ),
        },
    )

    WORK_UNIT_DEFINITIONS = (
        {
            "key": "a1_ctx101",
            "site_key": "active",
            "team_key": "field_documentation",
            "unit_code": "GORDION-ACTIVE-A1-L3-CTX101",
            "sector": "North Mound",
            "trench": "A1",
            "layer": "L3",
            "context_code": "CTX-101",
            "qr_value": "qr:gordion-active:a1:l3:ctx101",
            "description": "Primary excavation trench with dense ceramic concentration.",
        },
        {
            "key": "a2_ctx118",
            "site_key": "active",
            "team_key": "field_documentation",
            "unit_code": "GORDION-ACTIVE-A2-L2-CTX118",
            "sector": "North Mound",
            "trench": "A2",
            "layer": "L2",
            "context_code": "CTX-118",
            "qr_value": "qr:gordion-active:a2:l2:ctx118",
            "description": "Adjacent trench used for cross-context comparison during survey.",
        },
        {
            "key": "b4_ctx205",
            "site_key": "active",
            "team_key": "field_documentation",
            "unit_code": "GORDION-ACTIVE-B4-L1-CTX205",
            "sector": "West Extension",
            "trench": "B4",
            "layer": "L1",
            "context_code": "CTX-205",
            "qr_value": "qr:gordion-active:b4:l1:ctx205",
            "description": "Surface-adjacent extension unit reserved for expert review.",
        },
    )

    FIND_SPOT_DEFINITIONS = (
        {
            "site_key": "active",
            "work_unit_key": "a1_ctx101",
            "input_method": FindSpot.InputMethod.QR,
            "qr_value": "findspot:gordion-active:a1:ctx101",
            "sector": "North Mound",
            "trench": "A1",
            "layer": "L3",
            "manual_description": "",
        },
        {
            "site_key": "active",
            "work_unit_key": "a2_ctx118",
            "input_method": FindSpot.InputMethod.QR,
            "qr_value": "findspot:gordion-active:a2:ctx118",
            "sector": "North Mound",
            "trench": "A2",
            "layer": "L2",
            "manual_description": "",
        },
        {
            "site_key": "active",
            "work_unit_key": "b4_ctx205",
            "input_method": FindSpot.InputMethod.MANUAL,
            "qr_value": "",
            "sector": "West Extension",
            "trench": "B4",
            "layer": "L1",
            "manual_description": (
                "Spoil heap beside the west extension stone alignment used for manual "
                "location entry testing."
            ),
        },
    )

    SITE_MEMBERSHIP_DEFINITIONS = (
        {
            "user_key": "supervisor",
            "site_key": "active",
            "role_name": Role.Name.SUPERVISOR,
            "invited_by_key": None,
            "assigned_at": demo_datetime(2026, 3, 1, 9, 0),
            "activated_at": demo_datetime(2026, 3, 1, 9, 0),
        },
        {
            "user_key": "supervisor",
            "site_key": "pending",
            "role_name": Role.Name.SUPERVISOR,
            "invited_by_key": None,
            "assigned_at": demo_datetime(2026, 3, 6, 10, 15),
            "activated_at": demo_datetime(2026, 3, 6, 10, 15),
        },
        {
            "user_key": "supervisor",
            "site_key": "expired",
            "role_name": Role.Name.SUPERVISOR,
            "invited_by_key": None,
            "assigned_at": demo_datetime(2025, 3, 28, 12, 0),
            "activated_at": demo_datetime(2025, 3, 28, 12, 0),
        },
        {
            "user_key": "field_staff",
            "site_key": "active",
            "role_name": Role.Name.FIELD_STAFF,
            "invited_by_key": "supervisor",
            "assigned_at": demo_datetime(2026, 3, 4, 9, 30),
            "activated_at": demo_datetime(2026, 3, 4, 11, 0),
        },
        {
            "user_key": "expert_archaeologist",
            "site_key": "active",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "invited_by_key": "supervisor",
            "assigned_at": demo_datetime(2026, 3, 5, 10, 0),
            "activated_at": demo_datetime(2026, 3, 5, 14, 0),
        },
    )

    SITE_INVITATION_DEFINITIONS = (
        {
            "token": uuid.UUID("11111111-1111-1111-1111-111111111111"),
            "site_key": "active",
            "email": "seed.expert.archaeologist@example.com",
            "role_name": Role.Name.EXPERT_ARCHAEOLOGIST,
            "invited_by_key": "supervisor",
            "status": SiteInvitation.Status.ACCEPTED,
            "expires_at": demo_datetime(2026, 3, 20, 17, 0),
            "accepted_at": demo_datetime(2026, 3, 5, 14, 0),
            "accepted_by_key": "expert_archaeologist",
            "team_key": "field_documentation",
            "message": "Please join the active site as the responsible expert archaeologist.",
        },
        {
            "token": uuid.UUID("22222222-2222-2222-2222-222222222222"),
            "site_key": "active",
            "email": "incoming.field.staff@example.com",
            "role_name": Role.Name.FIELD_STAFF,
            "invited_by_key": "supervisor",
            "status": SiteInvitation.Status.PENDING,
            "expires_at": demo_datetime(2026, 4, 5, 17, 0),
            "accepted_at": None,
            "accepted_by_key": None,
            "team_key": "field_documentation",
            "message": "Pending field staff invitation kept for onboarding flow testing.",
        },
    )

    WORK_UNIT_ASSIGNMENT_DEFINITIONS = (
        {
            "work_unit_key": "a1_ctx101",
            "user_key": "supervisor",
            "assignment_role": WorkUnitAssignment.AssignmentRole.SUPERVISOR,
            "assigned_at": demo_datetime(2026, 3, 2, 11, 0),
        },
        {
            "work_unit_key": "a2_ctx118",
            "user_key": "supervisor",
            "assignment_role": WorkUnitAssignment.AssignmentRole.SUPERVISOR,
            "assigned_at": demo_datetime(2026, 3, 2, 11, 15),
        },
        {
            "work_unit_key": "b4_ctx205",
            "user_key": "supervisor",
            "assignment_role": WorkUnitAssignment.AssignmentRole.SUPERVISOR,
            "assigned_at": demo_datetime(2026, 3, 2, 11, 30),
        },
        {
            "work_unit_key": "a1_ctx101",
            "user_key": "expert_archaeologist",
            "assignment_role": WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
            "assigned_at": demo_datetime(2026, 3, 5, 14, 15),
        },
        {
            "work_unit_key": "a2_ctx118",
            "user_key": "expert_archaeologist",
            "assignment_role": WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
            "assigned_at": demo_datetime(2026, 3, 5, 14, 20),
        },
        {
            "work_unit_key": "b4_ctx205",
            "user_key": "expert_archaeologist",
            "assignment_role": WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
            "assigned_at": demo_datetime(2026, 3, 5, 14, 25),
        },
        {
            "work_unit_key": "a1_ctx101",
            "user_key": "field_staff",
            "assignment_role": WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            "assigned_at": demo_datetime(2026, 3, 4, 11, 15),
        },
        {
            "work_unit_key": "a2_ctx118",
            "user_key": "field_staff",
            "assignment_role": WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            "assigned_at": demo_datetime(2026, 3, 4, 11, 20),
        },
    )

    def add_arguments(self, parser):
        parser.add_argument(
            "--reset",
            action="store_true",
            help="Delete existing app-domain data before reseeding.",
        )
        parser.add_argument(
            "--confirm-destructive-reset",
            action="store_true",
            help="Required with --reset because it deletes fragments, photos, reviews, sites, and users.",
        )

    def handle(self, *args, **options):
        summary = self._build_summary()
        reset_requested = options["reset"]
        if reset_requested and not options["confirm_destructive_reset"]:
            raise CommandError(
                "--reset deletes fragments, photo files, review decisions, "
                "site data, memberships, and non-superuser demo accounts. "
                "Rerun with --confirm-destructive-reset only if you have a backup "
                "or intentionally want to wipe these records."
            )

        with transaction.atomic():
            if reset_requested:
                self._reset_domain_data(summary)

            roles = self._seed_roles(summary)
            users = self._seed_users(summary)
            sites = self._seed_sites(users, summary)
            teams = self._seed_teams(sites, summary)
            work_units = self._seed_work_units(sites, teams, summary)
            find_spots = self._seed_find_spots(sites, work_units, summary)
            self._seed_site_memberships(sites, users, roles, summary)
            self._seed_site_invitations(sites, teams, users, roles, summary)
            self._seed_work_unit_assignments(work_units, users, summary)

        self._print_summary(
            summary=summary,
            sites=sites,
            teams=teams,
            work_units=work_units,
            find_spots=find_spots,
            reset_requested=reset_requested,
        )

    def _reset_domain_data(self, summary):
        self._delete_queryset(summary, "expert_reviews", ExpertReview.objects.all())
        self._delete_queryset(summary, "ai_match_candidates", AIMatchCandidate.objects.all())
        self._delete_queryset(summary, "manual_matches", ManualMatch.objects.all())
        self._delete_queryset(summary, "fragment_embeddings", FragmentEmbedding.objects.all())

        fragment_images = FragmentImage.objects.all()
        deleted_images = fragment_images.count()
        for fragment_image in fragment_images.iterator():
            if fragment_image.file_path:
                fragment_image.file_path.delete(save=False)
        fragment_images.delete()
        summary["deleted"]["fragment_images"] = deleted_images

        self._delete_queryset(summary, "ceramic_fragments", CeramicFragment.objects.all())
        self._delete_queryset(summary, "work_unit_assignments", WorkUnitAssignment.objects.all())
        self._delete_queryset(summary, "site_invitations", SiteInvitation.objects.all())
        self._delete_queryset(summary, "site_memberships", SiteMembership.objects.all())
        self._delete_queryset(summary, "find_spots", FindSpot.objects.all())
        self._delete_queryset(summary, "work_units", WorkUnit.objects.all())
        self._delete_queryset(summary, "teams", Team.objects.all())
        self._delete_queryset(summary, "sites", ExcavationSite.objects.all())
        self._delete_queryset(summary, "roles", Role.objects.all())
        self._delete_queryset(summary, "users", User.objects.filter(is_superuser=False))

    def _seed_roles(self, summary):
        roles = {}
        for name, description in self.ROLE_DEFINITIONS:
            role, created = Role.objects.update_or_create(
                name=name,
                defaults={"description": description},
            )
            roles[name] = role
            self._record_seed(summary, "roles", created)
        return roles

    def _seed_users(self, summary):
        users = {}
        for user_data in self.USER_DEFINITIONS:
            user, created = User.objects.get_or_create(
                email=user_data["email"],
                defaults={
                    "full_name": user_data["full_name"],
                    "is_active": True,
                    "is_superuser": user_data["is_superuser"],
                    "password": make_password(user_data["password"]),
                },
            )

            update_fields = []
            if user.full_name != user_data["full_name"]:
                user.full_name = user_data["full_name"]
                update_fields.append("full_name")
            if not user.is_active:
                user.is_active = True
                update_fields.append("is_active")
            if user.is_superuser != user_data["is_superuser"]:
                user.is_superuser = user_data["is_superuser"]
                update_fields.append("is_superuser")
            if not user.check_password(user_data["password"]):
                user.set_password(user_data["password"])
                update_fields.append("password")

            if update_fields:
                user.save(update_fields=update_fields + ["updated_at"])

            users[user_data["key"]] = user
            self._record_seed(summary, "users", created)
        return users

    def _seed_sites(self, users, summary):
        sites = {}
        for site_data in self.SITE_DEFINITIONS:
            approved_by = None
            if site_data["approved_by_key"]:
                approved_by = users[site_data["approved_by_key"]]

            site, created = ExcavationSite.objects.update_or_create(
                site_code=site_data["site_code"],
                defaults={
                    "name": site_data["name"],
                    "description": site_data["description"],
                    "status": site_data["status"],
                    "permit_number": site_data["permit_number"],
                    "permit_file": site_data["permit_file"],
                    "permit_start_date": site_data["permit_start_date"],
                    "permit_end_date": site_data["permit_end_date"],
                    "created_by": users[site_data["created_by_key"]],
                    "approved_by": approved_by,
                    "approved_at": site_data["approved_at"],
                    "rejection_reason": site_data["rejection_reason"],
                },
            )
            sites[site_data["key"]] = site
            self._record_seed(summary, "sites", created)
        return sites

    def _seed_teams(self, sites, summary):
        teams = {}
        for team_data in self.TEAM_DEFINITIONS:
            team, created = Team.objects.update_or_create(
                site=sites[team_data["site_key"]],
                name=team_data["name"],
                defaults={
                    "description": team_data["description"],
                    "is_active": True,
                },
            )
            teams[team_data["key"]] = team
            self._record_seed(summary, "teams", created)
        return teams

    def _seed_work_units(self, sites, teams, summary):
        work_units = {}
        for work_unit_data in self.WORK_UNIT_DEFINITIONS:
            work_unit, created = WorkUnit.objects.update_or_create(
                unit_code=work_unit_data["unit_code"],
                defaults={
                    "site": sites[work_unit_data["site_key"]],
                    "team": teams[work_unit_data["team_key"]],
                    "sector": work_unit_data["sector"],
                    "trench": work_unit_data["trench"],
                    "layer": work_unit_data["layer"],
                    "context_code": work_unit_data["context_code"],
                    "qr_value": work_unit_data["qr_value"],
                    "description": work_unit_data["description"],
                    "is_active": True,
                },
            )
            work_units[work_unit_data["key"]] = work_unit
            self._record_seed(summary, "work_units", created)
        return work_units

    def _seed_find_spots(self, sites, work_units, summary):
        find_spots = {}
        for index, find_spot_data in enumerate(self.FIND_SPOT_DEFINITIONS, start=1):
            lookup = {
                "site": sites[find_spot_data["site_key"]],
                "work_unit": work_units[find_spot_data["work_unit_key"]],
                "input_method": find_spot_data["input_method"],
            }
            if find_spot_data["input_method"] == FindSpot.InputMethod.QR:
                lookup["qr_value"] = find_spot_data["qr_value"]
            else:
                lookup["manual_description"] = find_spot_data["manual_description"]

            find_spot, created = FindSpot.objects.update_or_create(
                **lookup,
                defaults={
                    "qr_value": find_spot_data["qr_value"],
                    "sector": find_spot_data["sector"],
                    "trench": find_spot_data["trench"],
                    "layer": find_spot_data["layer"],
                    "manual_description": find_spot_data["manual_description"],
                },
            )
            find_spots[f"find_spot_{index}"] = find_spot
            self._record_seed(summary, "find_spots", created)
        return find_spots

    def _seed_site_memberships(self, sites, users, roles, summary):
        for membership_data in self.SITE_MEMBERSHIP_DEFINITIONS:
            invited_by = None
            if membership_data["invited_by_key"]:
                invited_by = users[membership_data["invited_by_key"]]

            _, created = SiteMembership.objects.update_or_create(
                user=users[membership_data["user_key"]],
                site=sites[membership_data["site_key"]],
                defaults={
                    "role": roles[membership_data["role_name"]],
                    "invited_by": invited_by,
                    "is_active": True,
                    "assigned_at": membership_data["assigned_at"],
                    "activated_at": membership_data["activated_at"],
                    "deactivated_at": None,
                },
            )
            self._record_seed(summary, "site_memberships", created)

    def _seed_site_invitations(self, sites, teams, users, roles, summary):
        for invitation_data in self.SITE_INVITATION_DEFINITIONS:
            accepted_by = None
            if invitation_data["accepted_by_key"]:
                accepted_by = users[invitation_data["accepted_by_key"]]

            _, created = SiteInvitation.objects.update_or_create(
                token=invitation_data["token"],
                defaults={
                    "site": sites[invitation_data["site_key"]],
                    "email": invitation_data["email"],
                    "role": roles[invitation_data["role_name"]],
                    "invited_by": users[invitation_data["invited_by_key"]],
                    "status": invitation_data["status"],
                    "expires_at": invitation_data["expires_at"],
                    "accepted_at": invitation_data["accepted_at"],
                    "accepted_by": accepted_by,
                    "team": teams[invitation_data["team_key"]],
                    "message": invitation_data["message"],
                },
            )
            self._record_seed(summary, "site_invitations", created)

    def _seed_work_unit_assignments(self, work_units, users, summary):
        for assignment_data in self.WORK_UNIT_ASSIGNMENT_DEFINITIONS:
            _, created = WorkUnitAssignment.objects.update_or_create(
                work_unit=work_units[assignment_data["work_unit_key"]],
                user=users[assignment_data["user_key"]],
                assignment_role=assignment_data["assignment_role"],
                defaults={
                    "is_active": True,
                    "assigned_at": assignment_data["assigned_at"],
                },
            )
            self._record_seed(summary, "work_unit_assignments", created)

    def _build_summary(self):
        return {
            "deleted": {},
            "created": {},
            "reused": {},
        }

    def _delete_queryset(self, summary, key, queryset):
        deleted_count = queryset.count()
        queryset.delete()
        summary["deleted"][key] = deleted_count

    def _record_seed(self, summary, key, created):
        bucket = "created" if created else "reused"
        summary[bucket][key] = summary[bucket].get(key, 0) + 1

    def _print_summary(self, summary, sites, teams, work_units, find_spots, reset_requested):
        self.stdout.write(self.style.SUCCESS("ArchaeoFIX seed data ready."))

        if reset_requested:
            self.stdout.write("Deleted domain records:")
            for key in (
                "expert_reviews",
                "ai_match_candidates",
                "manual_matches",
                "fragment_embeddings",
                "fragment_images",
                "ceramic_fragments",
                "work_unit_assignments",
                "site_invitations",
                "site_memberships",
                "find_spots",
                "work_units",
                "teams",
                "sites",
                "roles",
                "users",
            ):
                self.stdout.write(f"  {key}: {summary['deleted'].get(key, 0)}")

        self.stdout.write("Created records:")
        for key in (
            "roles",
            "users",
            "sites",
            "teams",
            "work_units",
            "find_spots",
            "site_memberships",
            "site_invitations",
            "work_unit_assignments",
        ):
            self.stdout.write(f"  {key}: {summary['created'].get(key, 0)}")

        self.stdout.write("Reused records:")
        for key in (
            "roles",
            "users",
            "sites",
            "teams",
            "work_units",
            "find_spots",
            "site_memberships",
            "site_invitations",
            "work_unit_assignments",
        ):
            self.stdout.write(f"  {key}: {summary['reused'].get(key, 0)}")

        self.stdout.write("Site lifecycle states:")
        for site_data in self.SITE_DEFINITIONS:
            self.stdout.write(
                "  "
                f"{site_data['status']}: {site_data['site_code']} / "
                f"{site_data['permit_number']} / "
                f"{site_data['permit_start_date'].isoformat()} to "
                f"{site_data['permit_end_date'].isoformat()}"
            )

        self.stdout.write("Invitation scenarios:")
        for invitation_data in self.SITE_INVITATION_DEFINITIONS:
            self.stdout.write(
                "  "
                f"{invitation_data['status']}: {invitation_data['email']} -> "
                f"{sites[invitation_data['site_key']].site_code}"
            )

        active_site = sites["active"]
        self.stdout.write(f"Active site: {active_site.site_code} - {active_site.name}")
        self.stdout.write("Teams:")
        for team in teams.values():
            self.stdout.write(f"  {team.site.site_code}: {team.name}")
        self.stdout.write("Work units:")
        for work_unit in work_units.values():
            self.stdout.write(f"  {work_unit.unit_code} ({work_unit.qr_value})")
        self.stdout.write(f"Find spots seeded: {len(find_spots)}")

        self.stdout.write("Demo credentials:")
        for user_data in self.USER_DEFINITIONS:
            self.stdout.write(f"  {user_data['email']} / {user_data['password']}")
