from argparse import ArgumentParser
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory

from django.core.management import call_command
from django.test import TestCase, override_settings

from apps.accounts.models import SiteInvitation, SiteMembership
from apps.ceramics.models import CeramicFragment
from apps.common.management.commands.import_raw_fragment_matches import (
    Command as ImportRawFragmentMatchesCommand,
    DEFAULT_AI_FINAL_TOP_K_PER_FRAGMENT,
    DEFAULT_AI_TOP_K_PER_FRAGMENT,
    DEFAULT_AI_TOP_MATCHES,
)
from apps.fieldwork.models import ExcavationSite, QrTag, WorkUnit, WorkUnitAssignment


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

    def test_raw_import_uses_three_canonical_sites_without_ai_demo_names(self):
        with TemporaryDirectory() as raw_dir, TemporaryDirectory() as media_dir:
            raw_path = Path(raw_dir)
            for index in range(45):
                (raw_path / f"fragment-{index:02d}.jpg").write_bytes(
                    f"not-a-real-jpeg-but-good-enough-for-storage-{index}".encode()
                )

            with override_settings(MEDIA_ROOT=Path(media_dir)):
                call_command(
                    "import_raw_fragment_matches",
                    raw_dir=raw_dir,
                    skip_pipeline=True,
                    stdout=StringIO(),
                )

        expected_site_codes = {
            "GORDION-2026-NORTH",
            "CATALHOYUK-2026-EAST",
            "HATTUSA-2026-SURVEY",
        }
        self.assertSetEqual(
            set(ExcavationSite.objects.values_list("site_code", flat=True)),
            expected_site_codes,
        )
        self.assertFalse(
            ExcavationSite.objects.filter(name__icontains="AI Demo").exists()
        )
        self.assertFalse(
            ExcavationSite.objects.filter(site_code__startswith="AI-DEMO-").exists()
        )
        self.assertFalse(
            CeramicFragment.objects.filter(fragment_code__startswith="AI-DEMO-FR-").exists()
        )
        self.assertFalse(
            CeramicFragment.objects.filter(fragment_code__startswith="SAGALASSOS-FR-").exists()
        )
        self.assertGreaterEqual(WorkUnit.objects.count(), 18)
        for site_code in expected_site_codes:
            self.assertGreaterEqual(
                WorkUnit.objects.filter(site__site_code=site_code).count(),
                5,
            )
            self.assertEqual(
                WorkUnit.objects.filter(
                    site__site_code=site_code,
                    status=WorkUnit.Status.ACTIVE,
                ).count(),
                5,
            )
            self.assertGreaterEqual(
                WorkUnit.objects.filter(site__site_code=site_code)
                .exclude(status=WorkUnit.Status.ACTIVE)
                .count(),
                1,
            )
            self.assertTrue(
                CeramicFragment.objects.filter(site__site_code=site_code).exists()
            )
            self.assertEqual(
                CeramicFragment.objects.filter(site__site_code=site_code).count(),
                15,
            )
        for unit in WorkUnit.objects.all():
            self.assertTrue(
                QrTag.objects.filter(
                    site=unit.site,
                    target_type=QrTag.TargetType.UNIT,
                    work_unit=unit,
                    qr_value=unit.qr_value,
                    is_active=True,
                ).exists()
            )
        unit_qr_values = list(WorkUnit.objects.values_list("qr_value", flat=True))
        self.assertEqual(len(unit_qr_values), len(set(unit_qr_values)))
        for qr_value in unit_qr_values:
            self.assertRegex(qr_value, r"^qr:[a-z]+:[a-z0-9]+:[a-z]{12}$")
        qr_tag_values = list(QrTag.objects.values_list("qr_value", flat=True))
        self.assertEqual(len(qr_tag_values), len(set(qr_tag_values)))
        self.assertEqual(CeramicFragment.objects.count(), 45)
        self.assertFalse(
            CeramicFragment.objects.filter(fragment_code__startswith="AI-DEMO-FR-").exists()
        )
        self.assertEqual(
            CeramicFragment.objects.filter(fragment_code__startswith="GORDION-RAW-FR-").count(),
            15,
        )
        self.assertEqual(
            CeramicFragment.objects.filter(fragment_code__startswith="CATALHOYUK-RAW-FR-").count(),
            15,
        )
        self.assertEqual(
            CeramicFragment.objects.filter(fragment_code__startswith="HATTUSA-RAW-FR-").count(),
            15,
        )


class SeedCommandIntegrationTests(TestCase):
    def test_seed_command_creates_lifecycle_invitation_and_membership_data(self):
        call_command(
            "seed_initial_data",
            reset=True,
            confirm_destructive_reset=True,
            stdout=StringIO(),
        )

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
        call_command(
            "seed_initial_data",
            reset=True,
            confirm_destructive_reset=True,
            stdout=StringIO(),
        )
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
