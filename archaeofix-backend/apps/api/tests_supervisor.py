from datetime import date, timedelta
from io import StringIO

from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management import call_command
from django.urls import reverse
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from apps.accounts.models import Role, SiteInvitation, SiteMembership, User
from apps.fieldwork.models import (
    ExcavationSite,
    FindSpot,
    QrTag,
    Team,
    WorkUnit,
    WorkUnitAssignment,
)
from apps.ceramics.models import CeramicFragment


class SupervisorApiTests(APITestCase):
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
            email="supervisor.api@example.com",
            password="testpass123",
            full_name="Supervisor API",
        )
        cls.field_staff = User.objects.create_user(
            email="field.api@example.com",
            password="testpass123",
            full_name="Field API",
        )
        cls.expert = User.objects.create_user(
            email="expert.api@example.com",
            password="testpass123",
            full_name="Expert API",
        )
        cls.multi_role_user = User.objects.create_user(
            email="multi.role.api@example.com",
            password="testpass123",
            full_name="Multi Role API",
        )

        today = timezone.localdate()
        cls.active_site = ExcavationSite.objects.create(
            site_code="SUP-ACTIVE",
            name="Supervisor Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-SUP-001",
            permit_start_date=today - timedelta(days=20),
            permit_end_date=today + timedelta(days=120),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=timezone.now(),
        )
        cls.pending_site = ExcavationSite.objects.create(
            site_code="SUP-PENDING",
            name="Supervisor Pending Site",
            status=ExcavationSite.Status.PENDING_APPROVAL,
            permit_number="PRM-SUP-002",
            permit_start_date=today + timedelta(days=10),
            permit_end_date=today + timedelta(days=200),
            created_by=cls.supervisor,
        )
        cls.expired_site = ExcavationSite.objects.create(
            site_code="SUP-EXPIRED",
            name="Supervisor Expired Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-SUP-004",
            permit_start_date=today - timedelta(days=150),
            permit_end_date=today - timedelta(days=2),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=timezone.now() - timedelta(days=120),
        )
        cls.rejected_site = ExcavationSite.objects.create(
            site_code="SUP-REJECTED",
            name="Supervisor Rejected Site",
            status=ExcavationSite.Status.REJECTED,
            permit_number="PRM-SUP-003",
            permit_start_date=today - timedelta(days=5),
            permit_end_date=today + timedelta(days=90),
            created_by=cls.supervisor,
        )
        cls.alt_active_site = ExcavationSite.objects.create(
            site_code="SUP-ALT-ACTIVE",
            name="Supervisor Alternate Active Site",
            status=ExcavationSite.Status.ACTIVE,
            permit_number="PRM-SUP-005",
            permit_start_date=today - timedelta(days=30),
            permit_end_date=today + timedelta(days=140),
            created_by=cls.supervisor,
            approved_by=cls.supervisor,
            approved_at=timezone.now(),
        )

        cls.active_team = Team.objects.create(
            site=cls.active_site,
            name="Supervisor Field Team",
            description="Team for supervisor API tests.",
        )
        cls.review_team = Team.objects.create(
            site=cls.active_site,
            name="Supervisor Review Team",
            description="Review team for supervisor API tests.",
        )
        cls.pending_team = Team.objects.create(
            site=cls.pending_site,
            name="Pending Site Team",
            description="Team outside the active supervisor scope.",
        )

        cls.active_supervisor_membership = SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.active_site,
            role=cls.role_supervisor,
            is_active=True,
            assignment_label="Operations lead",
            summary="Supervisor summary",
            responsibilities_notes="Supervisor notes",
            activated_at=timezone.now(),
        )
        cls.pending_supervisor_membership = SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.pending_site,
            role=cls.role_supervisor,
            is_active=True,
            assignment_label="Pending lead",
            summary="Pending summary",
            responsibilities_notes="Pending notes",
            activated_at=timezone.now() - timedelta(days=1),
        )
        cls.rejected_supervisor_membership = SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.rejected_site,
            role=cls.role_supervisor,
            is_active=True,
            assignment_label="Rejected lead",
            summary="Rejected summary",
            responsibilities_notes="Rejected notes",
            activated_at=timezone.now() - timedelta(days=2),
        )
        cls.expired_supervisor_membership = SiteMembership.objects.create(
            user=cls.supervisor,
            site=cls.expired_site,
            role=cls.role_supervisor,
            is_active=True,
            assignment_label="Expired lead",
            summary="Expired summary",
            responsibilities_notes="Expired notes",
            activated_at=timezone.now() - timedelta(days=3),
        )
        cls.field_membership = SiteMembership.objects.create(
            user=cls.field_staff,
            site=cls.active_site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            assignment_label="Field recording",
            summary="Field summary",
            responsibilities_notes="Field notes",
            activated_at=timezone.now(),
        )
        cls.expert_membership = SiteMembership.objects.create(
            user=cls.expert,
            site=cls.active_site,
            role=cls.role_expert,
            invited_by=cls.supervisor,
            is_active=True,
            assignment_label="Expert review",
            summary="Expert summary",
            responsibilities_notes="Expert notes",
            activated_at=timezone.now(),
        )
        cls.multi_role_supervisor_membership = SiteMembership.objects.create(
            user=cls.multi_role_user,
            site=cls.active_site,
            role=cls.role_supervisor,
            invited_by=cls.supervisor,
            is_active=True,
            assignment_label="Cross-site lead",
            summary="Supervisor membership on the primary site.",
            responsibilities_notes="Coordinates the main active site.",
            activated_at=timezone.now() - timedelta(hours=2),
        )
        cls.multi_role_field_membership = SiteMembership.objects.create(
            user=cls.multi_role_user,
            site=cls.alt_active_site,
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            is_active=True,
            assignment_label="Cross-site recorder",
            summary="Field staff membership on the alternate site.",
            responsibilities_notes="Supports recording on the alternate site.",
            activated_at=timezone.now() - timedelta(hours=1),
        )

        cls.supervisor.active_membership = cls.active_supervisor_membership
        cls.supervisor.save(update_fields=("active_membership", "updated_at"))
        cls.multi_role_user.active_membership = cls.multi_role_supervisor_membership
        cls.multi_role_user.save(update_fields=("active_membership", "updated_at"))

        cls.unit = WorkUnit.objects.create(
            site=cls.active_site,
            team=cls.active_team,
            unit_code="SUP-A1-CTX101",
            title="North Area Recording",
            sector="North Area",
            trench="A1",
            layer="L1",
            context_code="CTX-101",
            qr_value="qr:sup:a1:ctx101",
            description="Supervisor test unit.",
            center_latitude=39.9572,
            center_longitude=32.8804,
            boundary_points=[
                {"latitude": 39.9575, "longitude": 32.8799},
                {"latitude": 39.9574, "longitude": 32.8808},
                {"latitude": 39.9569, "longitude": 32.8807},
                {"latitude": 39.9568, "longitude": 32.8800},
            ],
            status=WorkUnit.Status.ACTIVE,
        )
        cls.find_spot = FindSpot.objects.create(
            site=cls.active_site,
            work_unit=cls.unit,
            input_method=FindSpot.InputMethod.QR,
            qr_value="findspot:sup:a1",
        )
        cls.fragment = CeramicFragment.objects.create(
            fragment_code="SUP-FR-001",
            title="Supervisor Fragment",
            description="Fragment linked to unit detail.",
            material="Ceramic",
            color="Red",
            condition_note="Stable",
            status=CeramicFragment.Status.PENDING_REVIEW,
            site=cls.active_site,
            work_unit=cls.unit,
            find_spot=cls.find_spot,
            created_by=cls.field_staff,
            current_reviewer=cls.expert,
        )
        WorkUnitAssignment.objects.create(
            work_unit=cls.unit,
            user=cls.supervisor,
            assignment_role=WorkUnitAssignment.AssignmentRole.SUPERVISOR,
            is_active=True,
        )
        WorkUnitAssignment.objects.create(
            work_unit=cls.unit,
            user=cls.field_staff,
            assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
            is_active=True,
        )

        cls.pending_invitation = SiteInvitation.objects.create(
            site=cls.active_site,
            email="new.member@example.com",
            role=cls.role_field_staff,
            invited_by=cls.supervisor,
            team=cls.active_team,
            status=SiteInvitation.Status.PENDING,
            expires_at=timezone.now() + timedelta(days=7),
            message="Join the active site.",
        )

    def setUp(self):
        self.client.force_authenticate(user=self.supervisor)

    def test_sites_memberships_and_switch_update_auth_context(self):
        memberships_response = self.client.get(reverse("current-user-memberships"))
        self.assertEqual(memberships_response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(memberships_response.data["memberships"]), 4)

        memberships_by_code = {
            item["site"]["site_code"]: item for item in memberships_response.data["memberships"]
        }
        self.assertTrue(memberships_by_code[self.active_site.site_code]["can_switch_to"])
        self.assertFalse(memberships_by_code[self.pending_site.site_code]["can_switch_to"])
        self.assertEqual(
            memberships_by_code[self.pending_site.site_code]["switch_block_reason"],
            "Pending approval sites cannot be selected.",
        )
        self.assertFalse(memberships_by_code[self.expired_site.site_code]["can_switch_to"])
        self.assertEqual(
            memberships_by_code[self.expired_site.site_code]["switch_block_reason"],
            "Expired sites cannot be selected.",
        )

        switch_response = self.client.post(
            reverse("site-switch"),
            {"membership_id": self.active_supervisor_membership.id},
            format="json",
        )
        self.assertEqual(switch_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            switch_response.data["active_membership"]["site"]["site_code"],
            self.active_site.site_code,
        )
        self.supervisor.refresh_from_db()
        self.assertEqual(self.supervisor.active_membership_id, self.active_supervisor_membership.id)

    def test_site_switch_rejects_pending_and_expired_memberships(self):
        pending_response = self.client.post(
            reverse("site-switch"),
            {"membership_id": self.pending_supervisor_membership.id},
            format="json",
        )
        self.assertEqual(pending_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(
            pending_response.data["membership_id"],
            "Pending approval sites cannot be selected.",
        )

        expired_response = self.client.post(
            reverse("site-switch"),
            {"membership_id": self.expired_supervisor_membership.id},
            format="json",
        )
        self.assertEqual(expired_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(
            expired_response.data["membership_id"],
            "Expired sites cannot be selected.",
        )

    def test_site_switch_recalculates_active_role_for_selected_site(self):
        self.client.force_authenticate(user=self.multi_role_user)

        switch_response = self.client.post(
            reverse("site-switch"),
            {"membership_id": self.multi_role_field_membership.id},
            format="json",
        )
        self.assertEqual(switch_response.status_code, status.HTTP_200_OK)
        self.assertEqual(switch_response.data["current_role"], Role.Name.FIELD_STAFF)
        self.assertEqual(switch_response.data["current_role_label"], "Field Staff")
        self.assertEqual(
            switch_response.data["active_membership"]["role"],
            Role.Name.FIELD_STAFF,
        )
        self.assertEqual(
            switch_response.data["active_membership"]["site"]["site_code"],
            self.alt_active_site.site_code,
        )

        self.multi_role_user.refresh_from_db()
        self.assertEqual(
            self.multi_role_user.active_membership_id,
            self.multi_role_field_membership.id,
        )

        me_response = self.client.get(reverse("auth-me"))
        self.assertEqual(me_response.status_code, status.HTTP_200_OK)
        self.assertEqual(me_response.data["current_role"], Role.Name.FIELD_STAFF)
        self.assertEqual(
            me_response.data["active_membership"]["site"]["site_code"],
            self.alt_active_site.site_code,
        )

        dashboard_response = self.client.get(reverse("supervisor-dashboard"))
        self.assertEqual(dashboard_response.status_code, status.HTTP_403_FORBIDDEN)

        switch_back_response = self.client.post(
            reverse("site-switch"),
            {"membership_id": self.multi_role_supervisor_membership.id},
            format="json",
        )
        self.assertEqual(switch_back_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            switch_back_response.data["current_role"],
            Role.Name.SUPERVISOR,
        )

        dashboard_restored_response = self.client.get(reverse("supervisor-dashboard"))
        self.assertEqual(dashboard_restored_response.status_code, status.HTTP_200_OK)

    def test_dashboard_team_and_invitation_payloads(self):
        dashboard_response = self.client.get(reverse("supervisor-dashboard"))
        self.assertEqual(dashboard_response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            dashboard_response.data["active_site"]["site_code"],
            self.active_site.site_code,
        )
        self.assertEqual(dashboard_response.data["snapshot"]["team_members"], 4)

        team_response = self.client.get(reverse("current-site-team"))
        self.assertEqual(team_response.status_code, status.HTTP_200_OK)
        self.assertEqual(team_response.data["summary"]["field_staff"], 1)
        self.assertEqual(len(team_response.data["members"]), 4)

        invitations_response = self.client.get(reverse("current-site-invitations"))
        self.assertEqual(invitations_response.status_code, status.HTTP_200_OK)
        self.assertEqual(invitations_response.data["summary"]["pending"], 1)

    def test_team_member_patch_updates_role_and_notes(self):
        response = self.client.patch(
            reverse("current-site-team-detail", args=[self.field_membership.id]),
            {
                "role": Role.Name.EXPERT_ARCHAEOLOGIST,
                "summary": "Updated member summary",
                "responsibilities_notes": "Updated responsibilities",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.field_membership.refresh_from_db()
        self.assertEqual(self.field_membership.role, self.role_expert)
        self.assertEqual(self.field_membership.summary, "Updated member summary")
        self.assertEqual(
            response.data["membership"]["role"],
            Role.Name.EXPERT_ARCHAEOLOGIST,
        )

    def test_units_detail_and_assignment_mutations(self):
        units_response = self.client.get(reverse("current-site-units"))
        self.assertEqual(units_response.status_code, status.HTTP_200_OK)
        self.assertTrue(units_response.data["permissions"]["can_manage_units"])
        self.assertEqual(len(units_response.data["teams"]), 2)
        self.assertEqual(len(units_response.data["units"]), 1)
        self.assertTrue(units_response.data["units"][0]["has_geometry"])
        self.assertEqual(float(units_response.data["units"][0]["center_latitude"]), 39.9572)

        detail_response = self.client.get(
            reverse("current-site-unit-detail", args=[self.unit.id])
        )
        self.assertEqual(detail_response.status_code, status.HTTP_200_OK)
        self.assertEqual(detail_response.data["unit"]["fragment_count"], 1)
        self.assertEqual(len(detail_response.data["unit"]["boundary_points"]), 4)

        assign_response = self.client.post(
            reverse("current-site-unit-assign-members", args=[self.unit.id]),
            {"membership_ids": [self.field_membership.id, self.expert_membership.id]},
            format="json",
        )
        self.assertEqual(assign_response.status_code, status.HTTP_200_OK)
        self.assertEqual(assign_response.data["unit"]["assigned_member_count"], 2)

        patch_response = self.client.patch(
            reverse("current-site-unit-detail", args=[self.unit.id]),
            {
                "status": WorkUnit.Status.IN_REVIEW,
                "title": "Updated Unit Title",
                "sector": "Updated Sector",
                "trench": "B2",
                "layer": "L4",
                "context_code": "CTX-404",
                "qr_value": "qr:sup:b2:ctx404",
                "center_latitude": 39.9584,
                "center_longitude": 32.8816,
                "boundary_points": [
                    {"latitude": 39.9587, "longitude": 32.8810},
                    {"latitude": 39.9588, "longitude": 32.8820},
                    {"latitude": 39.9581, "longitude": 32.8821},
                ],
            },
            format="json",
        )
        self.assertEqual(patch_response.status_code, status.HTTP_200_OK)
        self.unit.refresh_from_db()
        self.assertEqual(self.unit.status, WorkUnit.Status.IN_REVIEW)
        self.assertEqual(self.unit.title, "Updated Unit Title")
        self.assertEqual(self.unit.sector, "Updated Sector")
        self.assertEqual(self.unit.trench, "B2")
        self.assertEqual(self.unit.layer, "L4")
        self.assertEqual(self.unit.context_code, "CTX-404")
        self.assertEqual(self.unit.qr_value, "qr:sup:b2:ctx404")
        self.assertEqual(float(self.unit.center_latitude), 39.9584)
        self.assertEqual(float(self.unit.center_longitude), 32.8816)
        self.assertEqual(len(self.unit.boundary_points), 3)
        synced_tag = QrTag.objects.get(
            site=self.active_site,
            target_type=QrTag.TargetType.UNIT,
            work_unit=self.unit,
        )
        self.assertEqual(synced_tag.qr_value, "qr:sup:b2:ctx404")
        self.assertEqual(synced_tag.label, self.unit.unit_code)
        self.assertTrue(synced_tag.is_active)

        unassign_response = self.client.post(
            reverse("current-site-unit-unassign-member", args=[self.unit.id]),
            {"membership_id": self.field_membership.id},
            format="json",
        )
        self.assertEqual(unassign_response.status_code, status.HTTP_200_OK)

    def test_supervisor_can_create_unit_from_current_site_units_endpoint(self):
        response = self.client.post(
            reverse("current-site-units"),
            {
                "unit_code": "SUP-A2-CTX202",
                "title": "West Trench Recording",
                "team_id": self.review_team.id,
                "sector": "West Area",
                "trench": "A2",
                "layer": "L2",
                "context_code": "CTX-202",
                "description": "Freshly opened supervisor-managed unit.",
                "center_latitude": 39.9561,
                "center_longitude": 32.8774,
                "boundary_points": [
                    {"latitude": 39.9564, "longitude": 32.8769},
                    {"latitude": 39.9565, "longitude": 32.8779},
                    {"latitude": 39.9558, "longitude": 32.8780},
                ],
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        created = WorkUnit.objects.get(unit_code="SUP-A2-CTX202")
        self.assertEqual(created.site, self.active_site)
        self.assertEqual(created.team, self.review_team)
        self.assertEqual(created.status, WorkUnit.Status.ACTIVE)
        self.assertTrue(created.qr_value.startswith("qr:sup-active:a2:l2:ctx-202"))
        synced_tag = QrTag.objects.get(
            site=self.active_site,
            target_type=QrTag.TargetType.UNIT,
            work_unit=created,
        )
        self.assertEqual(synced_tag.qr_value, created.qr_value)
        self.assertEqual(synced_tag.label, created.unit_code)
        self.assertEqual(synced_tag.description, created.title)
        self.assertEqual(response.data["unit"]["team_name"], self.review_team.name)
        self.assertEqual(float(created.center_latitude), 39.9561)
        self.assertEqual(float(created.center_longitude), 32.8774)
        self.assertEqual(len(created.boundary_points), 3)
        self.assertTrue(response.data["unit"]["has_geometry"])

    def test_create_unit_rejects_duplicate_code_and_out_of_scope_team(self):
        duplicate_response = self.client.post(
            reverse("current-site-units"),
            {
                "unit_code": self.unit.unit_code,
                "title": "Duplicate Unit",
                "team_id": self.active_team.id,
                "sector": "North Area",
                "trench": "A1",
                "layer": "L1",
                "context_code": "CTX-999",
            },
            format="json",
        )
        self.assertEqual(duplicate_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("unit_code", duplicate_response.data)

        out_of_scope_response = self.client.post(
            reverse("current-site-units"),
            {
                "unit_code": "SUP-OOS-1",
                "title": "Out Of Scope Team",
                "team_id": self.pending_team.id,
                "sector": "South Area",
                "trench": "B1",
                "layer": "L3",
                "context_code": "CTX-303",
            },
            format="json",
        )
        self.assertEqual(out_of_scope_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("team_id", out_of_scope_response.data)

    def test_field_staff_cannot_create_units(self):
        self.field_staff.active_membership = self.field_membership
        self.field_staff.save(update_fields=("active_membership", "updated_at"))
        self.client.force_authenticate(user=self.field_staff)

        response = self.client.post(
            reverse("current-site-units"),
            {
                "unit_code": "SUP-FIELD-1",
                "title": "Unauthorized Unit",
                "team_id": self.active_team.id,
                "sector": "North Area",
                "trench": "A3",
                "layer": "L5",
                "context_code": "CTX-505",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    def test_settings_permit_upload_and_renewal_request(self):
        settings_response = self.client.get(reverse("current-site-settings"))
        self.assertEqual(settings_response.status_code, status.HTTP_200_OK)
        self.assertEqual(settings_response.data["site"]["site_code"], self.active_site.site_code)

        upload_response = self.client.post(
            reverse("current-site-permit-upload"),
            {
                "permit_number": "PRM-SUP-UPDATED",
                "permit_start_date": date.today().isoformat(),
                "permit_end_date": (date.today() + timedelta(days=180)).isoformat(),
                "permit_file": SimpleUploadedFile(
                    "updated-permit.pdf",
                    b"fake-pdf-content",
                    content_type="application/pdf",
                ),
            },
        )
        self.assertEqual(upload_response.status_code, status.HTTP_200_OK)
        self.active_site.refresh_from_db()
        self.assertEqual(self.active_site.permit_number, "PRM-SUP-UPDATED")

        renewal_response = self.client.post(
            reverse("current-site-permit-renew-request"),
            {"note": "Renewal requested for late season activity."},
            format="json",
        )
        self.assertEqual(renewal_response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(
            renewal_response.data["renewal_request"]["status"],
            "PENDING",
        )

    def test_renewal_request_supporting_file_upload_uses_site_code_path(self):
        renewal_response = self.client.post(
            reverse("current-site-permit-renew-request"),
            {
                "note": "Renewal requested with supporting permit context.",
                "supporting_file": SimpleUploadedFile(
                    "blank.pdf",
                    b"fake-pdf-content",
                    content_type="application/pdf",
                ),
            },
        )

        self.assertEqual(renewal_response.status_code, status.HTTP_201_CREATED)
        self.assertIn(
            f"permits/{self.active_site.site_code}/",
            renewal_response.data["renewal_request"]["supporting_file_url"],
        )

    def test_rejected_site_cannot_request_permit_renewal(self):
        self.supervisor.active_membership = self.rejected_supervisor_membership
        self.supervisor.save(update_fields=("active_membership", "updated_at"))
        self.client.force_authenticate(user=self.supervisor)

        settings_response = self.client.get(reverse("current-site-settings"))
        self.assertEqual(settings_response.status_code, status.HTTP_200_OK)
        self.assertFalse(
            settings_response.data["permissions"]["can_request_permit_renewal"]
        )

        renewal_response = self.client.post(
            reverse("current-site-permit-renew-request"),
            {"note": "Rejected sites should not accept renewal requests."},
            format="json",
        )
        self.assertEqual(renewal_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("approved", str(renewal_response.data["site"]))

    def test_change_password_endpoint_updates_user_password(self):
        response = self.client.post(
            reverse("auth-change-password"),
            {
                "current_password": "testpass123",
                "new_password": "updatedpass123",
                "confirm_password": "updatedpass123",
            },
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.supervisor.refresh_from_db()
        self.assertTrue(self.supervisor.check_password("updatedpass123"))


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
