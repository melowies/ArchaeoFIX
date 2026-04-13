import uuid
from datetime import timedelta

from django.db import transaction
from django.db.models import DateTimeField
from django.db.models.functions import Coalesce
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from apps.fieldwork.services import get_effective_site_status

from .models import Role, SiteInvitation, SiteMembership, User


INVITABLE_ROLE_NAMES = (
    Role.Name.FIELD_STAFF,
    Role.Name.EXPERT_ARCHAEOLOGIST,
)
DEFAULT_INVITATION_EXPIRATION_DAYS = 14


def get_active_membership_for_user(user):
    if not getattr(user, "is_authenticated", False) or not getattr(user, "pk", None):
        return None

    memberships = (
        SiteMembership.objects.filter(user=user, is_active=True)
        .select_related("role", "site")
        .annotate(
            context_activated_at=Coalesce(
                "activated_at",
                "assigned_at",
                output_field=DateTimeField(),
            )
        )
        .order_by("-context_activated_at", "-assigned_at", "-pk")
    )

    if getattr(user, "active_membership_id", None):
        explicit_membership = memberships.filter(pk=user.active_membership_id).first()
        if explicit_membership is not None:
            return explicit_membership

    return memberships.first()


def get_memberships_for_user(user):
    if not getattr(user, "is_authenticated", False) or not getattr(user, "pk", None):
        return SiteMembership.objects.none()

    return (
        SiteMembership.objects.filter(user=user)
        .select_related("role", "site", "invited_by")
        .annotate(
            context_activated_at=Coalesce(
                "activated_at",
                "assigned_at",
                output_field=DateTimeField(),
            )
        )
        .order_by("-is_active", "-context_activated_at", "-assigned_at", "-pk")
    )


def get_membership_switch_block_reason(membership):
    if not membership.is_active:
        return "Only active memberships can be selected."

    site_status = get_effective_site_status(membership.site)
    if site_status == membership.site.Status.PENDING_APPROVAL:
        return "Pending approval sites cannot be selected."
    if site_status == membership.site.Status.EXPIRED:
        return "Expired sites cannot be selected."

    return None


def can_switch_to_membership(membership):
    return get_membership_switch_block_reason(membership) is None


def switch_active_membership(user, membership):
    if not getattr(user, "is_authenticated", False) or not getattr(user, "pk", None):
        raise PermissionDenied("Authentication is required to switch sites.")

    if membership.user_id != user.id:
        raise PermissionDenied("You can only switch to your own site memberships.")

    block_reason = get_membership_switch_block_reason(membership)
    if block_reason is not None:
        raise ValidationError({"membership_id": block_reason})

    user.active_membership = membership
    user.save(update_fields=("active_membership", "updated_at"))
    return membership


def get_invitable_role(role_name):
    if role_name not in INVITABLE_ROLE_NAMES:
        raise ValidationError(
            {"role": "Only FIELD_STAFF and EXPERT_ARCHAEOLOGIST roles can be assigned."}
        )

    try:
        return Role.objects.get(name=role_name)
    except Role.DoesNotExist as exc:
        raise ValidationError({"role": "Selected role does not exist."}) from exc


def require_active_supervisor_membership(user, site=None):
    active_membership = get_active_membership_for_user(user)
    if active_membership is None or active_membership.role.name != Role.Name.SUPERVISOR:
        raise PermissionDenied("Only the active site supervisor can perform this action.")

    if site is not None and active_membership.site_id != site.id:
        raise PermissionDenied(
            "You can only manage onboarding for your active supervisor site."
        )

    return active_membership


def require_active_expert_membership(user, site=None):
    active_membership = get_active_membership_for_user(user)
    if (
        active_membership is None
        or active_membership.role.name != Role.Name.EXPERT_ARCHAEOLOGIST
    ):
        raise PermissionDenied(
            "Only the active site expert archaeologist can perform this action."
        )

    if site is not None and active_membership.site_id != site.id:
        raise PermissionDenied(
            "You can only manage expert review for your active expert site."
        )

    return active_membership


def require_active_field_staff_membership(user, site=None):
    active_membership = get_active_membership_for_user(user)
    if active_membership is None or active_membership.role.name != Role.Name.FIELD_STAFF:
        raise PermissionDenied("Only active field staff can perform this action.")

    if site is not None and active_membership.site_id != site.id:
        raise PermissionDenied(
            "You can only manage field records for your active field site."
        )

    return active_membership


def expire_pending_invitations(queryset=None):
    pending_queryset = queryset if queryset is not None else SiteInvitation.objects.all()
    return pending_queryset.filter(
        status=SiteInvitation.Status.PENDING,
        expires_at__lte=timezone.now(),
    ).update(status=SiteInvitation.Status.EXPIRED)


