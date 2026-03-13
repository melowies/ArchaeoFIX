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
