import uuid
from datetime import date, timedelta

from django.contrib.auth.tokens import default_token_generator
from django.core import mail
from django.core.exceptions import ValidationError
from django.db import IntegrityError, transaction
from django.test import override_settings
from django.test import Client
from django.test import TestCase
from django.urls import reverse
from django.utils.encoding import force_bytes
from django.utils.http import urlsafe_base64_encode
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from apps.fieldwork.models import ExcavationSite, Team

from .models import Role, SiteInvitation, SiteMembership, User
from .services import get_active_membership_for_user


class AccountsSchemaTestCase(TestCase):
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

        cls.supervisor = User.objects.create_user(
            email="supervisor@example.com",
            password="testpass123",
            full_name="Supervisor User",
        )
        cls.field_staff = User.objects.create_user(
            email="field@example.com",
            password="testpass123",
            full_name="Field Staff User",
        )
        cls.expert = User.objects.create_user(
            email="expert@example.com",
            password="testpass123",
            full_name="Expert User",
        )

        cls.site = ExcavationSite.objects.create(
            site_code="ACCOUNT-SITE",
            name="Account Test Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-ACC-001",
            permit_start_date=date(2026, 3, 1),
            permit_end_date=date(2026, 12, 31),
            created_by=cls.supervisor,
        )
        cls.team = Team.objects.create(
            site=cls.site,
            name="Field Team",
            description="Team used by account-level schema tests.",
        )


class SiteMembershipModelTests(AccountsSchemaTestCase):
    def test_membership_persists_invitation_and_activation_fields(self):
        assigned_at = timezone.now()
        membership = SiteMembership.objects.create(
            user=self.field_staff,
            site=self.site,
            role=self.role_field_staff,
            invited_by=self.supervisor,
            is_active=True,
            assigned_at=assigned_at,
            activated_at=assigned_at,
        )

        stored_membership = SiteMembership.objects.get(pk=membership.pk)
        self.assertEqual(stored_membership.role, self.role_field_staff)
        self.assertEqual(stored_membership.invited_by, self.supervisor)
        self.assertTrue(stored_membership.is_active)
        self.assertEqual(stored_membership.activated_at, assigned_at)
        self.assertIsNone(stored_membership.deactivated_at)

    def test_inactive_membership_stores_deactivated_at(self):
        deactivated_at = timezone.now()
        membership = SiteMembership.objects.create(
            user=self.expert,
            site=self.site,
            role=self.role_expert,
            invited_by=self.supervisor,
            is_active=False,
            activated_at=timezone.now(),
            deactivated_at=deactivated_at,
        )

        self.assertFalse(membership.is_active)
        self.assertEqual(membership.deactivated_at, deactivated_at)

    def test_unique_user_site_constraint_still_applies(self):
        SiteMembership.objects.create(
            user=self.field_staff,
            site=self.site,
            role=self.role_field_staff,
            is_active=True,
        )

        with self.assertRaises(IntegrityError):
            with transaction.atomic():
                SiteMembership.objects.create(
                    user=self.field_staff,
                    site=self.site,
                    role=self.role_expert,
                    is_active=True,
                )


