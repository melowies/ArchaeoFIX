from datetime import date, timedelta

from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import Client
from django.test import TestCase
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APIClient

from apps.accounts.models import Role, SiteMembership, User

from .models import ExcavationSite, PermitRenewalRequest, Team, WorkUnit, WorkUnitAssignment
from .services import get_effective_site_status, is_site_permit_expiring_soon


class ExcavationSiteModelTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin = User.objects.create_superuser(
            email="admin@example.com",
            password="testpass123",
            full_name="Platform Admin",
        )
        cls.supervisor = User.objects.create_user(
            email="supervisor@example.com",
            password="testpass123",
            full_name="Supervisor User",
        )

    def test_site_can_be_created_with_permit_and_lifecycle_fields(self):
        approved_at = timezone.now()
        site = ExcavationSite(
            site_code="ACTIVE-001",
            name="Active Permit Site",
            description="Main permit-backed site.",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-001",
            permit_file="mock-permits/permit-001.pdf",
            permit_start_date=date(2026, 3, 1),
            permit_end_date=date(2026, 10, 31),
            created_by=self.supervisor,
            approved_by=self.admin,
            approved_at=approved_at,
        )

        site.full_clean()
        site.save()

        stored_site = ExcavationSite.objects.get(pk=site.pk)
        self.assertEqual(stored_site.status, ExcavationSite.Status.ACTIVE)
        self.assertEqual(stored_site.permit_number, "PRM-001")
        self.assertEqual(stored_site.permit_file.name, "mock-permits/permit-001.pdf")
        self.assertEqual(stored_site.created_by, self.supervisor)
        self.assertEqual(stored_site.approved_by, self.admin)
        self.assertEqual(stored_site.approved_at, approved_at)

    def test_valid_status_scenarios_can_exist_together(self):
        ExcavationSite.objects.create(
            site_code="PENDING-001",
            name="Pending Site",
            status=ExcavationSite.Status.PENDING_APPROVAL,
        )
        ExcavationSite.objects.create(
            site_code="ACTIVE-002",
            name="Approved Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_end_date=date(2026, 9, 1),
        )
        ExcavationSite.objects.create(
            site_code="EXPIRED-001",
            name="Expired Site",
            status=ExcavationSite.Status.EXPIRED,
            permit_end_date=date(2025, 9, 1),
        )

        statuses = set(ExcavationSite.objects.values_list("status", flat=True))
        self.assertSetEqual(
            statuses,
            {
                ExcavationSite.Status.PENDING_APPROVAL,
                ExcavationSite.Status.ACTIVE,
                ExcavationSite.Status.EXPIRED,
            },
        )

    def test_legacy_compatible_active_site_allows_empty_approval_fields(self):
        site = ExcavationSite(
            site_code="LEGACY-ACTIVE",
            name="Legacy Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_end_date=date(2026, 8, 1),
        )

        site.full_clean()
        site.save()

        self.assertIsNone(site.approved_by)
        self.assertIsNone(site.approved_at)

    def test_rejected_site_can_store_rejection_reason(self):
        site = ExcavationSite(
            site_code="REJECTED-001",
            name="Rejected Site",
            status=ExcavationSite.Status.REJECTED,
            rejection_reason="Permit scan was incomplete.",
            created_by=self.supervisor,
        )

        site.full_clean()
        site.save()

        self.assertEqual(site.rejection_reason, "Permit scan was incomplete.")

    def test_invalid_permit_date_order_raises_validation_error(self):
        site = ExcavationSite(
            site_code="BAD-PERMIT",
            name="Broken Permit Site",
            permit_start_date=date(2026, 10, 31),
            permit_end_date=date(2026, 3, 1),
        )

        with self.assertRaises(ValidationError):
            site.full_clean()


class ExcavationSiteLifecycleServiceTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin = User.objects.create_superuser(
            email="lifecycle.admin@example.com",
            password="testpass123",
            full_name="Lifecycle Admin",
        )
        cls.supervisor = User.objects.create_user(
            email="lifecycle.supervisor@example.com",
            password="testpass123",
            full_name="Lifecycle Supervisor",
        )

    def test_active_site_remains_active_when_permit_end_date_is_in_future(self):
        today = timezone.localdate()
        site = ExcavationSite.objects.create(
            site_code="LIFE-ACTIVE",
            name="Lifecycle Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_start_date=today - timedelta(days=30),
            permit_end_date=today + timedelta(days=90),
            created_by=self.supervisor,
            approved_by=self.admin,
            approved_at=timezone.now(),
        )

        self.assertEqual(get_effective_site_status(site), ExcavationSite.Status.ACTIVE)
        self.assertEqual(site.effective_status, ExcavationSite.Status.ACTIVE)

    def test_site_becomes_effectively_expired_when_permit_end_date_is_in_past(self):
        today = timezone.localdate()
        site = ExcavationSite.objects.create(
            site_code="LIFE-EFFECTIVE-EXPIRED",
            name="Lifecycle Effective Expired Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_start_date=today - timedelta(days=120),
            permit_end_date=today - timedelta(days=1),
            created_by=self.supervisor,
            approved_by=self.admin,
            approved_at=timezone.now() - timedelta(days=60),
        )

        self.assertEqual(get_effective_site_status(site), ExcavationSite.Status.EXPIRED)
        self.assertEqual(site.effective_status, ExcavationSite.Status.EXPIRED)

    def test_rejected_site_behavior_is_preserved(self):
        today = timezone.localdate()
        site = ExcavationSite.objects.create(
            site_code="LIFE-REJECTED",
            name="Lifecycle Rejected Site",
            status=ExcavationSite.Status.REJECTED,
            permit_start_date=today - timedelta(days=120),
            permit_end_date=today + timedelta(days=30),
            created_by=self.supervisor,
            rejection_reason="Permit evidence did not meet the approval requirements.",
        )

        self.assertEqual(get_effective_site_status(site), ExcavationSite.Status.REJECTED)

    def test_pending_approval_site_behavior_is_preserved(self):
        today = timezone.localdate()
        site = ExcavationSite.objects.create(
            site_code="LIFE-PENDING",
            name="Lifecycle Pending Site",
            status=ExcavationSite.Status.PENDING_APPROVAL,
            permit_start_date=today - timedelta(days=60),
            permit_end_date=today - timedelta(days=1),
            created_by=self.supervisor,
        )

        self.assertEqual(
            get_effective_site_status(site),
            ExcavationSite.Status.PENDING_APPROVAL,
        )

    def test_near_expiry_helper_identifies_sites_within_threshold(self):
        today = timezone.localdate()
        expiring_site = ExcavationSite.objects.create(
            site_code="LIFE-EXPIRING",
            name="Lifecycle Expiring Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_start_date=today - timedelta(days=90),
            permit_end_date=today + timedelta(days=10),
            created_by=self.supervisor,
            approved_by=self.admin,
            approved_at=timezone.now(),
        )
        stable_site = ExcavationSite.objects.create(
            site_code="LIFE-STABLE",
            name="Lifecycle Stable Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_start_date=today - timedelta(days=90),
            permit_end_date=today + timedelta(days=60),
            created_by=self.supervisor,
            approved_by=self.admin,
            approved_at=timezone.now(),
        )

        self.assertTrue(is_site_permit_expiring_soon(expiring_site))
        self.assertTrue(expiring_site.is_permit_expiring_soon)
        self.assertFalse(is_site_permit_expiring_soon(stable_site))

    def test_renewal_update_path_can_return_site_to_active_status(self):
        today = timezone.localdate()
        site = ExcavationSite.objects.create(
            site_code="LIFE-RENEW",
            name="Lifecycle Renewal Site",
            status=ExcavationSite.Status.EXPIRED,
            permit_start_date=today - timedelta(days=180),
            permit_end_date=today - timedelta(days=7),
            created_by=self.supervisor,
            approved_by=self.admin,
            approved_at=timezone.now() - timedelta(days=120),
        )

        self.assertEqual(get_effective_site_status(site), ExcavationSite.Status.EXPIRED)

        site.permit_start_date = today
        site.permit_end_date = today + timedelta(days=180)
        site.status = ExcavationSite.Status.ACTIVE
        site.approved_by = self.admin
        site.approved_at = timezone.now()
        site.full_clean()
        site.save()

        self.assertEqual(get_effective_site_status(site), ExcavationSite.Status.ACTIVE)
        self.assertEqual(site.effective_status, ExcavationSite.Status.ACTIVE)


