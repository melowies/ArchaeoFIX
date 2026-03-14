import shutil
import tempfile
from unittest.mock import Mock, patch

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.urls import reverse
from rest_framework import status
from rest_framework.test import APITestCase

from apps.accounts.models import User
from apps.ceramics.models import CeramicFragment, FragmentImage
from apps.fieldwork.models import ExcavationSite, FindSpot
from apps.matching.models import FragmentEmbedding


class PermissionHardeningTests(APITestCase):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls._media_root = tempfile.mkdtemp(prefix="archaeofix-test-media-")
        cls._override = override_settings(MEDIA_ROOT=cls._media_root)
        cls._override.enable()

    @classmethod
    def tearDownClass(cls):
        cls._override.disable()
        shutil.rmtree(cls._media_root, ignore_errors=True)
        super().tearDownClass()

    def setUp(self):
        self.admin_user = User.objects.create_user(
            email="admin@example.com",
            password="testpass123",
            role=User.Role.ADMIN,
        )
        self.archaeologist = User.objects.create_user(
            email="archaeologist@example.com",
            password="testpass123",
            role=User.Role.ARCHAEOLOGIST,
        )
        self.owner = User.objects.create_user(
            email="owner@example.com",
            password="testpass123",
            role=User.Role.FIELD_STAFF,
        )
        self.other_field_staff = User.objects.create_user(
            email="other@example.com",
            password="testpass123",
            role=User.Role.FIELD_STAFF,
        )

        self.site = ExcavationSite.objects.create(name="Site A", code="SITE-A")
        self.find_spot = FindSpot.objects.create(site=self.site, code="FS-001")

        self.owner_fragment = CeramicFragment.objects.create(
            fragment_code="FRAG-001",
            title="Owner Fragment",
            find_spot=self.find_spot,
            created_by=self.owner,
        )
        self.other_fragment = CeramicFragment.objects.create(
            fragment_code="FRAG-002",
            title="Other Fragment",
            find_spot=self.find_spot,
            created_by=self.other_field_staff,
        )

        self.owner_image = FragmentImage.objects.create(
            fragment=self.owner_fragment,
            image=self._build_image("owner.jpg"),
            caption="Owner image",
            uploaded_by=self.owner,
        )
        self.other_image = FragmentImage.objects.create(
            fragment=self.other_fragment,
            image=self._build_image("other.jpg"),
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
        for user in (self.admin_user, self.archaeologist):
            with self.subTest(role=user.role):
                fragment = CeramicFragment.objects.create(
                    fragment_code=f"DEL-{user.role}",
                    title="Delete me",
                    find_spot=self.find_spot,
                    created_by=self.other_field_staff,
                )
                self._authenticate(user)
                response = self.client.delete(reverse("fragment-detail", args=[fragment.id]))
                self.assertEqual(response.status_code, status.HTTP_204_NO_CONTENT)
                self.assertFalse(CeramicFragment.objects.filter(id=fragment.id).exists())
                self.client.force_authenticate(user=None)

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
            image=self._build_image("fragment-owned.jpg"),
            caption="Uploaded by someone else",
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
        for user in (self.admin_user, self.archaeologist):
            with self.subTest(role=user.role):
                self._authenticate(user)
                response = self.client.patch(
                    reverse("fragment-detail", args=[self.other_fragment.id]),
                    {"title": f"Updated by {user.role}"},
                    format="json",
                )
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.client.force_authenticate(user=None)

    def test_admin_and_archaeologist_can_update_any_image(self):
        for user in (self.admin_user, self.archaeologist):
            with self.subTest(role=user.role):
                self._authenticate(user)
                response = self.client.patch(
                    reverse("fragment-image-detail", args=[self.other_image.id]),
                    {"caption": f"Updated by {user.role}"},
                    format="json",
                )
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.client.force_authenticate(user=None)

    def test_admin_and_archaeologist_can_delete_any_image(self):
        for user in (self.admin_user, self.archaeologist):
            with self.subTest(role=user.role):
                image = FragmentImage.objects.create(
                    fragment=self.other_fragment,
                    image=self._build_image(f"delete-{user.role}.jpg"),
                    caption="Delete me",
                    uploaded_by=self.other_field_staff,
                )
                self._authenticate(user)
                response = self.client.delete(
                    reverse("fragment-image-detail", args=[image.id])
                )
                self.assertEqual(response.status_code, status.HTTP_204_NO_CONTENT)
                self.assertFalse(FragmentImage.objects.filter(id=image.id).exists())
                self.client.force_authenticate(user=None)

    @patch("apps.matching.views.queue_fragment_embedding_generation")
    def test_only_admin_and_archaeologist_can_trigger_embedding_generation(self, mock_queue):
        embedding = FragmentEmbedding.objects.create(
            fragment=self.owner_fragment,
            status=FragmentEmbedding.Status.QUEUED,
            model_name="placeholder-backend-pipeline",
            task_id="task-123",
        )
        mock_queue.return_value = (
            Mock(id="task-123"),
            embedding,
        )
        url = reverse("generate-fragment-embedding", args=[self.owner_fragment.id])

        self._authenticate(self.owner)
        response = self.client.post(url, format="json")
        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

        for user in (self.admin_user, self.archaeologist):
            with self.subTest(role=user.role):
                self._authenticate(user)
                response = self.client.post(url, format="json")
                self.assertEqual(response.status_code, status.HTTP_202_ACCEPTED)

    def test_unauthenticated_users_are_denied_write_access(self):
        self.client.force_authenticate(user=None)

        response = self.client.post(
            reverse("fragment-list"),
            {
                "fragment_code": "FRAG-003",
                "title": "Unauthenticated fragment",
                "find_spot": str(self.find_spot.id),
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)