def create_site_invitation(invited_by, site, role_name, email, team=None, message=""):
    require_active_supervisor_membership(invited_by, site)

    if get_effective_site_status(site) != site.Status.ACTIVE:
        raise ValidationError({"site_id": "Invitations can only be created for ACTIVE sites."})

    role = get_invitable_role(role_name)
    normalized_email = email.strip().lower()

    expire_pending_invitations(
        SiteInvitation.objects.filter(
            site=site,
            email__iexact=normalized_email,
            role=role,
        )
    )

    if SiteInvitation.objects.filter(
        site=site,
        email__iexact=normalized_email,
        role=role,
        status=SiteInvitation.Status.PENDING,
    ).exists():
        raise ValidationError(
            {
                "email": (
                    "A pending invitation already exists for this email and role at the selected site."
                )
            }
        )

    existing_user = User.objects.filter(email__iexact=normalized_email).first()
    if existing_user and SiteMembership.objects.filter(
        user=existing_user,
        site=site,
        is_active=True,
    ).exists():
        raise ValidationError(
            {"email": "This user already has an active membership for the selected site."}
        )

    invitation = SiteInvitation(
        site=site,
        email=normalized_email,
        role=role,
        invited_by=invited_by,
        status=SiteInvitation.Status.PENDING,
        expires_at=timezone.now() + timedelta(days=DEFAULT_INVITATION_EXPIRATION_DAYS),
        team=team,
        message=message,
    )
    invitation.full_clean()
    invitation.save()
    return invitation


def _get_invitation_from_token(token):
    try:
        normalized_token = uuid.UUID(str(token))
    except (TypeError, ValueError, AttributeError) as exc:
        raise ValidationError({"token": "Invalid invitation token."}) from exc

    try:
        return SiteInvitation.objects.select_related(
            "site",
            "role",
            "invited_by",
            "accepted_by",
            "team",
        ).get(token=normalized_token)
    except SiteInvitation.DoesNotExist as exc:
        raise ValidationError({"token": "Invalid invitation token."}) from exc


def accept_site_invitation(accepted_by, token):
    invitation = _get_invitation_from_token(token)
    expire_pending_invitations(SiteInvitation.objects.filter(pk=invitation.pk))
    invitation.refresh_from_db()

    if invitation.status == SiteInvitation.Status.EXPIRED:
        raise ValidationError({"token": "This invitation has expired."})
    if invitation.status == SiteInvitation.Status.CANCELLED:
        raise ValidationError({"token": "This invitation has been cancelled."})
    if invitation.status == SiteInvitation.Status.ACCEPTED:
        raise ValidationError({"token": "This invitation has already been accepted."})
    if get_effective_site_status(invitation.site) != invitation.site.Status.ACTIVE:
        raise ValidationError(
            {"token": "This invitation can only be accepted for an ACTIVE site."}
        )
    if accepted_by.email.strip().lower() != invitation.email.lower():
        raise ValidationError({"token": "This invitation is intended for a different email."})

    with transaction.atomic():
        invitation = SiteInvitation.objects.select_for_update().get(pk=invitation.pk)

        if invitation.status == SiteInvitation.Status.EXPIRED:
            raise ValidationError({"token": "This invitation has expired."})
        if invitation.status == SiteInvitation.Status.CANCELLED:
            raise ValidationError({"token": "This invitation has been cancelled."})
        if invitation.status == SiteInvitation.Status.ACCEPTED:
            raise ValidationError({"token": "This invitation has already been accepted."})
        if get_effective_site_status(invitation.site) != invitation.site.Status.ACTIVE:
            raise ValidationError(
                {"token": "This invitation can only be accepted for an ACTIVE site."}
            )

        now = timezone.now()
        membership, created = SiteMembership.objects.get_or_create(
            user=accepted_by,
            site=invitation.site,
            defaults={
                "role": invitation.role,
                "invited_by": invitation.invited_by,
                "is_active": True,
                "assigned_at": now,
                "activated_at": now,
                "deactivated_at": None,
            },
        )

        if not created:
            membership.role = invitation.role
            membership.invited_by = invitation.invited_by
            membership.is_active = True
            membership.activated_at = now
            membership.deactivated_at = None
            membership.save(
                update_fields=(
                    "role",
                    "invited_by",
                    "is_active",
                    "activated_at",
                    "deactivated_at",
                    "updated_at",
                )
            )

        invitation.status = SiteInvitation.Status.ACCEPTED
        invitation.accepted_at = now
        invitation.accepted_by = accepted_by
        invitation.full_clean()
        invitation.save(
            update_fields=("status", "accepted_at", "accepted_by", "updated_at")
        )

        accepted_by.active_membership = membership
        accepted_by.save(update_fields=("active_membership", "updated_at"))

    membership.refresh_from_db()
    invitation.refresh_from_db()
    return invitation, membership


def cancel_site_invitation(cancelled_by, invitation):
    expire_pending_invitations(SiteInvitation.objects.filter(pk=invitation.pk))
    invitation.refresh_from_db()

    if invitation.status != SiteInvitation.Status.PENDING:
        raise ValidationError({"status": "Only pending invitations can be cancelled."})

    with transaction.atomic():
        invitation = SiteInvitation.objects.select_for_update().get(pk=invitation.pk)
        require_active_supervisor_membership(cancelled_by, invitation.site)

        if invitation.status != SiteInvitation.Status.PENDING:
            raise ValidationError({"status": "Only pending invitations can be cancelled."})

        invitation.status = SiteInvitation.Status.CANCELLED
        invitation.full_clean()
        invitation.save(update_fields=("status", "updated_at"))

    invitation.refresh_from_db()
    return invitation


def update_site_membership_role(updated_by, membership, role_name):
    require_active_supervisor_membership(updated_by, membership.site)

    if get_effective_site_status(membership.site) != membership.site.Status.ACTIVE:
        raise ValidationError({"role": "Roles can only be updated for ACTIVE sites."})

    role = get_invitable_role(role_name)
    membership.role = role
    membership.save(update_fields=("role", "updated_at"))
    membership.refresh_from_db()
    return membership