class SiteInvitationModelTests(AccountsSchemaTestCase):
    def test_invitation_creation_works_with_required_fields_and_optional_team(self):
        invitation = SiteInvitation(
            site=self.site,
            email="future.user@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
            team=self.team,
            message="Please join the field team.",
        )

        invitation.full_clean()
        invitation.save()

        stored_invitation = SiteInvitation.objects.get(pk=invitation.pk)
        self.assertEqual(stored_invitation.status, SiteInvitation.Status.PENDING)
        self.assertEqual(stored_invitation.team, self.team)
        self.assertIsNone(stored_invitation.accepted_at)
        self.assertIsNone(stored_invitation.accepted_by)

    def test_invitation_can_target_email_without_existing_user_account(self):
        invitation = SiteInvitation.objects.create(
            site=self.site,
            email="new.archaeologist@example.com",
            role=self.role_expert,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=14),
        )

        self.assertFalse(User.objects.filter(email=invitation.email).exists())
        self.assertEqual(invitation.email, "new.archaeologist@example.com")

    def test_token_uniqueness_is_enforced(self):
        shared_token = uuid.uuid4()
        SiteInvitation.objects.create(
            site=self.site,
            email="first@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
            token=shared_token,
        )

        with self.assertRaises(IntegrityError):
            with transaction.atomic():
                SiteInvitation.objects.create(
                    site=self.site,
                    email="second@example.com",
                    role=self.role_expert,
                    invited_by=self.supervisor,
                    expires_at=timezone.now() + timedelta(days=7),
                    token=shared_token,
                )

    def test_invitation_status_values_can_exist_in_expected_states(self):
        SiteInvitation.objects.create(
            site=self.site,
            email="pending@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.PENDING,
            expires_at=timezone.now() + timedelta(days=7),
        )
        SiteInvitation.objects.create(
            site=self.site,
            email=self.expert.email,
            role=self.role_expert,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.ACCEPTED,
            expires_at=timezone.now() + timedelta(days=7),
            accepted_at=timezone.now(),
            accepted_by=self.expert,
        )
        SiteInvitation.objects.create(
            site=self.site,
            email="expired@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.EXPIRED,
            expires_at=timezone.now() - timedelta(days=1),
        )
        SiteInvitation.objects.create(
            site=self.site,
            email="cancelled@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.CANCELLED,
            expires_at=timezone.now() + timedelta(days=7),
        )

        statuses = set(SiteInvitation.objects.values_list("status", flat=True))
        self.assertSetEqual(
            statuses,
            {
                SiteInvitation.Status.PENDING,
                SiteInvitation.Status.ACCEPTED,
                SiteInvitation.Status.EXPIRED,
                SiteInvitation.Status.CANCELLED,
            },
        )

    def test_accepted_invitation_data_can_be_populated_later(self):
        invitation = SiteInvitation.objects.create(
            site=self.site,
            email=self.expert.email,
            role=self.role_expert,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )

        invitation.status = SiteInvitation.Status.ACCEPTED
        invitation.accepted_at = timezone.now()
        invitation.accepted_by = self.expert
        invitation.full_clean()
        invitation.save()

        stored_invitation = SiteInvitation.objects.get(pk=invitation.pk)
        self.assertEqual(stored_invitation.status, SiteInvitation.Status.ACCEPTED)
        self.assertEqual(stored_invitation.accepted_by, self.expert)
        self.assertIsNotNone(stored_invitation.accepted_at)

    def test_accepted_invitation_rejects_mismatched_accepting_user(self):
        invitation = SiteInvitation(
            site=self.site,
            email="someone.else@example.com",
            role=self.role_expert,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.ACCEPTED,
            expires_at=timezone.now() + timedelta(days=7),
            accepted_at=timezone.now(),
            accepted_by=self.expert,
        )

        with self.assertRaises(ValidationError):
            invitation.full_clean()


class ActiveMembershipResolutionTests(AccountsSchemaTestCase):
    def test_get_active_membership_prefers_latest_activation_or_assignment_timestamp(self):
        latest_assigned_site = ExcavationSite.objects.create(
            site_code="ACCOUNT-SITE-LATEST",
            name="Latest Membership Site",
            status=ExcavationSite.Status.PENDING_APPROVAL,
            created_by=self.supervisor,
        )
        older_activated_site = ExcavationSite.objects.create(
            site_code="ACCOUNT-SITE-OLDER",
            name="Older Membership Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-ACC-002",
            permit_start_date=date(2026, 1, 1),
            permit_end_date=date(2026, 12, 31),
            created_by=self.supervisor,
        )

        now = timezone.now()
        SiteMembership.objects.create(
            user=self.field_staff,
            site=older_activated_site,
            role=self.role_field_staff,
            is_active=True,
            assigned_at=now - timedelta(days=10),
            activated_at=now - timedelta(days=5),
        )
        expected_membership = SiteMembership.objects.create(
            user=self.field_staff,
            site=latest_assigned_site,
            role=self.role_field_staff,
            is_active=True,
            assigned_at=now - timedelta(days=1),
            activated_at=None,
        )
        SiteMembership.objects.create(
            user=self.field_staff,
            site=self.site,
            role=self.role_field_staff,
            is_active=False,
            assigned_at=now,
            activated_at=now,
            deactivated_at=now,
        )

        active_membership = get_active_membership_for_user(self.field_staff)

        self.assertIsNotNone(active_membership)
        self.assertEqual(active_membership.id, expected_membership.id)
        self.assertEqual(active_membership.site, latest_assigned_site)

    def test_get_active_membership_returns_none_when_user_has_no_active_site_membership(self):
        inactive_user = User.objects.create_user(
            email="inactive.member@example.com",
            password="testpass123",
            full_name="Inactive Member",
        )
        SiteMembership.objects.create(
            user=inactive_user,
            site=self.site,
            role=self.role_field_staff,
            is_active=False,
            assigned_at=timezone.now(),
            activated_at=timezone.now(),
            deactivated_at=timezone.now(),
        )

        self.assertIsNone(get_active_membership_for_user(inactive_user))

    def test_reference_management_role_tracks_active_site_membership(self):
        expert_site = ExcavationSite.objects.create(
            site_code="ACCOUNT-SITE-EXPERT",
            name="Expert Membership Site",
            status=ExcavationSite.Status.ACTIVE,
            created_by=self.supervisor,
        )
        field_site = ExcavationSite.objects.create(
            site_code="ACCOUNT-SITE-FIELD",
            name="Field Membership Site",
            status=ExcavationSite.Status.ACTIVE,
            created_by=self.supervisor,
        )
        mixed_role_user = User.objects.create_user(
            email="mixed.role@example.com",
            password="testpass123",
            full_name="Mixed Role User",
        )
        expert_membership = SiteMembership.objects.create(
            user=mixed_role_user,
            site=expert_site,
            role=self.role_expert,
            is_active=True,
            assigned_at=timezone.now() - timedelta(days=3),
            activated_at=timezone.now() - timedelta(days=2),
        )
        field_membership = SiteMembership.objects.create(
            user=mixed_role_user,
            site=field_site,
            role=self.role_field_staff,
            is_active=True,
            assigned_at=timezone.now() - timedelta(days=1),
            activated_at=timezone.now(),
        )

        mixed_role_user.active_membership = field_membership
        mixed_role_user.save(update_fields=("active_membership", "updated_at"))
        mixed_role_user.refresh_from_db()

        self.assertEqual(mixed_role_user.active_role_name, Role.Name.FIELD_STAFF)
        self.assertFalse(mixed_role_user.can_manage_reference_data)

        mixed_role_user.active_membership = expert_membership
        mixed_role_user.save(update_fields=("active_membership", "updated_at"))
        mixed_role_user.refresh_from_db()

        self.assertEqual(
            mixed_role_user.active_role_name,
            Role.Name.EXPERT_ARCHAEOLOGIST,
        )
        self.assertTrue(mixed_role_user.can_manage_reference_data)


