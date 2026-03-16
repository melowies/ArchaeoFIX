from datetime import date

from django.core.exceptions import ValidationError
from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import Role, SiteMembership, User

from .models import ExcavationSite, Team, WorkUnit, WorkUnitAssignment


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
