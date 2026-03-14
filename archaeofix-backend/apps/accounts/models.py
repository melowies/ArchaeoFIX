from django.contrib.auth.models import AbstractUser
from django.db import models

from apps.common.models import BaseModel

from .managers import UserManager


class User(AbstractUser, BaseModel):
    class Role(models.TextChoices):
        ADMIN = "admin", "Admin"
        ARCHAEOLOGIST = "archaeologist", "Archaeologist"
        FIELD_STAFF = "field_staff", "Field Staff"

    username = None
    email = models.EmailField(unique=True)
    role = models.CharField(
        max_length=20,
        choices=Role.choices,
        default=Role.FIELD_STAFF,
        db_index=True,
    )

    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = []

    objects = UserManager()

    class Meta:
        ordering = ("email",)

    def __str__(self):
        return self.email

    @property
    def is_admin_role(self):
        return self.role == self.Role.ADMIN

    @property
    def is_archaeologist_role(self):
        return self.role == self.Role.ARCHAEOLOGIST

    @property
    def is_field_staff_role(self):
        return self.role == self.Role.FIELD_STAFF

    @property
    def can_manage_reference_data(self):
        return self.is_superuser or self.role in {
            self.Role.ADMIN,
            self.Role.ARCHAEOLOGIST,
        }
