from datetime import timedelta

from django.urls import reverse
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from apps.accounts.models import Role, SiteMembership, User
from apps.ceramics.models import (
    BrokenEdgeCandidate,
    CeramicFragment,
    FragmentActivity,
    FragmentImage,
)
from apps.fieldwork.models import ContextLocus, ExcavationSite, FindSpot, Team, WorkUnit
from apps.matching.models import (
    AIMatchCandidate,
    ExpertReview,
    ExpertReviewDecisionHistory,
)


class ExpertApiTests(APITestCase):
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
            email="expert.supervisor@example.com",
            password="testpass123",
            full_name="Expert Supervisor",
        )
        cls.expert = User.objects.create_user(
            email="expert.workflow@example.com",
            password="testpass123",
            full_name="Expert Workflow",
        )
        cls.field_staff = User.objects.create_user(
            email="expert.field@example.com",
            password="testpass123",
            full_name="Expert Field Staff",
        )

        today = timezone.localdate()
        cls.active_site = ExcavationSite.objects.create(
            site_code="EXPERT-ACTIVE",
            name="Expert Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-EXP-001",
            permit_start_date=today - timedelta(days=20),
            permit_end_date=today + timedelta(days=120),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=timezone.now(),
        )
        cls.secondary_site = ExcavationSite.objects.create(
            site_code="EXPERT-SECONDARY",
            name="Expert Secondary Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-EXP-002",
            permit_start_date=today - timedelta(days=10),
            permit_end_date=today + timedelta(days=100),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=timezone.now(),
        )

        cls.team = Team.objects.create(
            site=cls.active_site,
            name="Expert Review Team",
            description="Team for expert API tests.",
        )
        cls.secondary_team = Team.objects.create(
            site=cls.secondary_site,
            name="Secondary Team",
            description="Secondary team for membership switching.",
        )

        cls.expert_membership = SiteMembership.objects.create(
            user=cls.expert,
            site=cls.active_site,
            role=cls.role_expert,
            is_active=True,
            activated_at=timezone.now(),
        )
        cls.expert_field_membership = SiteMembership.objects.create(
            user=cls.expert,
            site=cls.secondary_site,
            role=cls.role_field_staff,
            is_active=True,
            activated_at=timezone.now() - timedelta(hours=1),
        )
        cls.field_membership = SiteMembership.objects.create(
            user=cls.field_staff,
            site=cls.active_site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            activated_at=timezone.now(),
        )
        cls.supervisor_membership = SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.active_site,
            role=cls.role_supervisor,
            is_active=True,
            activated_at=timezone.now(),
        )

        cls.expert.active_membership = cls.expert_membership
        cls.expert.save(update_fields=("active_membership", "updated_at"))

        cls.unit = WorkUnit.objects.create(
            site=cls.active_site,
            team=cls.team,
            unit_code="EXP-A1-CTX101",
            title="Expert Review Unit",
            sector="North",
            trench="A1",
            layer="L2",
            context_code="CTX-101",
            qr_value="qr:expert:a1:ctx101",
            description="Expert comparison area.",
            status=WorkUnit.Status.IN_REVIEW,
        )
        cls.secondary_unit = WorkUnit.objects.create(
            site=cls.secondary_site,
            team=cls.secondary_team,
            unit_code="EXP-B1-CTX201",
            title="Secondary Archive Unit",
            sector="West",
            trench="B1",
            layer="L1",
            context_code="CTX-201",
            qr_value="qr:expert:b1:ctx201",
            description="Secondary archive area.",
            status=WorkUnit.Status.ACTIVE,
        )
        cls.cross_unit = WorkUnit.objects.create(
            site=cls.active_site,
            team=cls.team,
            unit_code="EXP-A2-CTX102",
            title="Same Site Archive Unit",
            sector="North",
            trench="A2",
            layer="L3",
            context_code="CTX-102",
            qr_value="qr:expert:a2:ctx102",
            description="Same-site archive unit for manual browsing.",
            status=WorkUnit.Status.ACTIVE,
        )
        cls.context = ContextLocus.objects.create(
            site=cls.active_site,
            work_unit=cls.unit,
            code="CTX-101-L1",
            title="Expert Context",
        )
        cls.find_spot = FindSpot.objects.create(
            site=cls.active_site,
            work_unit=cls.unit,
            context_locus=cls.context,
            spot_code="EXP-FS-1",
            title="Expert Spot",
            operational_note="Primary expert comparison spot.",
            input_method=FindSpot.InputMethod.MANUAL,
            manual_description="Expert find spot",
            sector=cls.unit.sector,
            trench=cls.unit.trench,
            layer=cls.unit.layer,
        )

        cls.source_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-001",
            title="Source review fragment",
            description="Primary fragment waiting for expert comparison.",
            material="Ceramic",
            color="Buff",
            condition_note="Stable edge break",
            fragment_part=CeramicFragment.Part.RIM,
            field_note="Band spacing suggests an archive join.",
            status=CeramicFragment.Status.AI_SUGGESTED,
            site=cls.active_site,
            work_unit=cls.unit,
            find_spot=cls.find_spot,
            created_by=cls.field_staff,
            current_reviewer=cls.expert,
            submitted_for_review_at=timezone.now() - timedelta(days=1),
        )
        cls.ai_candidate_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-002",
            title="AI candidate fragment",
            description="Archive candidate surfaced by AI.",
            material="Ceramic",
            color="Buff",
            condition_note="Comparative rim profile",
            fragment_part=CeramicFragment.Part.RIM,
            field_note="Archive note for AI candidate.",
            status=CeramicFragment.Status.FINALIZED,
            site=cls.active_site,
            work_unit=cls.unit,
            find_spot=cls.find_spot,
            created_by=cls.field_staff,
        )
        cls.manual_candidate_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-003",
            title="Manual archive fragment",
            description="Archive candidate surfaced manually.",
            material="Ceramic",
            color="Buff",
            condition_note="Comparable surface treatment",
            fragment_part=CeramicFragment.Part.RIM,
            field_note="Manual archive search result.",
            status=CeramicFragment.Status.FINALIZED,
            site=cls.active_site,
            work_unit=cls.cross_unit,
            created_by=cls.expert,
        )
        cls.no_image_archive_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-008",
            title="No image archive fragment",
            description="Archive candidate without imagery should not be suggested.",
            material="Ceramic",
            color="Buff",
            condition_note="No image attached",
            fragment_part=CeramicFragment.Part.HANDLE,
            field_note="This record is incomplete for visual comparison.",
            status=CeramicFragment.Status.FINALIZED,
            site=cls.active_site,
            work_unit=cls.cross_unit,
            created_by=cls.expert,
        )
        cls.placeholder_archive_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-009",
            title="Placeholder archive fragment",
            description="Seed placeholder imagery should not be suggested.",
            material="Ceramic",
            color="Buff",
            condition_note="Placeholder image",
            fragment_part=CeramicFragment.Part.HANDLE,
            field_note="This record uses a generated demo placeholder image.",
            status=CeramicFragment.Status.FINALIZED,
            site=cls.active_site,
            work_unit=cls.cross_unit,
            created_by=cls.expert,
        )
        cls.reviewed_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-004",
            title="Reviewed fragment",
            description="Fragment with an existing expert review.",
            material="Ceramic",
            color="Red slip",
            condition_note="Requires more context",
            fragment_part=CeramicFragment.Part.BODY,
            field_note="Need more edge photography.",
            status=CeramicFragment.Status.UNDER_REVIEW,
            site=cls.active_site,
            work_unit=cls.unit,
            find_spot=cls.find_spot,
            created_by=cls.field_staff,
            current_reviewer=cls.expert,
            submitted_for_review_at=timezone.now() - timedelta(days=2),
        )
        cls.reviewed_candidate_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-005",
            title="Reviewed candidate",
            description="Candidate already reviewed by expert.",
            material="Ceramic",
            color="Brown",
            condition_note="Context mismatch",
            fragment_part=CeramicFragment.Part.BODY,
            field_note="Rejected due to context mismatch.",
            status=CeramicFragment.Status.FINALIZED,
            site=cls.active_site,
            work_unit=cls.unit,
            find_spot=cls.find_spot,
            created_by=cls.field_staff,
        )

        for fragment, name in (
            (cls.source_fragment, "source.jpg"),
            (cls.ai_candidate_fragment, "ai.jpg"),
            (cls.manual_candidate_fragment, "manual.jpg"),
            (cls.reviewed_fragment, "reviewed.jpg"),
            (cls.reviewed_candidate_fragment, "reviewed-candidate.jpg"),
        ):
            FragmentImage.objects.create(
                fragment=fragment,
                file_path=f"demo/{name}",
                caption=name,
                is_primary=True,
                image_order=0,
                uploaded_by=cls.field_staff,
            )
        FragmentImage.objects.create(
            fragment=cls.placeholder_archive_fragment,
            file_path="demo/fragments/placeholder-archive.jpg",
            caption="placeholder",
            is_primary=True,
            image_order=0,
            uploaded_by=cls.field_staff,
        )

        cls.ai_candidate = AIMatchCandidate.objects.create(
            source_fragment=cls.source_fragment,
            candidate_fragment=cls.ai_candidate_fragment,
            score=0.91,
            merge_score=0.86,
            confidence=0.93,
            reconstruction_score=0.88,
            suggestion_source=AIMatchCandidate.SuggestionSource.AI,
            rank_order=1,
            reason="Rim arc and material align strongly.",
            pipeline_status="probable_match",
            pipeline_version="fragment_edge_matching:1.0",
            pipeline_payload={
                "match_id": "match_0001",
                "contact_length_ratio": 0.86,
                "edge_gap_mean_px": 2.4,
                "edge_gap_p90_px": 3.1,
                "edge_gap_max_px": 4.8,
                "edge_gap_std_px": 0.7,
                "mask_overlap_ratio": 0.004,
                "mask_overlap_penalty": 0.006,
                "rotation_angle_degrees": 174.2,
                "translation_offset_px": {"x": 18.0, "y": -4.0},
                "matched_edge_ids": {
                    "source": "outer_arc_005",
                    "candidate": "outer_arc_004",
                },
                "join_samples": [
                    {
                        "source_index": 1,
                        "candidate_index": 2,
                        "source_xy": [10.0, 20.0],
                        "candidate_xy": [10.8, 20.4],
                        "gap_px": 0.9,
                    }
                ],
                "preview_images": {
                    "full_match_preview": "demo/match-preview.png",
                    "zoom_join_preview": "demo/match-preview.png",
                },
                "score_components": {"geometry_score": 0.88},
                "review_flags": [],
            },
            reconstruction_preview="demo/match-preview.png",
            generated_at=timezone.now() - timedelta(hours=5),
        )
        cls.manual_candidate = AIMatchCandidate.objects.create(
            source_fragment=cls.source_fragment,
            candidate_fragment=cls.manual_candidate_fragment,
            score=0.78,
            suggestion_source=AIMatchCandidate.SuggestionSource.EXPERT,
            surfaced_by=cls.expert,
            rank_order=2,
            reason="Expert surfaced this archive fragment during manual search.",
            generated_at=timezone.now() - timedelta(hours=3),
        )
        cls.reviewed_candidate = AIMatchCandidate.objects.create(
            source_fragment=cls.reviewed_fragment,
            candidate_fragment=cls.reviewed_candidate_fragment,
            score=0.67,
            suggestion_source=AIMatchCandidate.SuggestionSource.AI,
            rank_order=1,
            reason="The context requires manual verification.",
            generated_at=timezone.now() - timedelta(days=1),
        )
        cls.review = ExpertReview.objects.create(
            candidate=cls.reviewed_candidate,
            expert_user=cls.expert,
            decision=ExpertReview.Decision.NEEDS_REVIEW,
            note="Request more trench photos before final acceptance.",
            reviewed_at=timezone.now() - timedelta(hours=2),
        )
        cls.broken_edge_candidate = BrokenEdgeCandidate.objects.create(
            fragment=cls.source_fragment,
            candidate_code="EXP-FR-001_BE001",
            local_id="BE001",
            start_contour_index=12,
            end_contour_index=48,
            contour_points=[[10, 20], [18, 24], [31, 29]],
            simplified_points=[[10, 20], [31, 29]],
            metrics={"length_px": 42.5, "straightness": 0.81},
            score_components={"jagged_fracture_score": 0.84},
            score=0.84,
            proposal_family=BrokenEdgeCandidate.ProposalFamily.JAGGED,
            proposal_source="scored_contour_window",
        )

        FragmentActivity.objects.create(
            fragment=cls.source_fragment,
            site=cls.active_site,
            actor=cls.field_staff,
            action=FragmentActivity.Action.SUBMITTED_FOR_REVIEW,
            description="EXP-FR-001 submitted for review.",
        )
        FragmentActivity.objects.create(
            fragment=cls.source_fragment,
            site=cls.active_site,
            actor=cls.field_staff,
            action=FragmentActivity.Action.PHOTO_ADDED,
            description="Added a new profile photo to EXP-FR-001.",
        )

    def setUp(self):
        self.client.force_authenticate(user=self.expert)

    def test_expert_dashboard_and_queue_return_active_site_context(self):
        dashboard_response = self.client.get(reverse("expert-dashboard"))
        self.assertEqual(dashboard_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            dashboard_response.data["current_role"],
            Role.Name.EXPERT_ARCHAEOLOGIST,
        )
        self.assertIsNotNone(dashboard_response.data["lead_case"])

        queue_response = self.client.get(reverse("expert-queue"))
        self.assertEqual(queue_response.status_code, status.HTTP_200_OK)
        codes = [record["code"] for record in queue_response.data["records"]]
        self.assertIn(self.source_fragment.fragment_code, codes)
        self.assertIn(self.reviewed_fragment.fragment_code, codes)

    def test_dashboard_prefers_newest_high_priority_case_as_lead_case(self):
        newest_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-099",
            title="Newest urgent fragment",
            description="Freshest urgent queue record.",
            material="Ceramic",
            color="Buff",
            condition_note="Freshly surfaced",
            fragment_part=CeramicFragment.Part.RIM,
            field_note="Newest queue item for lead case ordering.",
            status=CeramicFragment.Status.AI_SUGGESTED,
            site=self.active_site,
            work_unit=self.unit,
            find_spot=self.find_spot,
            created_by=self.field_staff,
            current_reviewer=self.expert,
            submitted_for_review_at=timezone.now(),
        )
        newest_candidate_fragment = CeramicFragment.objects.create(
            fragment_code="EXP-FR-100",
            title="Newest candidate fragment",
            description="Archive candidate for newest urgent fragment.",
            material="Ceramic",
            color="Buff",
            condition_note="Good profile alignment",
            fragment_part=CeramicFragment.Part.RIM,
            field_note="Newest archive comparison.",
            status=CeramicFragment.Status.FINALIZED,
            site=self.active_site,
            work_unit=self.unit,
            find_spot=self.find_spot,
            created_by=self.field_staff,
        )
        AIMatchCandidate.objects.create(
            source_fragment=newest_fragment,
            candidate_fragment=newest_candidate_fragment,
            score=0.96,
            suggestion_source=AIMatchCandidate.SuggestionSource.AI,
            rank_order=1,
            reason="Newest urgent fragment should sort ahead of older urgent items.",
            generated_at=timezone.now(),
        )
        CeramicFragment.objects.filter(pk=self.source_fragment.pk).update(
            updated_at=timezone.now() - timedelta(days=2)
        )
        CeramicFragment.objects.filter(pk=newest_fragment.pk).update(
            updated_at=timezone.now()
        )

        response = self.client.get(reverse("expert-dashboard"))

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            response.data["lead_case"]["code"],
            newest_fragment.fragment_code,
        )

    def test_queue_and_dashboard_prioritize_highest_ai_suggestion_count(self):
        AIMatchCandidate.objects.create(
            source_fragment=self.reviewed_fragment,
            candidate_fragment=self.manual_candidate_fragment,
            score=0.62,
            suggestion_source=AIMatchCandidate.SuggestionSource.AI,
            rank_order=2,
            reason="Extra AI candidate should make this case sort first.",
            generated_at=timezone.now(),
        )
        CeramicFragment.objects.filter(pk=self.source_fragment.pk).update(
            updated_at=timezone.now()
        )
        CeramicFragment.objects.filter(pk=self.reviewed_fragment.pk).update(
            updated_at=timezone.now() - timedelta(days=3)
        )

        queue_response = self.client.get(reverse("expert-queue"))

        self.assertEqual(queue_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            queue_response.data["records"][0]["code"],
            self.reviewed_fragment.fragment_code,
        )
        self.assertEqual(queue_response.data["records"][0]["ai_suggestion_count"], 2)

        dashboard_response = self.client.get(reverse("expert-dashboard"))

        self.assertEqual(dashboard_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            dashboard_response.data["lead_case"]["code"],
            self.reviewed_fragment.fragment_code,
        )

    def test_case_review_match_explorer_and_comparison_use_real_data(self):
        case_response = self.client.get(
            reverse("expert-case-review", args=[self.source_fragment.id])
        )
        self.assertEqual(case_response.status_code, status.HTTP_200_OK)
        self.assertEqual(case_response.data["fragment"]["code"], self.source_fragment.fragment_code)
        self.assertEqual(case_response.data["case_summary"]["ai_suggestion_count"], 1)
        self.assertEqual(case_response.data["fragment"]["images"][0]["caption"], "source.jpg")
        self.assertEqual(case_response.data["case_summary"]["top_merge_percent"], 86.0)
        self.assertEqual(
            case_response.data["broken_edges"]["summary"]["candidate_count"],
            1,
        )
        self.assertEqual(
            case_response.data["broken_edges"]["candidates"][0]["candidate_code"],
            self.broken_edge_candidate.candidate_code,
        )

        explorer_response = self.client.get(
            reverse("expert-match-explorer", args=[self.source_fragment.id]),
            {
                "mode": "manual",
                "search": self.manual_candidate_fragment.fragment_code,
            },
        )
        self.assertEqual(explorer_response.status_code, status.HTTP_200_OK)
        self.assertGreaterEqual(len(explorer_response.data["manual_results"]), 1)
        self.assertEqual(
            explorer_response.data["manual_results"][0]["fragment"]["code"],
            self.manual_candidate_fragment.fragment_code,
        )
        self.assertEqual(
            explorer_response.data["manual_results"][0]["source"],
            "MANUAL_RESULT",
        )
        self.assertIsNone(
            explorer_response.data["manual_results"][0]["candidate_id"]
        )

        sitewide_response = self.client.get(
            reverse("expert-match-explorer", args=[self.source_fragment.id]),
            {"mode": "manual"},
        )
        self.assertEqual(sitewide_response.status_code, status.HTTP_200_OK)
        sitewide_results = sitewide_response.data["manual_results"]
        sitewide_codes = [item["fragment"]["code"] for item in sitewide_results]
        self.assertIn(
            self.manual_candidate_fragment.fragment_code,
            sitewide_codes,
        )
        self.assertNotIn(self.no_image_archive_fragment.fragment_code, sitewide_codes)
        self.assertNotIn(self.placeholder_archive_fragment.fragment_code, sitewide_codes)
        self.assertNotIn(self.reviewed_fragment.fragment_code, sitewide_codes)
        self.assertNotIn(self.source_fragment.fragment_code, sitewide_codes)
        self.assertTrue(
            all(
                item["fragment"]["site"]["id"] == self.active_site.id
                for item in sitewide_results
            )
        )

        fragment_part_response = self.client.get(
            reverse("expert-match-explorer", args=[self.source_fragment.id]),
            {"mode": "manual", "search": "RIM"},
        )
        self.assertEqual(fragment_part_response.status_code, status.HTTP_200_OK)
        fragment_part_codes = [
            item["fragment"]["code"]
            for item in fragment_part_response.data["manual_results"]
        ]
        self.assertIn(
            self.manual_candidate_fragment.fragment_code,
            fragment_part_codes,
        )

        no_image_response = self.client.get(
            reverse("expert-match-explorer", args=[self.source_fragment.id]),
            {
                "mode": "manual",
                "search": self.no_image_archive_fragment.fragment_code,
            },
        )
        self.assertEqual(no_image_response.status_code, status.HTTP_200_OK)
        self.assertEqual(no_image_response.data["manual_results"], [])

        placeholder_response = self.client.get(
            reverse("expert-match-explorer", args=[self.source_fragment.id]),
            {
                "mode": "manual",
                "search": self.placeholder_archive_fragment.fragment_code,
            },
        )
        self.assertEqual(placeholder_response.status_code, status.HTTP_200_OK)
        self.assertEqual(placeholder_response.data["manual_results"], [])

        comparison_response = self.client.get(
            reverse("expert-comparison", args=[self.source_fragment.id]),
            {"candidate_id": self.ai_candidate.id},
        )
        self.assertEqual(comparison_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            comparison_response.data["candidate"]["fragment"]["code"],
            self.ai_candidate_fragment.fragment_code,
        )
        self.assertEqual(
            comparison_response.data["candidate"]["pipeline_status"],
            "probable_match",
        )
        self.assertEqual(comparison_response.data["candidate"]["merge_score_percent"], 86.0)
        self.assertEqual(
            comparison_response.data["comparison"]["pipeline_metrics"]["match_id"],
            "match_0001",
        )
        pipeline_metrics = comparison_response.data["candidate"]["pipeline_metrics"]
        self.assertEqual(pipeline_metrics["contact_ratio"], 0.86)
        self.assertEqual(pipeline_metrics["mask_overlap_ratio"], 0.004)
        self.assertEqual(
            pipeline_metrics["matched_edge_ids"]["source"],
            "outer_arc_005",
        )
        self.assertEqual(pipeline_metrics["transform"]["offset_px"]["x"], 18.0)
        self.assertEqual(pipeline_metrics["join_samples"][0]["gap_px"], 0.9)
        self.assertIn("zoom_join_preview", pipeline_metrics["preview_images"])
        self.assertTrue(
            comparison_response.data["candidate"]["reconstruction_preview_url"].endswith(
                "demo/match-preview.png"
            )
        )

    def test_comparison_and_manual_search_treat_missing_attributes_as_manual_checks(self):
        blank_source = CeramicFragment.objects.create(
            fragment_code="EXP-FR-006",
            title="Field-created blank source",
            description="",
            material="",
            color="",
            condition_note="",
            fragment_part="",
            field_note="Field note without expert classification.",
            status=CeramicFragment.Status.PENDING_REVIEW,
            site=self.active_site,
            work_unit=self.unit,
            find_spot=self.find_spot,
            created_by=self.field_staff,
            current_reviewer=self.expert,
            submitted_for_review_at=timezone.now() - timedelta(hours=6),
        )
        blank_candidate = CeramicFragment.objects.create(
            fragment_code="EXP-FR-007",
            title="Blank archive candidate",
            description="",
            material="",
            color="",
            condition_note="",
            fragment_part="",
            field_note="Archive note without expert classification.",
            status=CeramicFragment.Status.FINALIZED,
            site=self.active_site,
            work_unit=self.cross_unit,
            created_by=self.expert,
        )
        for fragment, name in (
            (blank_source, "blank-source.jpg"),
            (blank_candidate, "blank-candidate.jpg"),
        ):
            FragmentImage.objects.create(
                fragment=fragment,
                file_path=f"demo/{name}",
                caption=name,
                is_primary=True,
                image_order=0,
                uploaded_by=self.field_staff,
            )

        explorer_response = self.client.get(
            reverse("expert-match-explorer", args=[blank_source.id]),
            {"mode": "manual", "search": blank_candidate.fragment_code},
        )
        self.assertEqual(explorer_response.status_code, status.HTTP_200_OK)
        material_indicator = next(
            item
            for item in explorer_response.data["manual_results"][0]["fit_indicators"]
            if item["label"] == "Material alignment"
        )
        self.assertEqual(material_indicator["state"], "CHECK_MANUALLY")

        comparison_response = self.client.get(
            reverse("expert-comparison", args=[blank_source.id]),
            {"candidate_fragment_id": blank_candidate.id},
        )
        self.assertEqual(comparison_response.status_code, status.HTTP_200_OK)
        material_row = next(
            item
            for item in comparison_response.data["comparison"]["attribute_matrix"]
            if item["label"] == "Material"
        )
        self.assertEqual(material_row["alignment"], "CHECK_MANUALLY")
        self.assertIn(
            "incomplete",
            comparison_response.data["comparison"]["caution"].lower(),
        )

    def test_decision_endpoint_reviews_ai_candidate_and_updates_fragment_status(self):
        response = self.client.post(
            reverse("expert-decision", args=[self.source_fragment.id]),
            {
                "candidate_id": self.ai_candidate.id,
                "decision": "ACCEPT",
                "note": "Context and material align strongly.",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.source_fragment.refresh_from_db()
        self.ai_candidate_fragment.refresh_from_db()
        self.ai_candidate.refresh_from_db()
        self.assertEqual(self.source_fragment.status, CeramicFragment.Status.MATCHED)
        self.assertEqual(
            self.ai_candidate_fragment.status,
            CeramicFragment.Status.MATCHED,
        )
        self.assertEqual(
            response.data["decision"]["decision"],
            ExpertReview.Decision.APPROVED,
        )
        self.assertEqual(
            self.ai_candidate.suggestion_status,
            AIMatchCandidate.SuggestionStatus.REVIEWED,
        )

    def test_accepting_match_reload_queue_and_matched_filter(self):
        response = self.client.post(
            reverse("expert-decision", args=[self.source_fragment.id]),
            {
                "candidate_id": self.ai_candidate.id,
                "decision": "ACCEPT",
                "note": "Accept and clear this case from the active queue.",
            },
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_200_OK)

        active_queue_response = self.client.get(reverse("expert-queue"))
        self.assertEqual(active_queue_response.status_code, status.HTTP_200_OK)
        active_codes = [
            record["code"] for record in active_queue_response.data["records"]
        ]
        self.assertNotIn(self.source_fragment.fragment_code, active_codes)
        self.assertNotIn(self.ai_candidate_fragment.fragment_code, active_codes)
        self.assertIn(self.reviewed_fragment.fragment_code, active_codes)

        matched_response = self.client.get(
            reverse("expert-queue"),
            {"status": "Matched"},
        )
        self.assertEqual(matched_response.status_code, status.HTTP_200_OK)
        matched_records = matched_response.data["records"]
        matched_codes = [record["code"] for record in matched_records]
        self.assertIn(self.source_fragment.fragment_code, matched_codes)
        self.assertIn(self.ai_candidate_fragment.fragment_code, matched_codes)
        self.assertTrue(
            all(record["queue_state"] == "matched" for record in matched_records)
        )

        uppercase_response = self.client.get(
            reverse("expert-queue"),
            {"status": "MATCHED"},
        )
        self.assertEqual(uppercase_response.status_code, status.HTTP_200_OK)

    def test_accept_decision_reload_case_review_renders_accepted_state(self):
        response = self.client.post(
            reverse("expert-decision", args=[self.source_fragment.id]),
            {
                "candidate_id": self.ai_candidate.id,
                "decision": "ACCEPT",
                "note": "Profile and fabric align; merge accepted.",
            },
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["decision_status"], "accepted")
        self.assertIsNotNone(response.data["match_result"])
        self.assertEqual(
            response.data["accepted_candidate"]["fragment"]["code"],
            self.ai_candidate_fragment.fragment_code,
        )

        case_response = self.client.get(
            reverse("expert-case-review", args=[self.source_fragment.id])
        )
        self.assertEqual(case_response.status_code, status.HTTP_200_OK)
        self.assertEqual(case_response.data["decision_status"], "accepted")
        self.assertEqual(
            case_response.data["case_summary"]["decision_status"],
            "accepted",
        )
        self.assertEqual(
            case_response.data["accepted_candidate"]["fragment"]["code"],
            self.ai_candidate_fragment.fragment_code,
        )
        self.assertIsNone(case_response.data["rejected_candidate"])
        self.assertEqual(
            case_response.data["decision_note"],
            "Profile and fabric align; merge accepted.",
        )
        self.assertEqual(
            case_response.data["decided_by"]["email"],
            self.expert.email,
        )
        self.assertEqual(
            case_response.data["accepted_candidate"]["confidence_percent"],
            93.0,
        )
        self.assertEqual(
            case_response.data["accepted_candidate"]["reconstruction_score_percent"],
            88.0,
        )
        self.assertEqual(len(case_response.data["decision_history"]), 1)
        self.assertEqual(
            ExpertReviewDecisionHistory.objects.filter(
                candidate=self.ai_candidate
            ).count(),
            1,
        )

    def test_reject_decision_reload_case_review_renders_rejected_state_and_filter(self):
        response = self.client.post(
            reverse("expert-decision", args=[self.source_fragment.id]),
            {
                "candidate_id": self.ai_candidate.id,
                "decision": "REJECT",
                "note": "Rim profile diverges after close comparison.",
            },
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["decision_status"], "rejected")
        self.assertIsNone(response.data["accepted_candidate"])
        self.assertEqual(
            response.data["review_result"]["message"],
            "AI suggested this candidate, but the expert rejected the match.",
        )

        case_response = self.client.get(
            reverse("expert-case-review", args=[self.source_fragment.id])
        )
        self.assertEqual(case_response.status_code, status.HTTP_200_OK)
        self.assertEqual(case_response.data["decision_status"], "rejected")
        self.assertEqual(case_response.data["case_summary"]["queue_state"], "rejected")
        self.assertEqual(
            case_response.data["rejected_candidate"]["fragment"]["code"],
            self.ai_candidate_fragment.fragment_code,
        )
        self.assertEqual(
            case_response.data["rejected_candidate"]["similarity_percent"],
            91.0,
        )
        self.assertIn(
            "expert rejected",
            case_response.data["review_result"]["message"],
        )

        rejected_response = self.client.get(
            reverse("expert-queue"),
            {"status": "Rejected"},
        )
        self.assertEqual(rejected_response.status_code, status.HTTP_200_OK)
        self.assertIn(
            self.source_fragment.fragment_code,
            [record["code"] for record in rejected_response.data["records"]],
        )
        self.assertTrue(
            all(
                record["queue_state"] == "rejected"
                for record in rejected_response.data["records"]
            )
        )

    def test_needs_more_review_reload_case_review_filter_and_history(self):
        first_response = self.client.post(
            reverse("expert-decision", args=[self.source_fragment.id]),
            {
                "candidate_id": self.ai_candidate.id,
                "decision": "REJECT",
                "note": "Initial close look raised doubts.",
            },
            format="json",
        )
        self.assertEqual(first_response.status_code, status.HTTP_200_OK)

        response = self.client.post(
            reverse("expert-decision", args=[self.source_fragment.id]),
            {
                "candidate_id": self.ai_candidate.id,
                "decision": "NEEDS_MORE_REVIEW",
                "note": "Check fresh edge photography before final call.",
            },
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["decision_status"], "needs_more_review")

        case_response = self.client.get(
            reverse("expert-case-review", args=[self.source_fragment.id])
        )
        self.assertEqual(case_response.status_code, status.HTTP_200_OK)
        self.assertEqual(case_response.data["decision_status"], "needs_more_review")
        self.assertEqual(
            case_response.data["case_summary"]["queue_state"],
            "needs_attention",
        )
        self.assertEqual(
            case_response.data["decision_note"],
            "Check fresh edge photography before final call.",
        )
        self.assertEqual(len(case_response.data["decision_history"]), 2)
        self.assertEqual(
            case_response.data["decision_history"][0]["decision_status"],
            "needs_more_review",
        )
        self.assertEqual(
            case_response.data["decision_history"][1]["decision_status"],
            "rejected",
        )

        needs_response = self.client.get(
            reverse("expert-queue"),
            {"status": "Needs More Review"},
        )
        self.assertEqual(needs_response.status_code, status.HTTP_200_OK)
        self.assertIn(
            self.source_fragment.fragment_code,
            [record["code"] for record in needs_response.data["records"]],
        )
        self.assertTrue(
            all(
                record["queue_state"] == "needs_attention"
                for record in needs_response.data["records"]
            )
        )

    def test_decision_endpoint_can_surface_manual_candidate_from_fragment_id(self):
        response = self.client.post(
            reverse("expert-decision", args=[self.reviewed_fragment.id]),
            {
                "candidate_fragment_id": self.manual_candidate_fragment.id,
                "decision": "NEEDS_MORE_REVIEW",
                "note": "Keep this candidate active while more context is gathered.",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        surfaced_candidate = AIMatchCandidate.objects.get(
            source_fragment=self.reviewed_fragment,
            candidate_fragment=self.manual_candidate_fragment,
        )
        self.assertEqual(
            surfaced_candidate.suggestion_source,
            AIMatchCandidate.SuggestionSource.EXPERT,
        )
        self.assertEqual(surfaced_candidate.surfaced_by, self.expert)

    def test_expert_can_review_broken_edge_candidate(self):
        response = self.client.post(
            reverse(
                "expert-broken-edge-candidate-review",
                args=[self.source_fragment.id, self.broken_edge_candidate.id],
            ),
            {
                "review_status": BrokenEdgeCandidate.ReviewStatus.APPROVED,
                "note": "This edge is a usable fracture candidate.",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.broken_edge_candidate.refresh_from_db()
        self.assertEqual(
            self.broken_edge_candidate.review_status,
            BrokenEdgeCandidate.ReviewStatus.APPROVED,
        )
        self.assertEqual(self.broken_edge_candidate.reviewed_by, self.expert)
        self.assertEqual(
            response.data["summary"]["status_counts"][
                BrokenEdgeCandidate.ReviewStatus.APPROVED
            ],
            1,
        )

    def test_activity_feed_combines_field_and_expert_entries(self):
        response = self.client.get(reverse("expert-activity"))
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        actions = {item["action"] for item in response.data["items"]}
        self.assertIn(FragmentActivity.Action.SUBMITTED_FOR_REVIEW, actions)
        self.assertIn("MORE_REVIEW_REQUESTED", actions)
        self.assertIn("EXPERT_SURFACED", actions)
        self.assertIn(
            Role.Name.EXPERT_ARCHAEOLOGIST,
            response.data["filters"]["roles"],
        )

        filtered_response = self.client.get(
            reverse("expert-activity"),
            {"role": "FIELD_STAFF"},
        )
        self.assertEqual(filtered_response.status_code, status.HTTP_200_OK)
        self.assertTrue(filtered_response.data["items"])
        self.assertTrue(
            all(item["role"] == Role.Name.FIELD_STAFF for item in filtered_response.data["items"])
        )

        expert_filtered_response = self.client.get(
            reverse("expert-activity"),
            {"role": "EXPERT"},
        )
        self.assertEqual(expert_filtered_response.status_code, status.HTTP_200_OK)
        self.assertTrue(expert_filtered_response.data["items"])
        self.assertTrue(
            all(
                item["role"] == Role.Name.EXPERT_ARCHAEOLOGIST
                for item in expert_filtered_response.data["items"]
            )
        )

    def test_non_expert_active_membership_cannot_access_expert_endpoints(self):
        self.expert.active_membership = self.expert_field_membership
        self.expert.save(update_fields=("active_membership", "updated_at"))

        response = self.client.get(reverse("expert-dashboard"))
        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