class ExcavationAccessRequestAPITests(TestCase):
    def setUp(self):
        self.client = APIClient()

    def test_public_access_request_creates_pending_site(self):
        response = self.client.post(
            reverse("excavation-access-request"),
            data={
                "site_code": "mobile-site-001",
                "name": "Mobile Request Site",
                "requester_email": "mobile.supervisor@example.com",
                "requester_name": "Mobile Supervisor",
                "permit_number": "MOB-PRM-001",
                "permit_start_date": "2026-05-01",
                "permit_end_date": "2026-11-01",
                "permit_file": SimpleUploadedFile(
                    "permit.pdf",
                    b"%PDF-1.4 permit scan",
                    content_type="application/pdf",
                ),
            },
            format="multipart",
        )

        self.assertEqual(response.status_code, 201)
        site = ExcavationSite.objects.get(site_code="MOBILE-SITE-001")
        self.assertEqual(site.status, ExcavationSite.Status.PENDING_APPROVAL)
        self.assertEqual(site.name, "Mobile Request Site")
        self.assertEqual(site.permit_number, "MOB-PRM-001")
        self.assertIn("mobile.supervisor@example.com", site.description)
        self.assertTrue(site.permit_file.name.startswith("permits/MOBILE-SITE-001/"))

    def test_public_access_request_rejects_duplicate_site_code(self):
        ExcavationSite.objects.create(site_code="DUP-001", name="Existing Site")

        response = self.client.post(
            reverse("excavation-access-request"),
            data={
                "site_code": "dup-001",
                "name": "Duplicate Request",
                "permit_number": "DUP-PRM-001",
                "permit_start_date": "2026-05-01",
                "permit_end_date": "2026-11-01",
                "permit_file": SimpleUploadedFile(
                    "permit.pdf",
                    b"%PDF-1.4 permit scan",
                    content_type="application/pdf",
                ),
            },
            format="multipart",
        )

        self.assertEqual(response.status_code, 400)
        self.assertEqual(
            ExcavationSite.objects.filter(site_code__iexact="DUP-001").count(),
            1,
        )

    def test_public_access_request_rejects_invalid_date_order(self):
        response = self.client.post(
            reverse("excavation-access-request"),
            data={
                "site_code": "BAD-DATES-001",
                "name": "Bad Dates Request",
                "permit_number": "BAD-PRM-001",
                "permit_start_date": "2026-11-01",
                "permit_end_date": "2026-05-01",
                "permit_file": SimpleUploadedFile(
                    "permit.pdf",
                    b"%PDF-1.4 permit scan",
                    content_type="application/pdf",
                ),
            },
            format="multipart",
        )

        self.assertEqual(response.status_code, 400)
        self.assertFalse(
            ExcavationSite.objects.filter(site_code="BAD-DATES-001").exists()
        )


class WorkUnitAssignmentModelTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.role_field_staff, _ = Role.objects.get_or_create(
            name=Role.Name.FIELD_STAFF,
            defaults={"description": "Field staff role"},
        )
        cls.role_expert, _ = Role.objects.get_or_create(
            name=Role.Name.EXPERT_ARCHAEOLOGIST,
            defaults={"description": "Expert role"},
        )
        cls.role_supervisor, _ = Role.objects.get_or_create(
            name=Role.Name.SUPERVISOR,
            defaults={"description": "Supervisor role"},
        )

        cls.field_staff_user = User.objects.create_user(
            email="field@example.com",
            password="testpass123",
            full_name="Field Staff User",
        )
        cls.expert_user = User.objects.create_user(
            email="expert@example.com",
            password="testpass123",
            full_name="Expert User",
        )
        cls.supervisor_user = User.objects.create_user(
            email="supervisor@example.com",
            password="testpass123",
            full_name="Supervisor User",
        )
        cls.outsider_user = User.objects.create_user(
            email="outsider@example.com",
            password="testpass123",
            full_name="Outsider User",
        )

        cls.site = ExcavationSite.objects.create(
            site_code="ASSIGN-001",
            name="Assignment Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_end_date=date(2026, 12, 31),
        )
        cls.team = Team.objects.create(
            site=cls.site,
            name="Assignment Team",
            description="Team for assignment validation tests.",
        )
        cls.work_unit = WorkUnit.objects.create(
            site=cls.site,
            team=cls.team,
            unit_code="ASSIGN-001-A1-L1-CTX1",
            sector="Sector A",
            trench="A1",
            layer="L1",
            context_code="CTX-1",
            qr_value="assign:001:a1:l1:ctx1",
            description="Work unit used for assignment tests.",
        )

    def test_assignment_succeeds_for_active_membership_roles(self):
        scenarios = (
            (
                self.field_staff_user,
                self.role_field_staff,
                WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            ),
            (
                self.expert_user,
                self.role_expert,
                WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
            ),
            (
                self.supervisor_user,
                self.role_supervisor,
                WorkUnitAssignment.AssignmentRole.SUPERVISOR,
            ),
        )

        for user, role, assignment_role in scenarios:
            with self.subTest(user=user.email, assignment_role=assignment_role):
                SiteMembership.objects.create(
                    user=user,
                    site=self.site,
                    role=role,
                    is_active=True,
                    activated_at=timezone.now(),
                )
                assignment = WorkUnitAssignment(
                    work_unit=self.work_unit,
                    user=user,
                    assignment_role=assignment_role,
                )

                assignment.full_clean()
                assignment.save()

                self.assertTrue(
                    WorkUnitAssignment.objects.filter(
                        work_unit=self.work_unit,
                        user=user,
                        assignment_role=assignment_role,
                    ).exists()
                )

    def test_assignment_fails_without_site_membership(self):
        assignment = WorkUnitAssignment(
            work_unit=self.work_unit,
            user=self.outsider_user,
            assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
        )

        with self.assertRaises(ValidationError):
            assignment.full_clean()


class FieldworkAdminTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin_user = User.objects.create_superuser(
            email="admin.fieldwork@example.com",
            password="testpass123",
            full_name="Fieldwork Admin",
        )
        cls.supervisor = User.objects.create_user(
            email="site.supervisor@example.com",
            password="testpass123",
            full_name="Site Supervisor",
        )
        cls.worker = User.objects.create_user(
            email="worker@example.com",
            password="testpass123",
            full_name="Field Worker",
        )
        cls.outsider_user = User.objects.create_user(
            email="outsider.admin@example.com",
            password="testpass123",
            full_name="Outsider Admin Test User",
        )
        cls.role_field_staff, _ = Role.objects.get_or_create(
            name=Role.Name.FIELD_STAFF,
            defaults={"description": "Field staff role"},
        )

        cls.site = ExcavationSite.objects.create(
            site_code="ADMIN-SITE-001",
            name="Admin Review Site",
            description="Site used for admin workflow verification.",
            status=ExcavationSite.Status.PENDING_APPROVAL,
            permit_number="ADMIN-PRM-001",
            permit_file="permits/admin-site/permit-evidence.pdf",
            permit_start_date=date(2026, 1, 1),
            permit_end_date=date(2026, 12, 31),
            created_by=cls.supervisor,
        )
        cls.team = Team.objects.create(
            site=cls.site,
            name="Documentation Team",
            description="Admin test team.",
        )
        cls.membership = SiteMembership.objects.create(
            user=cls.worker,
            site=cls.site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            assigned_at=timezone.now(),
            activated_at=timezone.now(),
        )
        cls.work_unit = WorkUnit.objects.create(
            site=cls.site,
            team=cls.team,
            unit_code="ADMIN-A1-L1-CTX1",
            sector="Sector A",
            trench="A1",
            layer="L1",
            context_code="CTX-1",
            qr_value="admin:a1:l1:ctx1",
            description="Admin work unit.",
        )
        cls.assignment = WorkUnitAssignment.objects.create(
            work_unit=cls.work_unit,
            user=cls.worker,
            assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            is_active=True,
        )
        cls.renewal_request = PermitRenewalRequest.objects.create(
            site=cls.site,
            requested_by=cls.supervisor,
            note="Permit renewal requested for continued excavation coverage.",
            supporting_file="permits/admin-site/renewal-note.pdf",
        )

    def setUp(self):
        self.client = Client()
        self.client.force_login(self.admin_user)

    def test_excavation_site_admin_pages_show_permit_and_lifecycle_context(self):
        changelist_response = self.client.get(reverse("admin:fieldwork_excavationsite_changelist"))
        change_response = self.client.get(
            reverse("admin:fieldwork_excavationsite_change", args=[self.site.pk])
        )

        self.assertEqual(changelist_response.status_code, 200)
        self.assertContains(changelist_response, self.site.site_code)
        self.assertContains(changelist_response, self.site.permit_number)
        self.assertContains(change_response, "permit-evidence.pdf")
        self.assertContains(change_response, self.site.created_by.email)

    def test_site_admin_actions_handle_approval_rejection_and_expiry(self):
        changelist_url = reverse("admin:fieldwork_excavationsite_changelist")

        activate_response = self.client.post(
            changelist_url,
            {
                "action": "mark_selected_sites_active",
                "_selected_action": [str(self.site.pk)],
            },
            follow=True,
        )
        self.site.refresh_from_db()
        self.assertEqual(activate_response.status_code, 200)
        self.assertEqual(self.site.status, ExcavationSite.Status.ACTIVE)
        self.assertEqual(self.site.approved_by, self.admin_user)
        self.assertIsNotNone(self.site.approved_at)

        reject_response = self.client.post(
            changelist_url,
            {
                "action": "mark_selected_sites_rejected",
                "_selected_action": [str(self.site.pk)],
            },
            follow=True,
        )
        self.site.refresh_from_db()
        self.assertEqual(reject_response.status_code, 200)
        self.assertEqual(self.site.status, ExcavationSite.Status.REJECTED)
        self.assertIsNone(self.site.approved_by)
        self.assertIsNone(self.site.approved_at)
        self.assertTrue(self.site.rejection_reason)

        expire_response = self.client.post(
            changelist_url,
            {
                "action": "mark_selected_sites_expired",
                "_selected_action": [str(self.site.pk)],
            },
            follow=True,
        )
        self.site.refresh_from_db()
        self.assertEqual(expire_response.status_code, 200)
        self.assertEqual(self.site.status, ExcavationSite.Status.EXPIRED)

    def test_team_work_unit_and_assignment_admin_pages_load(self):
        team_response = self.client.get(reverse("admin:fieldwork_team_changelist"))
        work_unit_response = self.client.get(reverse("admin:fieldwork_workunit_changelist"))
        assignment_response = self.client.get(
            reverse("admin:fieldwork_workunitassignment_changelist")
        )

        self.assertEqual(team_response.status_code, 200)
        self.assertEqual(work_unit_response.status_code, 200)
        self.assertEqual(assignment_response.status_code, 200)
        self.assertContains(team_response, self.team.name)
        self.assertContains(work_unit_response, self.work_unit.unit_code)
        self.assertContains(assignment_response, self.worker.email)

    def test_renewal_request_admin_pages_load(self):
        changelist_response = self.client.get(
            reverse("admin:fieldwork_permitrenewalrequest_changelist")
        )
        change_response = self.client.get(
            reverse("admin:fieldwork_permitrenewalrequest_change", args=[self.renewal_request.pk])
        )

        self.assertEqual(changelist_response.status_code, 200)
        self.assertEqual(change_response.status_code, 200)
        self.assertContains(changelist_response, self.site.site_code)
        self.assertContains(changelist_response, self.supervisor.email)
        self.assertContains(change_response, "renewal-note.pdf")
        self.assertContains(change_response, self.renewal_request.note)

    def test_assignment_fails_for_inactive_membership(self):
        SiteMembership.objects.create(
            user=self.outsider_user,
            site=self.site,
            role=self.role_field_staff,
            is_active=False,
            deactivated_at=timezone.now(),
        )
        assignment = WorkUnitAssignment(
            work_unit=self.work_unit,
            user=self.outsider_user,
            assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
        )

        with self.assertRaises(ValidationError):
            assignment.full_clean()