class AuthContextResponseTests(APITestCase):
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

        cls.field_staff = User.objects.create_user(
            email="auth.field@example.com",
            password="testpass123",
            full_name="Auth Field Staff",
        )
        cls.expert = User.objects.create_user(
            email="auth.expert@example.com",
            password="testpass123",
            full_name="Auth Expert",
        )
        cls.supervisor = User.objects.create_user(
            email="auth.supervisor@example.com",
            password="testpass123",
            full_name="Auth Supervisor",
        )
        cls.unassigned_user = User.objects.create_user(
            email="auth.unassigned@example.com",
            password="testpass123",
            full_name="Auth Unassigned",
        )

        now = timezone.now()
        today = timezone.localdate()
        cls.active_site = ExcavationSite.objects.create(
            site_code="AUTH-ACTIVE",
            name="Auth Active Excavation",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="AUTH-PRM-001",
            permit_start_date=today - timedelta(days=60),
            permit_end_date=today + timedelta(days=180),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=now,
        )
        cls.pending_site = ExcavationSite.objects.create(
            site_code="AUTH-PENDING",
            name="Auth Pending Excavation",
            status=ExcavationSite.Status.PENDING_APPROVAL,
            permit_number="AUTH-PRM-002",
            permit_start_date=today - timedelta(days=15),
            permit_end_date=today + timedelta(days=120),
            created_by=cls.supervisor,
        )
        cls.effectively_expired_site = ExcavationSite.objects.create(
            site_code="AUTH-EXPIRED",
            name="Auth Expired Excavation",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="AUTH-PRM-003",
            permit_start_date=today - timedelta(days=365),
            permit_end_date=today - timedelta(days=1),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=now - timedelta(days=300),
        )

        SiteMembership.objects.create(
            user=cls.field_staff,
            site=cls.active_site,
            role=cls.role_field_staff,
            is_active=True,
            assigned_at=now - timedelta(days=5),
            activated_at=now - timedelta(days=4),
            invited_by=cls.supervisor,
        )
        SiteMembership.objects.create(
            user=cls.expert,
            site=cls.effectively_expired_site,
            role=cls.role_expert,
            is_active=True,
            assigned_at=now - timedelta(days=3),
            activated_at=now - timedelta(days=2),
            invited_by=cls.supervisor,
        )
        SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.pending_site,
            role=cls.role_supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=1),
            activated_at=now - timedelta(hours=12),
        )

    def _login(self, email, password="testpass123"):
        return self.client.post(
            reverse("auth-login"),
            {"email": email, "password": password},
            format="json",
        )

    def test_field_staff_login_returns_role_and_site_context(self):
        response = self._login(self.field_staff.email)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertIn("access", response.data)
        self.assertIn("refresh", response.data)
        self.assertEqual(response.data["user"]["email"], self.field_staff.email)
        self.assertEqual(response.data["user"]["full_name"], self.field_staff.full_name)
        self.assertFalse(response.data["user"]["is_superuser"])
        self.assertEqual(response.data["active_membership"]["role"], Role.Name.FIELD_STAFF)
        self.assertEqual(
            response.data["active_membership"]["site"]["site_code"],
            self.active_site.site_code,
        )
        self.assertEqual(
            response.data["active_membership"]["site"]["status"],
            ExcavationSite.Status.ACTIVE,
        )
        self.assertEqual(
            response.data["active_membership"]["site"]["permit_expires_at"],
            str(self.active_site.permit_end_date),
        )
        self.assertFalse(response.data["active_membership"]["is_supervisor"])

    def test_expert_login_returns_role_and_site_context(self):
        response = self._login(self.expert.email)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            response.data["active_membership"]["role"],
            Role.Name.EXPERT_ARCHAEOLOGIST,
        )
        self.assertEqual(
            response.data["active_membership"]["site"]["site_code"],
            self.effectively_expired_site.site_code,
        )
        self.assertEqual(
            response.data["active_membership"]["site"]["status"],
            ExcavationSite.Status.EXPIRED,
        )
        self.assertFalse(response.data["active_membership"]["is_supervisor"])

    def test_me_endpoint_reflects_effectively_expired_site_status(self):
        login_response = self._login(self.expert.email)
        access_token = login_response.data["access"]

        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {access_token}")
        me_response = self.client.get(reverse("auth-me"))

        self.assertEqual(me_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            me_response.data["active_membership"]["site"]["status"],
            ExcavationSite.Status.EXPIRED,
        )
        self.assertEqual(
            me_response.data["active_membership"]["site"]["permit_expires_at"],
            str(self.effectively_expired_site.permit_end_date),
        )

    def test_supervisor_login_returns_role_and_site_context(self):
        response = self._login(self.supervisor.email)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["active_membership"]["role"], Role.Name.SUPERVISOR)
        self.assertEqual(
            response.data["active_membership"]["site"]["site_code"],
            self.pending_site.site_code,
        )
        self.assertEqual(
            response.data["active_membership"]["site"]["status"],
            ExcavationSite.Status.PENDING_APPROVAL,
        )
        self.assertTrue(response.data["active_membership"]["is_supervisor"])

    def test_login_returns_null_active_membership_when_user_has_no_active_membership(self):
        response = self._login(self.unassigned_user.email)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertIn("access", response.data)
        self.assertIn("refresh", response.data)
        self.assertEqual(response.data["user"]["email"], self.unassigned_user.email)
        self.assertIsNone(response.data["active_membership"])

    def test_me_endpoint_returns_same_context_structure_as_login(self):
        login_response = self._login(self.supervisor.email)
        access_token = login_response.data["access"]

        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {access_token}")
        me_response = self.client.get(reverse("auth-me"))

        self.assertEqual(me_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            me_response.data,
            {
                "user": login_response.data["user"],
                "active_membership": login_response.data["active_membership"],
                "current_role": login_response.data["current_role"],
                "current_role_label": login_response.data["current_role_label"],
                "active_site_summary": login_response.data["active_site_summary"],
                "permit_context": login_response.data["permit_context"],
                "memberships": login_response.data["memberships"],
            },
        )

    def test_refresh_returns_401_when_token_user_no_longer_exists(self):
        login_response = self._login(self.supervisor.email)
        refresh_token = login_response.data["refresh"]

        self.supervisor.delete()

        refresh_response = self.client.post(
            reverse("auth-token-refresh"),
            {"refresh": refresh_token},
            format="json",
        )

        self.assertEqual(refresh_response.status_code, status.HTTP_401_UNAUTHORIZED)
        self.assertEqual(refresh_response.data["code"], "token_not_valid")


