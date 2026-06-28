from datetime import timedelta
import tempfile
from pathlib import Path

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase, override_settings
from django.utils import timezone

from apps.accounts.models import User
from apps.ceramics.models import CeramicFragment, FragmentImage
from apps.fieldwork.models import ExcavationSite, FindSpot, Team, WorkUnit

from .models import AIMatchCandidate
from .services import persist_edge_contact_matches


class EdgeContactCandidatePersistenceTests(TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp_dir.cleanup)
        self.media_root = Path(self.temp_dir.name) / "media"
        self.ai_root = Path(self.temp_dir.name) / "ai"
        self.overlay_path = self.ai_root / "outputs" / "matches" / "preview.png"
        self.overlay_path.parent.mkdir(parents=True)
        self.overlay_path.write_bytes(b"fake-png-bytes")

        self.user = User.objects.create_user(
            email="matching@example.com",
            password="testpass123",
            full_name="Matching User",
        )
        today = timezone.localdate()
        self.site = ExcavationSite.objects.create(
            site_code="MATCH-SITE",
            name="Matching Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="MATCH-001",
            permit_start_date=today - timedelta(days=1),
            permit_end_date=today + timedelta(days=120),
            created_by=self.user,
            approved_by=self.user,
            approved_at=timezone.now(),
        )
        self.team = Team.objects.create(site=self.site, name="Matching Team")
        self.unit = WorkUnit.objects.create(
            site=self.site,
            team=self.team,
            unit_code="MATCH-A1-CTX001",
            title="Matching Unit",
            sector="A",
            trench="1",
            layer="L1",
            context_code="CTX001",
            qr_value="qr:match:a1",
            status=WorkUnit.Status.ACTIVE,
        )
        self.find_spot = FindSpot.objects.create(
            site=self.site,
            work_unit=self.unit,
            spot_code="FS1",
            title="Find Spot",
            input_method=FindSpot.InputMethod.MANUAL,
        )
        self.source = self._fragment("MATCH-FR-001", CeramicFragment.Status.PENDING_REVIEW)
        self.candidate = self._fragment("MATCH-FR-002", CeramicFragment.Status.FINALIZED)

    def _fragment(self, code, fragment_status):
        fragment = CeramicFragment.objects.create(
            fragment_code=code,
            title=code,
            description="",
            material="Ceramic",
            color="Buff",
            condition_note="",
            fragment_part=CeramicFragment.Part.BODY,
            field_note="Field note",
            status=fragment_status,
            site=self.site,
            work_unit=self.unit,
            find_spot=self.find_spot,
            created_by=self.user,
        )
        FragmentImage.objects.create(
            fragment=fragment,
            file_path=SimpleUploadedFile(f"{code}.jpg", b"image", content_type="image/jpeg"),
            caption=code,
            is_primary=True,
            image_order=0,
            uploaded_by=self.user,
        )
        return fragment

    def test_edge_contact_payload_creates_candidates_scores_and_preview(self):
        with override_settings(MEDIA_ROOT=str(self.media_root)):
            payload = {
                "schema_version": "1.0",
                "task": "fragment_edge_contact_matching",
                "matches": [
                    {
                        "match_id": "match_0001",
                        "fragment_a_id": "fragment_a",
                        "fragment_b_id": "fragment_b",
                        "edge_candidate_a_id": "outer_arc_001",
                        "edge_candidate_b_id": "outer_arc_002",
                        "match_score": 0.8123,
                        "contact_length_ratio": 0.94,
                        "confidence": 0.81,
                        "edge_gap_mean_px": 2.6,
                        "edge_gap_max_px": 5.0,
                        "edge_gap_std_px": 0.8,
                        "mask_overlap_ratio": 0.003,
                        "mask_overlap_penalty": 0.004,
                        "rotation_angle_degrees": 12.5,
                        "translation_offset_px": {"x": 8.0, "y": -2.0},
                        "joined_edge_length_px": 220.0,
                        "status": "probable_match",
                        "join_samples": [{"gap_px": 1.2}],
                        "score_components": {"geometry_score": 0.77},
                        "outputs": {"overlay": str(self.overlay_path)},
                    }
                ],
            }

            persist_edge_contact_matches(
                payload=payload,
                fragments_by_part_id={
                    "fragment_a": self.source,
                    "fragment_b": self.candidate,
                },
                ai_root=self.ai_root,
            )

            self.assertEqual(AIMatchCandidate.objects.count(), 2)
            candidate = AIMatchCandidate.objects.get(
                source_fragment=self.source,
                candidate_fragment=self.candidate,
            )
            self.assertEqual(float(candidate.score), 0.8123)
            self.assertEqual(float(candidate.merge_score), 0.94)
            self.assertEqual(float(candidate.confidence), 0.81)
            self.assertEqual(float(candidate.reconstruction_score), 0.77)
            self.assertEqual(candidate.pipeline_status, "probable_match")
            self.assertEqual(
                candidate.pipeline_payload["matched_edge_ids"]["source"],
                "outer_arc_001",
            )
            self.assertEqual(candidate.pipeline_payload["transform"]["offset_px"]["x"], 8.0)
            self.assertEqual(candidate.pipeline_payload["join_samples"][0]["gap_px"], 1.2)
            self.assertIn("full_match_preview", candidate.pipeline_payload["preview_images"])
            self.assertIn("zoom_join_preview", candidate.pipeline_payload["preview_images"])
            self.assertTrue(candidate.reconstruction_preview.name)
            self.assertTrue(candidate.reconstruction_preview.storage.exists(candidate.reconstruction_preview.name))
            self.source.refresh_from_db()
            self.assertEqual(self.source.status, CeramicFragment.Status.AI_SUGGESTED)
