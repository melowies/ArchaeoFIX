from datetime import timedelta
from io import StringIO
from unittest.mock import patch

from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management import call_command
from django.urls import reverse
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from apps.accounts.models import Role, SiteInvitation, SiteMembership, User
from apps.ceramics.models import CeramicFragment, FragmentActivity, FragmentImage
from apps.fieldwork.models import ContextLocus, ExcavationSite, FindSpot, QrTag, Team, WorkUnit, WorkUnitAssignment


class FieldStaffApiTests(APITestCase):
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
            email="field.supervisor@example.com",
            password="testpass123",
            full_name="Field Supervisor",
        )
        cls.field_staff = User.objects.create_user(
            email="field.staff@example.com",
            password="testpass123",
            full_name="Field Staff",
        )
        cls.expert = User.objects.create_user(
            email="field.expert@example.com",
            password="testpass123",
            full_name="Field Expert",
        )

        today = timezone.localdate()
        cls.active_site = ExcavationSite.objects.create(
            site_code="FIELD-ACTIVE",
            name="Field Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-FIELD-001",
            permit_start_date=today - timedelta(days=20),
            permit_end_date=today + timedelta(days=120),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=timezone.now(),
        )
        cls.team = Team.objects.create(
            site=cls.active_site,
            name="Field Operations",
            description="Field operations team.",
        )

        cls.supervisor_membership = SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.active_site,
            role=cls.role_supervisor,
            is_active=True,
            activated_at=timezone.now(),
        )
        cls.field_membership = SiteMembership.objects.create(
            user=cls.field_staff,
            site=cls.active_site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            activated_at=timezone.now(),
            assignment_label="Field recorder",
        )
        cls.expert_membership = SiteMembership.objects.create(
            user=cls.expert,
            site=cls.active_site,
            role=cls.role_expert,
            invited_by=cls.supervisor,
            is_active=True,
            activated_at=timezone.now(),
        )
        cls.field_staff.active_membership = cls.field_membership
        cls.field_staff.save(update_fields=("active_membership", "updated_at"))

        cls.unit_a = WorkUnit.objects.create(
            site=cls.active_site,
            team=cls.team,
            unit_code="FIELD-A1-CTX101",
            title="North Recording Area",
            sector="North",
            trench="A1",
            layer="L1",
            context_code="CTX-101",
            qr_value="qr:field:a1:unit",
            description="Operational note for north area.",
            center_latitude=39.9251,
            center_longitude=32.8364,
            boundary_points=[
                {"latitude": 39.9254, "longitude": 32.8360},
                {"latitude": 39.9255, "longitude": 32.8369},
                {"latitude": 39.9249, "longitude": 32.8370},
            ],
            status=WorkUnit.Status.ACTIVE,
        )
        cls.unit_b = WorkUnit.objects.create(
            site=cls.active_site,
            team=cls.team,
            unit_code="FIELD-B2-CTX102",
            title="Slope Sweep",
            sector="West",
            trench="B2",
            layer="L2",
            context_code="CTX-102",
            qr_value="qr:field:b2:unit",
            description="Secondary assigned unit.",
            center_latitude=39.9242,
            center_longitude=32.8383,
            status=WorkUnit.Status.IN_REVIEW,
        )
        cls.unassigned_unit = WorkUnit.objects.create(
            site=cls.active_site,
            team=cls.team,
            unit_code="FIELD-C3-CTX103",
            title="Unassigned Test Unit",
            sector="East",
            trench="C3",
            layer="L3",
            context_code="CTX-103",
            qr_value="qr:field:c3:unit",
            description="Active unit without a field staff assignment.",
            center_latitude=39.9238,
            center_longitude=32.8391,
            status=WorkUnit.Status.ACTIVE,
        )

        cls.context_a1 = ContextLocus.objects.create(
            site=cls.active_site,
            work_unit=cls.unit_a,
            code="CTX-101-L1",
            title="Context A1",
        )
        cls.context_a2 = ContextLocus.objects.create(
            site=cls.active_site,
            work_unit=cls.unit_a,
            code="CTX-101-L2",
            title="Context A2",
        )
        cls.find_spot_a1 = FindSpot.objects.create(
            site=cls.active_site,
            work_unit=cls.unit_a,
            context_locus=cls.context_a1,
            spot_code="A1-FS1",
            title="North Spot",
            operational_note="Use north grid marker.",
            input_method=FindSpot.InputMethod.QR,
            qr_value="findspot:field:a1:1",
            sector=cls.unit_a.sector,
            trench=cls.unit_a.trench,
            layer=cls.unit_a.layer,
        )
        cls.find_spot_a2 = FindSpot.objects.create(
            site=cls.active_site,
            work_unit=cls.unit_a,
            context_locus=cls.context_a2,
            spot_code="A1-FS2",
            title="Manual Spot",
            operational_note="Manual capture spot.",
            input_method=FindSpot.InputMethod.MANUAL,
            manual_description="Manual spot for testing",
            sector=cls.unit_a.sector,
            trench=cls.unit_a.trench,
            layer=cls.unit_a.layer,
        )
        cls.context_c1 = ContextLocus.objects.create(
            site=cls.active_site,
            work_unit=cls.unassigned_unit,
            code="CTX-103-L1",
            title="Unassigned Context",
        )
        cls.find_spot_c1 = FindSpot.objects.create(
            site=cls.active_site,
            work_unit=cls.unassigned_unit,
            context_locus=cls.context_c1,
            spot_code="C3-FS1",
            title="Unassigned Spot",
            operational_note="Should not be available to this field staff.",
            input_method=FindSpot.InputMethod.MANUAL,
            manual_description="Unassigned spot for access-control tests",
            sector=cls.unassigned_unit.sector,
            trench=cls.unassigned_unit.trench,
            layer=cls.unassigned_unit.layer,
        )
        cls.qr_tag = QrTag.objects.create(
            site=cls.active_site,
            work_unit=cls.unit_a,
            context_locus=cls.context_a1,
            find_spot=cls.find_spot_a1,
            target_type=QrTag.TargetType.FIND_SPOT,
            qr_value="qr:field:a1:spot:1",
            label="A1 Spot QR",
        )
        cls.unit_qr_tag = QrTag.objects.create(
            site=cls.active_site,
            work_unit=cls.unit_a,
            target_type=QrTag.TargetType.UNIT,
            qr_value="qr:field:a1:unit-tag",
            label="A1 Unit QR",
        )
        cls.context_qr_tag = QrTag.objects.create(
            site=cls.active_site,
            work_unit=cls.unit_a,
            context_locus=cls.context_a1,
            target_type=QrTag.TargetType.CONTEXT_LOCUS,
            qr_value="qr:field:a1:context:1",
            label="A1 Context QR",
        )
        cls.unassigned_unit_qr_tag = QrTag.objects.create(
            site=cls.active_site,
            work_unit=cls.unassigned_unit,
            target_type=QrTag.TargetType.UNIT,
            qr_value="qr:field:c3:unit-tag",
            label="C3 Unit QR",
        )

        WorkUnitAssignment.objects.create(
            work_unit=cls.unit_a,
            user=cls.field_staff,
            assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            is_active=True,
        )
        WorkUnitAssignment.objects.create(
            work_unit=cls.unit_b,
            user=cls.field_staff,
            assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            is_active=True,
        )
        WorkUnitAssignment.objects.create(
            work_unit=cls.unit_a,
            user=cls.supervisor,
            assignment_role=WorkUnitAssignment.AssignmentRole.SUPERVISOR,
            is_active=True,
        )
        WorkUnitAssignment.objects.create(
            work_unit=cls.unit_a,
            user=cls.expert,
            assignment_role=WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
            is_active=True,
        )

        cls.draft_fragment = CeramicFragment.objects.create(
            fragment_code="FIELD-FR-001",
            title="Draft fragment",
            description="Draft fragment description",
            material="Ceramic",
            color="Red Slip",
            condition_note="Stable",
            fragment_part=CeramicFragment.Part.BODY,
            field_note="Initial note",
            captured_qr_value=cls.qr_tag.qr_value,
            capture_source=CeramicFragment.CaptureSource.QR,
            status=CeramicFragment.Status.DRAFT,
            site=cls.active_site,
            work_unit=cls.unit_a,
            find_spot=cls.find_spot_a1,
            created_by=cls.field_staff,
        )
        cls.final_fragment = CeramicFragment.objects.create(
            fragment_code="FIELD-FR-002",
            title="Final fragment",
            description="Final fragment description",
            material="Ceramic",
            color="Buff Ware",
            condition_note="Reviewed",
            fragment_part=CeramicFragment.Part.RIM,
            field_note="Final note",
            capture_source=CeramicFragment.CaptureSource.MANUAL,
            status=CeramicFragment.Status.FINALIZED,
            site=cls.active_site,
            work_unit=cls.unit_a,
            find_spot=cls.find_spot_a2,
            created_by=cls.field_staff,
            current_reviewer=cls.expert,
            submitted_for_review_at=timezone.now() - timedelta(days=2),
            finalized_at=timezone.now() - timedelta(days=1),
        )
        FragmentImage.objects.create(
            fragment=cls.draft_fragment,
            file_path="demo/fragments/field-fr-001-1.jpg",
            caption="Fragment",
            is_primary=True,
            image_order=0,
            uploaded_by=cls.field_staff,
        )
        FragmentImage.objects.create(
            fragment=cls.final_fragment,
            file_path="demo/fragments/field-fr-002-1.jpg",
            caption="Fragment",
            is_primary=True,
            image_order=0,
            uploaded_by=cls.field_staff,
        )
        FragmentActivity.objects.create(
            fragment=cls.draft_fragment,
            site=cls.active_site,
            actor=cls.field_staff,
            action=FragmentActivity.Action.DRAFT_SAVED,
            description="FIELD-FR-001 saved as draft.",
        )
        FragmentActivity.objects.create(
            fragment=cls.final_fragment,
            site=cls.active_site,
            actor=cls.expert,
            action=FragmentActivity.Action.FINALIZED,
            description="FIELD-FR-002 finalized after review.",
        )

    def setUp(self):
        self.client.force_authenticate(user=self.field_staff)

    def test_field_home_and_assigned_units_payloads(self):
        home_response = self.client.get(reverse("field-home"))
        self.assertEqual(home_response.status_code, status.HTTP_200_OK)
        self.assertEqual(home_response.data["current_role"], Role.Name.FIELD_STAFF)
        self.assertEqual(home_response.data["assigned_units_count"], 2)
        self.assertEqual(home_response.data["draft_fragments_count"], 1)
        self.assertEqual(home_response.data["in_review_fragments_count"], 0)
        self.assertEqual(len(home_response.data["recent_fragment_activity"]), 2)

        units_response = self.client.get(reverse("current-site-assigned-units"))
        self.assertEqual(units_response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(units_response.data["assigned_units"]), 2)
        self.assertTrue(units_response.data["assigned_units"][0]["has_geometry"])

    def test_location_options_and_qr_resolve(self):
        options_response = self.client.get(reverse("current-site-location-options"))
        self.assertEqual(options_response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(options_response.data["units"]), 2)
        self.assertGreaterEqual(len(options_response.data["contexts_loci"]), 2)
        self.assertGreaterEqual(len(options_response.data["find_spots"]), 2)
        self.assertEqual(
            float(options_response.data["units"][0]["center_latitude"]),
            39.9251,
        )

        unit_resolve_response = self.client.post(
            reverse("current-site-qr-resolve"),
            {"qr_value": self.unit_qr_tag.qr_value},
            format="json",
        )
        self.assertEqual(unit_resolve_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            unit_resolve_response.data["resolved_location"]["unit"]["unit_code"],
            self.unit_a.unit_code,
        )
        self.assertEqual(
            float(unit_resolve_response.data["resolved_location"]["unit"]["center_longitude"]),
            32.8364,
        )
        self.assertIsNone(unit_resolve_response.data["resolved_location"]["context_locus"])
        self.assertIsNone(unit_resolve_response.data["resolved_location"]["find_spot"])
        self.assertEqual(
            unit_resolve_response.data["resolved_location"]["qr_tag_target_type"],
            QrTag.TargetType.UNIT,
        )

        context_resolve_response = self.client.post(
            reverse("current-site-qr-resolve"),
            {"qr_value": self.context_qr_tag.qr_value},
            format="json",
        )
        self.assertEqual(context_resolve_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            context_resolve_response.data["resolved_location"]["context_locus"]["code"],
            self.context_a1.code,
        )
        self.assertIsNone(context_resolve_response.data["resolved_location"]["find_spot"])
        self.assertEqual(
            context_resolve_response.data["resolved_location"]["qr_tag_target_type"],
            QrTag.TargetType.CONTEXT_LOCUS,
        )

        find_spot_resolve_response = self.client.post(
            reverse("current-site-qr-resolve"),
            {"qr_value": self.qr_tag.qr_value},
            format="json",
        )
        self.assertEqual(find_spot_resolve_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            find_spot_resolve_response.data["resolved_location"]["find_spot"]["spot_code"],
            self.find_spot_a1.spot_code,
        )
        self.assertEqual(
            find_spot_resolve_response.data["resolved_location"]["qr_tag_target_type"],
            QrTag.TargetType.FIND_SPOT,
        )

    def test_unassigned_unit_is_rejected_for_qr_and_fragment_location(self):
        unit_resolve_response = self.client.post(
            reverse("current-site-qr-resolve"),
            {"qr_value": self.unassigned_unit_qr_tag.qr_value},
            format="json",
        )
        self.assertEqual(unit_resolve_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("not assigned", str(unit_resolve_response.data["qr_value"]))

        create_response = self.client.post(
            reverse("current-site-my-fragments"),
            {
                "work_unit_id": self.unassigned_unit.id,
                "context_locus_id": self.context_c1.id,
                "find_spot_id": self.find_spot_c1.id,
                "capture_source": CeramicFragment.CaptureSource.MANUAL,
                "label": "Unassigned unit fragment",
                "fragment_part": CeramicFragment.Part.BASE,
                "field_note": "This field staff should not record here.",
                "workflow_action": "SAVE_DRAFT",
                "photo_labels": ["Fragment"],
                "photos": [
                    SimpleUploadedFile(
                        "unassigned.jpg",
                        b"fake-image-content",
                        content_type="image/jpeg",
                    )
                ],
            },
            format="multipart",
        )
        self.assertEqual(create_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("not assigned", str(create_response.data["work_unit_id"]))

        location_response = self.client.patch(
            reverse("current-site-fragment-location", args=[self.draft_fragment.id]),
            {
                "work_unit_id": self.unassigned_unit.id,
                "context_locus_id": self.context_c1.id,
                "find_spot_id": self.find_spot_c1.id,
                "capture_source": CeramicFragment.CaptureSource.MANUAL,
            },
            format="json",
        )
        self.assertEqual(location_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("not assigned", str(location_response.data["work_unit_id"]))

    def test_fragment_create_edit_photo_and_workflow_flow(self):
        create_response = self.client.post(
            reverse("current-site-my-fragments"),
            {
                "work_unit_id": self.unit_a.id,
                "context_locus_id": self.context_a1.id,
                "find_spot_id": self.find_spot_a1.id,
                "qr_value": self.qr_tag.qr_value,
                "capture_source": CeramicFragment.CaptureSource.QR,
                "label": "New field fragment",
                "fragment_part": CeramicFragment.Part.BASE,
                "field_note": "Fresh field note",
                "workflow_action": "SAVE_DRAFT",
                "photo_labels": ["Fragment"],
                "photos": [
                    SimpleUploadedFile(
                        "fragment.jpg",
                        b"fake-image-content",
                        content_type="image/jpeg",
                    )
                ],
            },
            format="multipart",
        )

        self.assertEqual(create_response.status_code, status.HTTP_201_CREATED)
        fragment_id = create_response.data["fragment_summary"]["id"]
        self.assertEqual(create_response.data["fragment_summary"]["status"], "DRAFT")
        self.assertEqual(
            create_response.data["location_summary"]["qr_value"],
            self.qr_tag.qr_value,
        )
        self.assertEqual(
            create_response.data["location_summary"]["qr_tag_target_type"],
            QrTag.TargetType.FIND_SPOT,
        )

        basic_info_response = self.client.patch(
            reverse("current-site-fragment-basic-info", args=[fragment_id]),
            {"label": "Updated field fragment", "fragment_part": CeramicFragment.Part.HANDLE},
            format="json",
        )
        self.assertEqual(basic_info_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            basic_info_response.data["fragment_summary"]["label"],
            "Updated field fragment",
        )

        location_response = self.client.patch(
            reverse("current-site-fragment-location", args=[fragment_id]),
            {
                "work_unit_id": self.unit_a.id,
                "context_locus_id": self.context_a2.id,
                "find_spot_id": self.find_spot_a2.id,
                "capture_source": CeramicFragment.CaptureSource.MANUAL,
            },
            format="json",
        )
        self.assertEqual(location_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            location_response.data["location_summary"]["find_spot"]["spot_code"],
            self.find_spot_a2.spot_code,
        )
        self.assertIsNone(location_response.data["location_summary"]["qr_value"])

        field_note_response = self.client.patch(
            reverse("current-site-fragment-field-note", args=[fragment_id]),
            {"field_note": "Updated field note"},
            format="json",
        )
        self.assertEqual(field_note_response.status_code, status.HTTP_200_OK)
        self.assertEqual(field_note_response.data["field_note"], "Updated field note")

        add_photo_response = self.client.post(
            reverse("current-site-fragment-photos", args=[fragment_id]),
            {
                "caption": "Context",
                "file_path": SimpleUploadedFile(
                    "context.jpg",
                    b"fake-context-image",
                    content_type="image/jpeg",
                ),
            },
            format="multipart",
        )
        self.assertEqual(add_photo_response.status_code, status.HTTP_201_CREATED)
        photo_ids = [photo["id"] for photo in add_photo_response.data["fragment"]["photos"]]
        self.assertEqual(len(photo_ids), 2)

        reorder_response = self.client.post(
            reverse("current-site-fragment-photo-reorder", args=[fragment_id]),
            {"photo_ids": list(reversed(photo_ids))},
            format="json",
        )
        self.assertEqual(reorder_response.status_code, status.HTTP_200_OK)

        delete_photo_response = self.client.delete(
            reverse("current-site-fragment-photo-detail", args=[fragment_id, photo_ids[0]])
        )
        self.assertEqual(delete_photo_response.status_code, status.HTTP_200_OK)

        submit_response = self.client.post(
            reverse("current-site-fragment-submit-for-review", args=[fragment_id]),
            {},
            format="json",
        )
        self.assertEqual(submit_response.status_code, status.HTTP_200_OK)
        self.assertEqual(submit_response.data["fragment_summary"]["status"], "IN_REVIEW")
        self.assertTrue(submit_response.data["allowed_actions"]["can_save_draft"])

        save_draft_response = self.client.post(
            reverse("current-site-fragment-save-draft", args=[fragment_id]),
            {},
            format="json",
        )
        self.assertEqual(save_draft_response.status_code, status.HTTP_200_OK)
        self.assertEqual(save_draft_response.data["fragment_summary"]["status"], "DRAFT")
        self.assertFalse(save_draft_response.data["allowed_actions"]["can_save_draft"])

        edit_menu_response = self.client.get(
            reverse("current-site-fragment-edit-menu-summary", args=[fragment_id])
        )
        self.assertEqual(edit_menu_response.status_code, status.HTTP_200_OK)
        self.assertTrue(edit_menu_response.data["allowed_actions"]["can_edit_location"])

        delete_response = self.client.delete(
            reverse("current-site-fragment-detail", args=[fragment_id])
        )
        self.assertEqual(delete_response.status_code, status.HTTP_204_NO_CONTENT)
        self.assertEqual(delete_response.content, b"")

    def test_qr_backed_fragment_location_must_match_qr_tag_scope(self):
        context_scope_response = self.client.post(
            reverse("current-site-my-fragments"),
            {
                "work_unit_id": self.unit_a.id,
                "context_locus_id": self.context_a2.id,
                "find_spot_id": self.find_spot_a2.id,
                "qr_value": self.context_qr_tag.qr_value,
                "capture_source": CeramicFragment.CaptureSource.QR,
                "label": "Scope mismatch fragment",
                "fragment_part": CeramicFragment.Part.BASE,
                "field_note": "Context mismatch should fail.",
                "workflow_action": "SAVE_DRAFT",
                "photo_labels": ["Fragment"],
                "photos": [
                    SimpleUploadedFile(
                        "mismatch.jpg",
                        b"fake-image-content",
                        content_type="image/jpeg",
                    )
                ],
            },
            format="multipart",
        )
        self.assertEqual(context_scope_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("context_locus_id", context_scope_response.data)

        find_spot_scope_response = self.client.patch(
            reverse("current-site-fragment-location", args=[self.draft_fragment.id]),
            {
                "work_unit_id": self.unit_a.id,
                "context_locus_id": self.context_a2.id,
                "find_spot_id": self.find_spot_a2.id,
                "capture_source": CeramicFragment.CaptureSource.QR,
                "qr_value": self.qr_tag.qr_value,
            },
            format="json",
        )
        self.assertEqual(find_spot_scope_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("find_spot_id", find_spot_scope_response.data)

    def test_auth_me_includes_membership_context(self):
        response = self.client.get(reverse("auth-me"))
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["current_role"], Role.Name.FIELD_STAFF)
        self.assertEqual(response.data["current_role_label"], "Field Staff")
        self.assertIsNotNone(response.data["active_site_summary"])
        self.assertIsNotNone(response.data["permit_context"])
        self.assertGreaterEqual(len(response.data["memberships"]), 1)

    def test_expert_membership_cannot_access_field_staff_endpoints(self):
        self.expert.active_membership = self.expert_membership
        self.expert.save(update_fields=("active_membership", "updated_at"))
        self.client.force_authenticate(user=self.expert)

        response = self.client.get(reverse("field-home"))

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    @patch("apps.api.field_staff_views.queue_edge_contact_matching_for_fragment")
    def test_photo_upload_queues_edge_contact_matching(self, queue_matching):
        response = self.client.post(
            reverse("current-site-fragment-photos", args=[self.draft_fragment.id]),
            {
                "caption": "Edge detail",
                "file_path": SimpleUploadedFile(
                    "edge.jpg",
                    b"fake-edge-image",
                    content_type="image/jpeg",
                ),
            },
            format="multipart",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        queue_matching.assert_called_once()
        self.assertEqual(queue_matching.call_args.args[0].id, self.draft_fragment.id)

    @patch("apps.api.field_staff_views.queue_edge_contact_matching_for_fragment")
    def test_submit_for_review_queues_edge_contact_matching(self, queue_matching):
        response = self.client.post(
            reverse("current-site-fragment-submit-for-review", args=[self.draft_fragment.id]),
            {},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        queue_matching.assert_called_once()
        self.assertEqual(queue_matching.call_args.args[0].id, self.draft_fragment.id)


class RichSeedCommandTests(APITestCase):
    def test_seed_rich_demo_data_creates_expected_counts(self):
        call_command(
            "seed_rich_demo_data",
            reset=True,
            confirm_destructive_reset=True,
            stdout=StringIO(),
        )

        self.assertEqual(User.objects.filter(is_superuser=False).count(), 16)
        self.assertEqual(
            User.objects.filter(site_memberships__role__name=Role.Name.SUPERVISOR)
            .distinct()
            .count(),
            7,
        )
        self.assertEqual(
            User.objects.filter(site_memberships__role__name=Role.Name.FIELD_STAFF)
            .distinct()
            .count(),
            14,
        )
        self.assertEqual(
            User.objects.filter(
                site_memberships__role__name=Role.Name.EXPERT_ARCHAEOLOGIST
            )
            .distinct()
            .count(),
            12,
        )
        self.assertEqual(ExcavationSite.objects.count(), 3)
        self.assertEqual(
            ExcavationSite.objects.filter(status=ExcavationSite.Status.ACTIVE).count(),
            3,
        )
        self.assertEqual(
            ExcavationSite.objects.filter(status=ExcavationSite.Status.PENDING_APPROVAL).count(),
            0,
        )
        self.assertEqual(
            ExcavationSite.objects.filter(status=ExcavationSite.Status.EXPIRED).count(),
            0,
        )
        self.assertFalse(
            CeramicFragment.objects.filter(fragment_code__startswith="AI-DEMO-FR-").exists()
        )
        self.assertFalse(
            CeramicFragment.objects.filter(fragment_code__startswith="SAGALASSOS-FR-").exists()
        )
        self.assertGreaterEqual(WorkUnit.objects.count(), 18)
        self.assertEqual(
            WorkUnit.objects.filter(status=WorkUnit.Status.ACTIVE).count(),
            15,
        )
        for site in ExcavationSite.objects.all():
            self.assertEqual(
                WorkUnit.objects.filter(
                    site=site,
                    status=WorkUnit.Status.ACTIVE,
                ).count(),
                5,
            )
            self.assertGreaterEqual(
                WorkUnit.objects.filter(site=site)
                .exclude(status=WorkUnit.Status.ACTIVE)
                .count(),
                1,
            )
        self.assertEqual(SiteInvitation.objects.count(), 8)
        self.assertGreaterEqual(ContextLocus.objects.count(), 30)
        self.assertGreaterEqual(QrTag.objects.count(), 24)
        unit_qr_values = list(WorkUnit.objects.values_list("qr_value", flat=True))
        self.assertEqual(len(unit_qr_values), len(set(unit_qr_values)))
        for qr_value in unit_qr_values:
            self.assertRegex(qr_value, r"^qr:[a-z]+:[a-z0-9]+:[a-z]{12}$")
        qr_tag_values = list(QrTag.objects.values_list("qr_value", flat=True))
        self.assertEqual(len(qr_tag_values), len(set(qr_tag_values)))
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
        self.assertGreaterEqual(FindSpot.objects.count(), 30)
        self.assertGreaterEqual(CeramicFragment.objects.count(), 60)
        self.assertGreaterEqual(FragmentImage.objects.count(), 90)
        self.assertGreaterEqual(FragmentActivity.objects.count(), 72)