@override_settings(EMAIL_BACKEND="django.core.mail.backends.locmem.EmailBackend")
class PasswordResetApiTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.user = User.objects.create_user(
            email="password.reset@example.com",
            password="oldpass123",
            full_name="Password Reset User",
        )

    def setUp(self):
        mail.outbox = []

    def test_forgot_password_returns_generic_success_for_unknown_email(self):
        response = self.client.post(
            reverse("auth-forgot-password"),
            {"email": "unknown@example.com"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(mail.outbox), 0)

    def test_forgot_password_sends_reset_email_for_known_user(self):
        response = self.client.post(
            reverse("auth-forgot-password"),
            {"email": self.user.email},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(mail.outbox), 1)
        self.assertIn("UID:", mail.outbox[0].body)
        self.assertIn("Token:", mail.outbox[0].body)
        self.assertIn("/api/v1/auth/reset-password/", mail.outbox[0].body)

    def test_reset_password_updates_user_password(self):
        uid = urlsafe_base64_encode(force_bytes(self.user.pk))
        token = default_token_generator.make_token(self.user)

        response = self.client.post(
            reverse("auth-reset-password"),
            {
                "uid": uid,
                "token": token,
                "new_password": "newpass456",
                "confirm_password": "newpass456",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.user.refresh_from_db()
        self.assertTrue(self.user.check_password("newpass456"))

    def test_reset_password_rejects_invalid_token(self):
        uid = urlsafe_base64_encode(force_bytes(self.user.pk))

        response = self.client.post(
            reverse("auth-reset-password"),
            {
                "uid": uid,
                "token": "invalid-token",
                "new_password": "newpass456",
                "confirm_password": "newpass456",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("token", response.data)


class CurrentUserProfileUpdateTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.user = User.objects.create_user(
            email="profile.update@example.com",
            password="testpass123",
            full_name="Old Name",
        )

    def setUp(self):
        self.client.force_authenticate(self.user)

    def test_me_patch_updates_full_name(self):
        response = self.client.patch(
            reverse("auth-me"),
            {"full_name": "Updated Name"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.user.refresh_from_db()
        self.assertEqual(self.user.full_name, "Updated Name")
        self.assertEqual(response.data["user"]["full_name"], "Updated Name")


class SupervisorInvitationWorkflowTests(APITestCase):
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

        cls.supervisor = User.objects.create_user(
            email="workflow.supervisor@example.com",
            password="testpass123",
            full_name="Workflow Supervisor",
        )
        cls.field_staff = User.objects.create_user(
            email="workflow.field@example.com",
            password="testpass123",
            full_name="Workflow Field Staff",
        )
        cls.pending_supervisor = User.objects.create_user(
            email="workflow.pending.supervisor@example.com",
            password="testpass123",
            full_name="Pending Site Supervisor",
        )
        cls.other_supervisor = User.objects.create_user(
            email="workflow.other.supervisor@example.com",
            password="testpass123",
            full_name="Other Site Supervisor",
        )
        cls.expired_supervisor = User.objects.create_user(
            email="workflow.expired.supervisor@example.com",
            password="testpass123",
            full_name="Expired Site Supervisor",
        )
        cls.invited_user = User.objects.create_user(
            email="workflow.invited@example.com",
            password="testpass123",
            full_name="Invited User",
        )
        cls.reactivated_user = User.objects.create_user(
            email="workflow.reactivated@example.com",
            password="testpass123",
            full_name="Reactivated User",
        )
        cls.wrong_user = User.objects.create_user(
            email="workflow.wrong@example.com",
            password="testpass123",
            full_name="Wrong User",
        )
        cls.member_user = User.objects.create_user(
            email="workflow.member@example.com",
            password="testpass123",
            full_name="Workflow Member",
        )
        cls.expired_member_user = User.objects.create_user(
            email="workflow.expired.member@example.com",
            password="testpass123",
            full_name="Expired Workflow Member",
        )

        now = timezone.now()
        today = timezone.localdate()
        cls.active_site = ExcavationSite.objects.create(
            site_code="WF-ACTIVE",
            name="Workflow Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="WF-PRM-001",
            permit_start_date=today - timedelta(days=60),
            permit_end_date=today + timedelta(days=180),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=now,
        )
        cls.pending_site = ExcavationSite.objects.create(
            site_code="WF-PENDING",
            name="Workflow Pending Site",
            status=ExcavationSite.Status.PENDING_APPROVAL,
            permit_number="WF-PRM-002",
            permit_start_date=today - timedelta(days=30),
            permit_end_date=today + timedelta(days=120),
            created_by=cls.pending_supervisor,
        )
        cls.other_active_site = ExcavationSite.objects.create(
            site_code="WF-OTHER",
            name="Workflow Other Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="WF-PRM-003",
            permit_start_date=today - timedelta(days=45),
            permit_end_date=today + timedelta(days=150),
            created_by=cls.other_supervisor,
            approved_by=cls.other_supervisor,
            approved_at=now,
        )
        cls.expired_site = ExcavationSite.objects.create(
            site_code="WF-EXPIRED",
            name="Workflow Expired Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="WF-PRM-004",
            permit_start_date=today - timedelta(days=180),
            permit_end_date=today - timedelta(days=1),
            created_by=cls.expired_supervisor,
            approved_by=cls.expired_supervisor,
            approved_at=now - timedelta(days=90),
        )
        cls.team = Team.objects.create(
            site=cls.active_site,
            name="Ceramic Analysis Team",
            description="Workflow team for invitation tests.",
        )

        cls.supervisor_membership = SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.active_site,
            role=cls.role_supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=5),
            activated_at=now - timedelta(days=4),
        )
        SiteMembership.objects.create(
            user=cls.field_staff,
            site=cls.active_site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=4),
            activated_at=now - timedelta(days=3),
        )
        SiteMembership.objects.create(
            user=cls.pending_supervisor,
            site=cls.pending_site,
            role=cls.role_supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=3),
            activated_at=now - timedelta(days=2),
        )
        SiteMembership.objects.create(
            user=cls.other_supervisor,
            site=cls.other_active_site,
            role=cls.role_supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=2),
            activated_at=now - timedelta(days=1),
        )
        SiteMembership.objects.create(
            user=cls.expired_supervisor,
            site=cls.expired_site,
            role=cls.role_supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=2),
            activated_at=now - timedelta(days=1),
        )
        cls.member_membership = SiteMembership.objects.create(
            user=cls.member_user,
            site=cls.active_site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=2),
            activated_at=now - timedelta(days=1),
        )
        cls.inactive_membership = SiteMembership.objects.create(
            user=cls.reactivated_user,
            site=cls.active_site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=False,
            assigned_at=now - timedelta(days=30),
            activated_at=now - timedelta(days=29),
            deactivated_at=now - timedelta(days=10),
        )
        cls.expired_member_membership = SiteMembership.objects.create(
            user=cls.expired_member_user,
            site=cls.expired_site,
            role=cls.role_field_staff,
            invited_by=cls.expired_supervisor,
            is_active=True,
            assigned_at=now - timedelta(days=20),
            activated_at=now - timedelta(days=19),
        )

    def _authenticate(self, user):
        self.client.force_authenticate(user=user)

    def test_supervisor_can_create_invitation_for_active_site(self):
        self._authenticate(self.supervisor)

        response = self.client.post(
            reverse("invitation-list"),
            {
                "site_id": self.active_site.id,
                "email": "new.worker@example.com",
                "role": Role.Name.FIELD_STAFF,
                "team_id": self.team.id,
                "message": "Join the ceramic documentation team.",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        invitation = SiteInvitation.objects.get(pk=response.data["id"])
        self.assertEqual(invitation.site, self.active_site)
        self.assertEqual(invitation.role, self.role_field_staff)
        self.assertEqual(invitation.invited_by, self.supervisor)
        self.assertEqual(invitation.status, SiteInvitation.Status.PENDING)
        self.assertEqual(invitation.team, self.team)
        self.assertEqual(response.data["email"], "new.worker@example.com")
        self.assertEqual(response.data["role"], Role.Name.FIELD_STAFF)
        self.assertEqual(response.data["site"]["site_code"], self.active_site.site_code)
        self.assertTrue(response.data["token"])

    def test_non_supervisor_cannot_create_invitation(self):
        self._authenticate(self.field_staff)

        response = self.client.post(
            reverse("invitation-list"),
            {
                "site_id": self.active_site.id,
                "email": "blocked.worker@example.com",
                "role": Role.Name.FIELD_STAFF,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        self.assertFalse(
            SiteInvitation.objects.filter(email="blocked.worker@example.com").exists()
        )

    def test_supervisor_cannot_invite_into_non_active_site(self):
        self._authenticate(self.pending_supervisor)

        response = self.client.post(
            reverse("invitation-list"),
            {
                "site_id": self.pending_site.id,
                "email": "pending.worker@example.com",
                "role": Role.Name.FIELD_STAFF,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("site_id", response.data)

    def test_supervisor_cannot_invite_into_effectively_expired_site(self):
        self._authenticate(self.expired_supervisor)

        response = self.client.post(
            reverse("invitation-list"),
            {
                "site_id": self.expired_site.id,
                "email": "expired.worker@example.com",
                "role": Role.Name.FIELD_STAFF,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("site_id", response.data)

    def test_supervisor_cannot_invite_supervisor_role(self):
        self._authenticate(self.supervisor)

        response = self.client.post(
            reverse("invitation-list"),
            {
                "site_id": self.active_site.id,
                "email": "new.supervisor@example.com",
                "role": Role.Name.SUPERVISOR,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("role", response.data)

    def test_pending_invitations_list_correctly(self):
        pending_invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email="pending.list@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )
        accepted_invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email=self.invited_user.email,
            role=self.role_expert,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.ACCEPTED,
            expires_at=timezone.now() + timedelta(days=7),
            accepted_at=timezone.now(),
            accepted_by=self.invited_user,
        )
        expired_invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email="expired.list@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.PENDING,
            expires_at=timezone.now() - timedelta(days=1),
        )
        cancelled_invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email="cancelled.list@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.CANCELLED,
            expires_at=timezone.now() + timedelta(days=7),
        )
        SiteInvitation.objects.create(
            site=self.other_active_site,
            email="other.site@example.com",
            role=self.role_field_staff,
            invited_by=self.other_supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )

        self._authenticate(self.supervisor)
        response = self.client.get(
            reverse("invitation-list"),
            {"site_id": self.active_site.id},
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        payload = response.data["results"] if "results" in response.data else response.data
        returned_statuses = {item["status"] for item in payload}
        returned_emails = {item["email"] for item in payload}
        self.assertSetEqual(
            returned_statuses,
            {
                SiteInvitation.Status.PENDING,
                SiteInvitation.Status.ACCEPTED,
                SiteInvitation.Status.EXPIRED,
                SiteInvitation.Status.CANCELLED,
            },
        )
        self.assertIn(pending_invitation.email, returned_emails)
        self.assertIn(accepted_invitation.email, returned_emails)
        self.assertIn(cancelled_invitation.email, returned_emails)
        self.assertNotIn("other.site@example.com", returned_emails)
        expired_invitation.refresh_from_db()
        self.assertEqual(expired_invitation.status, SiteInvitation.Status.EXPIRED)

    def test_accept_invitation_creates_membership(self):
        invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email=self.invited_user.email,
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )

        self._authenticate(self.invited_user)
        response = self.client.post(
            reverse("invitation-accept"),
            {"token": str(invitation.token)},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        membership = SiteMembership.objects.get(
            user=self.invited_user,
            site=self.active_site,
        )
        invitation.refresh_from_db()
        self.assertEqual(invitation.status, SiteInvitation.Status.ACCEPTED)
        self.assertEqual(invitation.accepted_by, self.invited_user)
        self.assertTrue(membership.is_active)
        self.assertEqual(membership.role, self.role_field_staff)
        self.assertEqual(membership.invited_by, self.supervisor)
        self.assertIsNotNone(membership.activated_at)
        self.assertEqual(
            response.data["membership"]["site"]["site_code"],
            self.active_site.site_code,
        )

    def test_accept_invitation_reactivates_existing_membership(self):
        invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email=self.reactivated_user.email,
            role=self.role_expert,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )
        original_count = SiteMembership.objects.filter(
            user=self.reactivated_user,
            site=self.active_site,
        ).count()

        self._authenticate(self.reactivated_user)
        response = self.client.post(
            reverse("invitation-accept"),
            {"token": str(invitation.token)},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            SiteMembership.objects.filter(
                user=self.reactivated_user,
                site=self.active_site,
            ).count(),
            original_count,
        )
        self.inactive_membership.refresh_from_db()
        self.assertTrue(self.inactive_membership.is_active)
        self.assertEqual(self.inactive_membership.role, self.role_expert)
        self.assertEqual(self.inactive_membership.invited_by, self.supervisor)
        self.assertIsNotNone(self.inactive_membership.activated_at)
        self.assertIsNone(self.inactive_membership.deactivated_at)

    def test_accept_invitation_fails_for_expired_token(self):
        invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email=self.invited_user.email,
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() - timedelta(days=1),
        )

        self._authenticate(self.invited_user)
        response = self.client.post(
            reverse("invitation-accept"),
            {"token": str(invitation.token)},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("token", response.data)
        invitation.refresh_from_db()
        self.assertEqual(invitation.status, SiteInvitation.Status.EXPIRED)

    def test_accept_invitation_fails_for_effectively_expired_site(self):
        invitation = SiteInvitation.objects.create(
            site=self.expired_site,
            email=self.invited_user.email,
            role=self.role_field_staff,
            invited_by=self.expired_supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )

        self._authenticate(self.invited_user)
        response = self.client.post(
            reverse("invitation-accept"),
            {"token": str(invitation.token)},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("token", response.data)
        self.assertFalse(
            SiteMembership.objects.filter(
                user=self.invited_user,
                site=self.expired_site,
            ).exists()
        )

    def test_accept_invitation_fails_for_wrong_email_user(self):
        invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email=self.invited_user.email,
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )

        self._authenticate(self.wrong_user)
        response = self.client.post(
            reverse("invitation-accept"),
            {"token": str(invitation.token)},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("token", response.data)
        self.assertFalse(
            SiteMembership.objects.filter(
                user=self.wrong_user,
                site=self.active_site,
            ).exists()
        )

    def test_cancel_invitation_works_only_for_pending_invitations(self):
        pending_invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email="cancel.pending@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )
        accepted_invitation = SiteInvitation.objects.create(
            site=self.active_site,
            email=self.invited_user.email,
            role=self.role_expert,
            invited_by=self.supervisor,
            status=SiteInvitation.Status.ACCEPTED,
            expires_at=timezone.now() + timedelta(days=7),
            accepted_at=timezone.now(),
            accepted_by=self.invited_user,
        )

        self._authenticate(self.supervisor)
        cancel_response = self.client.post(
            reverse("invitation-cancel", args=[pending_invitation.id]),
            format="json",
        )
        invalid_cancel_response = self.client.post(
            reverse("invitation-cancel", args=[accepted_invitation.id]),
            format="json",
        )

        self.assertEqual(cancel_response.status_code, status.HTTP_200_OK)
        pending_invitation.refresh_from_db()
        self.assertEqual(pending_invitation.status, SiteInvitation.Status.CANCELLED)
        self.assertEqual(invalid_cancel_response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_supervisor_can_update_member_role_between_field_staff_and_expert(self):
        self._authenticate(self.supervisor)

        promote_response = self.client.patch(
            reverse("site-membership-role", args=[self.member_membership.id]),
            {"role": Role.Name.EXPERT_ARCHAEOLOGIST},
            format="json",
        )
        demote_response = self.client.patch(
            reverse("site-membership-role", args=[self.member_membership.id]),
            {"role": Role.Name.FIELD_STAFF},
            format="json",
        )

        self.assertEqual(promote_response.status_code, status.HTTP_200_OK)
        self.assertEqual(demote_response.status_code, status.HTTP_200_OK)
        self.member_membership.refresh_from_db()
        self.assertEqual(self.member_membership.role, self.role_field_staff)
        self.assertEqual(promote_response.data["role_name"], Role.Name.EXPERT_ARCHAEOLOGIST)

    def test_supervisor_cannot_update_member_role_for_effectively_expired_site(self):
        self._authenticate(self.expired_supervisor)

        response = self.client.patch(
            reverse("site-membership-role", args=[self.expired_member_membership.id]),
            {"role": Role.Name.EXPERT_ARCHAEOLOGIST},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.expired_member_membership.refresh_from_db()
        self.assertEqual(self.expired_member_membership.role, self.role_field_staff)

    def test_duplicate_pending_invitations_are_rejected(self):
        SiteInvitation.objects.create(
            site=self.active_site,
            email="duplicate@example.com",
            role=self.role_field_staff,
            invited_by=self.supervisor,
            expires_at=timezone.now() + timedelta(days=7),
        )

        self._authenticate(self.supervisor)
        response = self.client.post(
            reverse("invitation-list"),
            {
                "site_id": self.active_site.id,
                "email": "DUPLICATE@example.com",
                "role": Role.Name.FIELD_STAFF,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("email", response.data)

    def test_signup_rejects_direct_site_membership_assignment(self):
        response = self.client.post(
            reverse("auth-signup"),
            {
                "email": "self.join@example.com",
                "full_name": "Self Join User",
                "password": "testpass123",
                "site_id": self.active_site.id,
                "role_id": self.role_field_staff.id,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)


class AccountsAdminTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin_user = User.objects.create_superuser(
            email="admin.accounts@example.com",
            password="testpass123",
            full_name="Accounts Admin",
        )
        cls.supervisor = User.objects.create_user(
            email="admin.supervisor@example.com",
            password="testpass123",
            full_name="Admin Supervisor",
        )
        cls.member = User.objects.create_user(
            email="member@example.com",
            password="testpass123",
            full_name="Admin Member",
        )
        cls.role_field_staff, _ = Role.objects.get_or_create(
            name=Role.Name.FIELD_STAFF,
            defaults={"description": "Field staff role"},
        )
        cls.role_supervisor, _ = Role.objects.get_or_create(
            name=Role.Name.SUPERVISOR,
            defaults={"description": "Supervisor role"},
        )

        cls.site = ExcavationSite.objects.create(
            site_code="ADMIN-ACCOUNT-SITE",
            name="Admin Account Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="ADMIN-ACC-001",
            permit_start_date=date(2026, 1, 1),
            permit_end_date=date(2026, 12, 31),
            created_by=cls.supervisor,
            approved_by=cls.admin_user,
            approved_at=timezone.now(),
        )
        cls.team = Team.objects.create(
            site=cls.site,
            name="Admin Team",
            description="Team for invitation admin tests.",
        )
        cls.membership = SiteMembership.objects.create(
            user=cls.member,
            site=cls.site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            assigned_at=timezone.now(),
            activated_at=timezone.now(),
        )
        cls.invitation = SiteInvitation.objects.create(
            site=cls.site,
            email="invitee@example.com",
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            team=cls.team,
            status=SiteInvitation.Status.PENDING,
            expires_at=timezone.now() + timedelta(days=7),
            message="Please join the active site.",
        )

    def setUp(self):
        self.client = Client()
        self.client.force_login(self.admin_user)

    def test_membership_and_invitation_admin_pages_load(self):
        membership_response = self.client.get(reverse("admin:accounts_sitemembership_changelist"))
        invitation_response = self.client.get(reverse("admin:accounts_siteinvitation_changelist"))
        invitation_change_response = self.client.get(
            reverse("admin:accounts_siteinvitation_change", args=[self.invitation.pk])
        )

        self.assertEqual(membership_response.status_code, 200)
        self.assertEqual(invitation_response.status_code, 200)
        self.assertEqual(invitation_change_response.status_code, 200)
        self.assertContains(membership_response, self.member.email)
        self.assertContains(invitation_response, self.invitation.email)
        self.assertContains(invitation_change_response, self.invitation.team.name)

    def test_membership_admin_actions_activate_and_deactivate(self):
        changelist_url = reverse("admin:accounts_sitemembership_changelist")

        deactivate_response = self.client.post(
            changelist_url,
            {
                "action": "deactivate_memberships",
                "_selected_action": [str(self.membership.pk)],
            },
            follow=True,
        )
        self.membership.refresh_from_db()
        self.assertEqual(deactivate_response.status_code, 200)
        self.assertFalse(self.membership.is_active)
        self.assertIsNotNone(self.membership.deactivated_at)

        activate_response = self.client.post(
            changelist_url,
            {
                "action": "activate_memberships",
                "_selected_action": [str(self.membership.pk)],
            },
            follow=True,
        )
        self.membership.refresh_from_db()
        self.assertEqual(activate_response.status_code, 200)
        self.assertTrue(self.membership.is_active)
        self.assertIsNone(self.membership.deactivated_at)
        self.assertIsNotNone(self.membership.activated_at)
