import uuid
from datetime import date, timedelta

from django.core.exceptions import ValidationError
from django.db import IntegrityError, transaction
from django.test import TestCase
from django.utils import timezone

from apps.fieldwork.models import ExcavationSite, Team

from .models import Role, SiteInvitation, SiteMembership, User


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
