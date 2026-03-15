from django.contrib.auth.base_user import AbstractBaseUser
from django.contrib.auth.models import PermissionsMixin
from django.db import models
from django.utils import timezone

from apps.common.models import BaseModel

from .managers import UserManager


class Role(BaseModel):
    class Name(models.TextChoices):
        FIELD_STAFF = "FIELD_STAFF", "Field Staff"
        EXPERT_ARCHAEOLOGIST = "EXPERT_ARCHAEOLOGIST", "Expert Archaeologist"
        SUPERVISOR = "SUPERVISOR", "Supervisor"

    name = models.CharField(max_length=50, choices=Name.choices, unique=True)
    description = models.TextField(blank=True)

    class Meta:
        ordering = ("name",)

    def __str__(self):
        return self.name


class User(AbstractBaseUser, PermissionsMixin, BaseModel):
    full_name = models.CharField(max_length=150)
    email = models.EmailField(unique=True)
    password = models.CharField(max_length=128, db_column="password_hash")
    is_active = models.BooleanField(default=True, db_index=True)

    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = ["full_name"]

    objects = UserManager()

    class Meta:
        ordering = ("email",)

    def __str__(self):
        return self.email

    @property
    def is_staff(self):
        # Keep admin access working without storing a dedicated is_staff column.
        return self.is_superuser

    @property
    def can_manage_reference_data(self):
        if self.is_superuser:
            return True

        return self.site_memberships.filter(
            is_active=True,
            role__name__in=(Role.Name.EXPERT_ARCHAEOLOGIST, Role.Name.SUPERVISOR),
        ).exists()


class SiteMembership(BaseModel):
    user = models.ForeignKey(
        "accounts.User",
        related_name="site_memberships",
        on_delete=models.CASCADE,
    )
    site = models.ForeignKey(
        "fieldwork.ExcavationSite",
        related_name="site_memberships",
        on_delete=models.CASCADE,
    )
    role = models.ForeignKey(
        "accounts.Role",
        related_name="site_memberships",
        on_delete=models.PROTECT,
    )
    is_active = models.BooleanField(default=True)
    assigned_at = models.DateTimeField(default=timezone.now)

    class Meta:
        ordering = ("site__name", "user__email")
        constraints = [
            models.UniqueConstraint(
                fields=("user", "site"),
                name="unique_site_membership_user_site",
            )
        ]

    def __str__(self):
        return f"{self.user.email} @ {self.site.site_code} ({self.role.name})"
