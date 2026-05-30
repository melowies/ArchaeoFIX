from argparse import ArgumentParser
from io import StringIO

from django.core.management import call_command
from django.test import TestCase

from apps.accounts.models import SiteInvitation, SiteMembership
from apps.common.management.commands.import_raw_fragment_matches import (
    Command as ImportRawFragmentMatchesCommand,
    DEFAULT_AI_FINAL_TOP_K_PER_FRAGMENT,
    DEFAULT_AI_TOP_K_PER_FRAGMENT,
    DEFAULT_AI_TOP_MATCHES,
)
from apps.fieldwork.models import ExcavationSite, WorkUnitAssignment


class RawFragmentImportCommandConfigTests(TestCase):
    def test_defaults_keep_a_broader_ai_recommendation_pool(self):
        parser = ArgumentParser()
        ImportRawFragmentMatchesCommand().add_arguments(parser)

        options = parser.parse_args([])

        self.assertEqual(options.top_matches, DEFAULT_AI_TOP_MATCHES)
        self.assertEqual(options.top_k_per_fragment, DEFAULT_AI_TOP_K_PER_FRAGMENT)
        self.assertEqual(
            options.final_top_k_per_fragment,
            DEFAULT_AI_FINAL_TOP_K_PER_FRAGMENT,
        )


class SeedCommandIntegrationTests(TestCase):
    def test_seed_command_creates_lifecycle_invitation_and_membership_data(self):
        call_command("seed_initial_data", reset=True, stdout=StringIO())

        active_site = ExcavationSite.objects.get(site_code="GORDION-ACTIVE")
        statuses = set(ExcavationSite.objects.values_list("status", flat=True))

        self.assertEqual(active_site.status, ExcavationSite.Status.ACTIVE)
        self.assertEqual(active_site.created_by.email, "seed.supervisor@example.com")
        self.assertEqual(active_site.approved_by.email, "seed.admin@example.com")
        self.assertSetEqual(
            statuses,
            {
                ExcavationSite.Status.ACTIVE,
                ExcavationSite.Status.PENDING_APPROVAL,
                ExcavationSite.Status.EXPIRED,
            },
        )

        self.assertTrue(
            SiteInvitation.objects.filter(status=SiteInvitation.Status.PENDING).exists()
        )
        self.assertTrue(
            SiteInvitation.objects.filter(status=SiteInvitation.Status.ACCEPTED).exists()
        )

        membership = SiteMembership.objects.get(
            user__email="seed.expert.archaeologist@example.com",
            site__site_code="GORDION-ACTIVE",
        )
        self.assertEqual(membership.invited_by.email, "seed.supervisor@example.com")
        self.assertIsNotNone(membership.activated_at)

        self.assertEqual(
            WorkUnitAssignment.objects.filter(user__email="seed.supervisor@example.com").count(),
            3,
        )
        self.assertEqual(
            WorkUnitAssignment.objects.filter(
                user__email="seed.expert.archaeologist@example.com"
            ).count(),
            3,
        )
        self.assertEqual(
            WorkUnitAssignment.objects.filter(user__email="seed.field.staff@example.com").count(),
            2,
        )

    def test_seed_command_is_idempotent_after_initial_seed(self):
        call_command("seed_initial_data", reset=True, stdout=StringIO())
        baseline_counts = {
            "sites": ExcavationSite.objects.count(),
            "memberships": SiteMembership.objects.count(),
            "invitations": SiteInvitation.objects.count(),
            "assignments": WorkUnitAssignment.objects.count(),
        }

        call_command("seed_initial_data", stdout=StringIO())

        self.assertEqual(ExcavationSite.objects.count(), baseline_counts["sites"])
        self.assertEqual(SiteMembership.objects.count(), baseline_counts["memberships"])
        self.assertEqual(SiteInvitation.objects.count(), baseline_counts["invitations"])
        self.assertEqual(WorkUnitAssignment.objects.count(), baseline_counts["assignments"])
