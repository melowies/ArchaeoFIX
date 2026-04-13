import uuid

from django.contrib.auth.base_user import AbstractBaseUser
from django.contrib.auth.models import PermissionsMixin
from django.core.exceptions import ValidationError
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
    active_membership = models.ForeignKey(
        "accounts.SiteMembership",
        related_name="+",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )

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
    def active_site_membership(self):
        from .services import get_active_membership_for_user

        return get_active_membership_for_user(self)

    @property
    def active_role_name(self):
        membership = self.active_site_membership
        if membership is None:
            return None
        return membership.role.name

    @property
    def can_manage_reference_data(self):
        if self.is_superuser:
            return True

        return self.active_role_name in (
            Role.Name.EXPERT_ARCHAEOLOGIST,
            Role.Name.SUPERVISOR,
        )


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
    invited_by = models.ForeignKey(
        "accounts.User",
        related_name="invited_site_memberships",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    is_active = models.BooleanField(default=True)
    assigned_at = models.DateTimeField(default=timezone.now)
    activated_at = models.DateTimeField(null=True, blank=True)
    deactivated_at = models.DateTimeField(null=True, blank=True)
    assignment_label = models.CharField(max_length=255, blank=True)
    summary = models.CharField(max_length=255, blank=True)
    responsibilities_notes = models.TextField(blank=True)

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


class SiteInvitation(BaseModel):
    class Status(models.TextChoices):
        PENDING = "PENDING", "Pending"
        ACCEPTED = "ACCEPTED", "Accepted"
        EXPIRED = "EXPIRED", "Expired"
        CANCELLED = "CANCELLED", "Cancelled"

    site = models.ForeignKey(
        "fieldwork.ExcavationSite",
        related_name="invitations",
        on_delete=models.CASCADE,
    )
    email = models.EmailField(db_index=True)
    role = models.ForeignKey(
        "accounts.Role",
        related_name="site_invitations",
        on_delete=models.PROTECT,
    )
    invited_by = models.ForeignKey(
        "accounts.User",
        related_name="sent_site_invitations",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    status = models.CharField(
        max_length=20,
        choices=Status.choices,
        default=Status.PENDING,
        db_index=True,
    )
    token = models.UUIDField(default=uuid.uuid4, unique=True, editable=False)
    expires_at = models.DateTimeField(db_index=True)
    accepted_at = models.DateTimeField(null=True, blank=True)
    accepted_by = models.ForeignKey(
        "accounts.User",
        related_name="accepted_site_invitations",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    team = models.ForeignKey(
        "fieldwork.Team",
        related_name="site_invitations",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
    )
    message = models.TextField(blank=True)

    class Meta:
        ordering = ("-created_at", "site__name", "email")
        indexes = [
            models.Index(fields=("site", "status"), name="accounts_inv_site_status_idx"),
            models.Index(
                fields=("email", "status"),
                name="accounts_inv_email_status_idx",
            ),
        ]
        constraints = [
            models.UniqueConstraint(
                fields=("site", "email", "role"),
                condition=models.Q(status="PENDING"),
                name="unique_pending_site_invitation",
            )
        ]

    def clean(self):
        if self.team_id and self.site_id and self.team.site_id != self.site_id:
            raise ValidationError("Selected team must belong to the same site as the invitation.")

        if self.status == self.Status.ACCEPTED and not self.accepted_at:
            raise ValidationError("accepted_at is required when an invitation is accepted.")

        if self.status == self.Status.ACCEPTED and not self.accepted_by_id:
            raise ValidationError("accepted_by is required when an invitation is accepted.")

        if self.accepted_at and self.status != self.Status.ACCEPTED:
            raise ValidationError("accepted_at can only be set for accepted invitations.")

        if self.accepted_by_id and self.status != self.Status.ACCEPTED:
            raise ValidationError("accepted_by can only be set for accepted invitations.")

        if self.accepted_by_id and self.accepted_by.email.lower() != self.email.lower():
            raise ValidationError("accepted_by must match the invited email address.")

    def __str__(self):
        return f"{self.email} -> {self.site.site_code} ({self.status})"
