import os
import shutil
from pathlib import Path

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.urls import reverse
from rest_framework import status
from rest_framework.test import APITestCase

from apps.accounts.models import Role, SiteMembership, User
from apps.ceramics.models import CeramicFragment, FragmentImage
from apps.fieldwork.models import ExcavationSite, FindSpot


class PermissionHardeningTests(APITestCase):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls._media_root = Path(os.getcwd()) / "test-media-api"
        shutil.rmtree(cls._media_root, ignore_errors=True)
        cls._media_root.mkdir(parents=True, exist_ok=True)
        cls._override = override_settings(MEDIA_ROOT=cls._media_root)
        cls._override.enable()

    @classmethod
    def tearDownClass(cls):
        cls._override.disable()
        shutil.rmtree(cls._media_root, ignore_errors=True)
        super().tearDownClass()

    def setUp(self):
        self.role_field_staff, _ = Role.objects.get_or_create(
            name=Role.Name.FIELD_STAFF,
            defaults={"description": "Field personnel role."},
        )
        self.role_expert, _ = Role.objects.get_or_create(
            name=Role.Name.EXPERT_ARCHAEOLOGIST,
            defaults={"description": "Expert archaeologist role."},
        )

        self.manager = User.objects.create_user(
            email="manager@example.com",
            password="testpass123",
            full_name="Manager User",
        )
        self.owner = User.objects.create_user(
            email="owner@example.com",
            password="testpass123",
            full_name="Owner User",
        )
        self.other_field_staff = User.objects.create_user(
            email="other@example.com",
            password="testpass123",
            full_name="Other Field Staff",
        )

        self.site = ExcavationSite.objects.create(site_code="SITE-A", name="Site A")
        self.manager_membership = SiteMembership.objects.create(
            user=self.manager,
            site=self.site,
            role=self.role_expert,
            is_active=True,
        )
        SiteMembership.objects.create(
            user=self.owner,
            site=self.site,
            role=self.role_field_staff,
            is_active=True,
        )
        SiteMembership.objects.create(
            user=self.other_field_staff,
            site=self.site,
            role=self.role_field_staff,
            is_active=True,
        )
        self.manager.active_membership = self.manager_membership
        self.manager.save(update_fields=("active_membership", "updated_at"))

        self.find_spot = FindSpot.objects.create(
            site=self.site,
            input_method=FindSpot.InputMethod.QR,
            qr_value="FS-001",
        )

        self.owner_fragment = CeramicFragment.objects.create(
            fragment_code="FRAG-001",
            title="Owner Fragment",
            material="Ceramic",
            color="Brown",
            site=self.site,
            find_spot=self.find_spot,
            created_by=self.owner,
        )
        self.other_fragment = CeramicFragment.objects.create(
            fragment_code="FRAG-002",
            title="Other Fragment",
            material="Ceramic",
            color="Gray",
            site=self.site,
            find_spot=self.find_spot,
            created_by=self.other_field_staff,
        )

        self.owner_image = FragmentImage.objects.create(
            fragment=self.owner_fragment,
            file_path=self._build_image("owner.jpg"),
            caption="Owner image",
            uploaded_by=self.owner,
        )
        self.other_image = FragmentImage.objects.create(
            fragment=self.other_fragment,
            file_path=self._build_image("other.jpg"),
            caption="Other image",
            uploaded_by=self.other_field_staff,
        )

    def _build_image(self, name):
        return SimpleUploadedFile(name, b"fake-image-content", content_type="image/jpeg")

    def _authenticate(self, user):
        self.client.force_authenticate(user=user)

    def test_field_staff_cannot_update_another_users_fragment(self):
        self._authenticate(self.owner)

        response = self.client.patch(
            reverse("fragment-detail", args=[self.other_fragment.id]),
            {"title": "Tampered title"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    def test_field_staff_can_update_own_fragment(self):
        self._authenticate(self.owner)

        response = self.client.patch(
            reverse("fragment-detail", args=[self.owner_fragment.id]),
            {"title": "Updated by owner"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.owner_fragment.refresh_from_db()
        self.assertEqual(self.owner_fragment.title, "Updated by owner")

    def test_field_staff_cannot_delete_fragments(self):
        self._authenticate(self.owner)

        response = self.client.delete(reverse("fragment-detail", args=[self.owner_fragment.id]))

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    def test_admin_and_archaeologist_can_delete_any_fragment(self):
        for user in (self.manager,):
            with self.subTest(user=user.email):
                fragment = CeramicFragment.objects.create(
                    fragment_code=f"DEL-{user.id}",
                    title="Delete me",
                    material="Ceramic",
                    color="Red",
                    site=self.site,
                    find_spot=self.find_spot,
                    created_by=self.other_field_staff,
                )
                self._authenticate(user)
                response = self.client.delete(reverse("fragment-detail", args=[fragment.id]))
                self.assertEqual(response.status_code, status.HTTP_204_NO_CONTENT)
                self.assertFalse(CeramicFragment.objects.filter(id=fragment.id).exists())
                self.client.force_authenticate(user=None)

    def test_reference_manager_permissions_follow_active_site_role(self):
        secondary_site = ExcavationSite.objects.create(
            site_code="SITE-B",
            name="Site B",
        )
        field_membership = SiteMembership.objects.create(
            user=self.manager,
            site=secondary_site,
            role=self.role_field_staff,
            is_active=True,
        )

        self.manager.active_membership = field_membership
        self.manager.save(update_fields=("active_membership", "updated_at"))
        self.manager.refresh_from_db()

        self._authenticate(self.manager)
        denied_response = self.client.delete(
            reverse("fragment-detail", args=[self.other_fragment.id])
        )
        self.assertEqual(denied_response.status_code, status.HTTP_403_FORBIDDEN)

        self.manager.active_membership = self.manager_membership
        self.manager.save(update_fields=("active_membership", "updated_at"))
        self.manager.refresh_from_db()

        allowed_response = self.client.delete(
            reverse("fragment-detail", args=[self.other_fragment.id])
        )
        self.assertEqual(allowed_response.status_code, status.HTTP_204_NO_CONTENT)
        self.assertFalse(
            CeramicFragment.objects.filter(id=self.other_fragment.id).exists()
        )

    def test_field_staff_cannot_update_another_users_image(self):
        self._authenticate(self.owner)

        response = self.client.patch(
            reverse("fragment-image-detail", args=[self.other_image.id]),
            {"caption": "Tampered image"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    def test_field_staff_can_update_own_uploaded_image(self):
        self._authenticate(self.owner)

        response = self.client.patch(
            reverse("fragment-image-detail", args=[self.owner_image.id]),
            {"caption": "Updated image"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.owner_image.refresh_from_db()
        self.assertEqual(self.owner_image.caption, "Updated image")

    def test_field_staff_cannot_delete_images(self):
        self._authenticate(self.owner)

        response = self.client.delete(
            reverse("fragment-image-detail", args=[self.owner_image.id])
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    def test_field_staff_can_update_image_on_owned_fragment(self):
        fragment_owned_image = FragmentImage.objects.create(
            fragment=self.owner_fragment,
            file_path=self._build_image("fragment-owned.jpg"),
            caption="Uploaded by someone else",
            image_order=1,
            uploaded_by=self.other_field_staff,
        )

        self._authenticate(self.owner)
        response = self.client.patch(
            reverse("fragment-image-detail", args=[fragment_owned_image.id]),
            {"caption": "Updated via fragment ownership"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        fragment_owned_image.refresh_from_db()
        self.assertEqual(fragment_owned_image.caption, "Updated via fragment ownership")

    def test_admin_and_archaeologist_can_update_any_fragment(self):
        for user in (self.manager,):
            with self.subTest(user=user.email):
                self._authenticate(user)
                response = self.client.patch(
                    reverse("fragment-detail", args=[self.other_fragment.id]),
                    {"title": f"Updated by {user.email}"},
                    format="json",
                )
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.client.force_authenticate(user=None)

    def test_admin_and_archaeologist_can_update_any_image(self):
        for user in (self.manager,):
            with self.subTest(user=user.email):
                self._authenticate(user)
                response = self.client.patch(
                    reverse("fragment-image-detail", args=[self.other_image.id]),
                    {"caption": f"Updated by {user.email}"},
                    format="json",
                )
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.client.force_authenticate(user=None)

    def test_admin_and_archaeologist_can_delete_any_image(self):
        for user in (self.manager,):
            with self.subTest(user=user.email):
                image = FragmentImage.objects.create(
                    fragment=self.other_fragment,
                    file_path=self._build_image(f"delete-{user.id}.jpg"),
                    caption="Delete me",
                    image_order=1,
                    uploaded_by=self.other_field_staff,
                )
                self._authenticate(user)
                response = self.client.delete(
                    reverse("fragment-image-detail", args=[image.id])
                )
                self.assertEqual(response.status_code, status.HTTP_204_NO_CONTENT)
                self.assertFalse(FragmentImage.objects.filter(id=image.id).exists())
                self.client.force_authenticate(user=None)

    def test_only_reference_manager_can_create_fragment_embedding(self):
        url = reverse("fragment-embedding-list")
        payload = {
            "fragment": str(self.owner_fragment.id),
            "model_name": "unit-test-model",
        }

        self._authenticate(self.owner)
        response = self.client.post(url, payload, format="json")
        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

        for user in (self.manager,):
            with self.subTest(user=user.email):
                self._authenticate(user)
                response = self.client.post(url, payload, format="json")
                self.assertEqual(response.status_code, status.HTTP_201_CREATED)
                self.client.force_authenticate(user=None)

    def test_unauthenticated_users_are_denied_write_access(self):
        self.client.force_authenticate(user=None)

        response = self.client.post(
            reverse("fragment-list"),
            {
                "fragment_code": "FRAG-003",
                "title": "Unauthenticated fragment",
                "material": "Ceramic",
                "color": "Brown",
                "site": str(self.site.id),
                "find_spot": str(self.find_spot.id),
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)
