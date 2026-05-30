from collections import Counter, defaultdict

from django.db import transaction
from django.db.models import Count, Q
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import Role, SiteInvitation, SiteMembership
from apps.accounts.serializers import AuthSessionSerializer
from apps.accounts.services import (
    can_switch_to_membership,
    create_site_invitation,
    expire_pending_invitations,
    get_active_membership_for_user,
    get_membership_switch_block_reason,
    get_memberships_for_user,
    require_active_supervisor_membership,
    switch_active_membership,
    update_site_membership_role,
)
from apps.ceramics.models import CeramicFragment
from apps.fieldwork.models import PermitRenewalRequest, QrTag, WorkUnit, WorkUnitAssignment
from apps.fieldwork.services import get_effective_site_status

from .supervisor_serializers import (
    AssignMembersSerializer,
    CurrentSiteInvitationCreateSerializer,
    CurrentSiteUnitCreateSerializer,
    CurrentSiteUnitUpdateSerializer,
    PermitRenewalRequestCreateSerializer,
    PermitUploadSerializer,
    SiteSwitchRequestSerializer,
    TeamMemberUpdateSerializer,
    UnassignMemberSerializer,
)


def _labelize(value):
    return value.replace("_", " ").title() if value else ""


def _role_label(role_name):
    return {
        Role.Name.FIELD_STAFF: "Field Staff",
        Role.Name.EXPERT_ARCHAEOLOGIST: "Expert Archaeologist",
        Role.Name.SUPERVISOR: "Supervisor",
    }.get(role_name, _labelize(role_name))


def _assignment_role_label(role_name):
    return {
        WorkUnitAssignment.AssignmentRole.FIELD_STAFF: "Field Staff",
        WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST: "Responsible Archaeologist",
        WorkUnitAssignment.AssignmentRole.SUPERVISOR: "Supervisor",
    }.get(role_name, _labelize(role_name))


def _initials_for_user(user):
    parts = [part for part in user.full_name.strip().split() if part]
    if not parts:
        email_name = user.email.split("@", 1)[0].replace(".", " ").replace("_", " ")
        parts = [part for part in email_name.split() if part]
    initials = "".join(part[0].upper() for part in parts[:2])
    return initials or user.email[:2].upper()


def _sync_unit_qr_tag(unit):
    qr_tag = (
        QrTag.objects.filter(
            site=unit.site,
            target_type=QrTag.TargetType.UNIT,
            work_unit=unit,
        )
        .order_by("id")
        .first()
    )
    if qr_tag is None:
        qr_tag = QrTag(
            site=unit.site,
            work_unit=unit,
            target_type=QrTag.TargetType.UNIT,
        )

    qr_tag.context_locus = None
    qr_tag.find_spot = None
    qr_tag.qr_value = unit.qr_value
    qr_tag.label = unit.unit_code
    qr_tag.description = unit.title or unit.description or ""
    qr_tag.is_active = unit.status != WorkUnit.Status.ARCHIVED
    qr_tag.full_clean()
    qr_tag.save()
    return qr_tag


def _absolute_file_url(request, file_field):
    if not file_field:
        return None
    try:
        return request.build_absolute_uri(file_field.url)
    except Exception:
        return None


def _serialize_site(site, request):
    status = get_effective_site_status(site)
    return {
        "id": site.id,
        "site_code": site.site_code,
        "name": site.name,
        "description": site.description,
        "status": status,
        "status_label": _labelize(status),
        "permit_number": site.permit_number,
        "permit_start_date": site.permit_start_date,
        "permit_end_date": site.permit_end_date,
        "permit_file_url": _absolute_file_url(request, site.permit_file),
        "is_permit_expiring_soon": site.is_permit_expiring_soon,
        "updated_at": site.updated_at,
    }


def _permit_info_line(site):
    status = get_effective_site_status(site)
    if status == site.Status.PENDING_APPROVAL:
        return "Awaiting administrative confirmation"
    if site.permit_end_date:
        if status == site.Status.EXPIRED:
            return f"Permit expired on {site.permit_end_date.isoformat()}"
        return f"Permit valid until {site.permit_end_date.isoformat()}"
    return "Permit details not available"


def _serialize_membership_context(membership, request, *, is_current=False):
    site = membership.site
    status = get_effective_site_status(site)
    can_switch_to = can_switch_to_membership(membership)
    return {
        "id": membership.id,
        "role": membership.role.name,
        "role_label": _role_label(membership.role.name),
        "is_supervisor": membership.role.name == Role.Name.SUPERVISOR,
        "is_active": membership.is_active,
        "assignment_label": membership.assignment_label,
        "summary": membership.summary,
        "responsibilities_notes": membership.responsibilities_notes,
        "assigned_at": membership.assigned_at,
        "activated_at": membership.activated_at,
        "deactivated_at": membership.deactivated_at,
        "is_current_site": is_current,
        "can_switch_to": can_switch_to,
        "switch_block_reason": (
            None if can_switch_to else get_membership_switch_block_reason(membership)
        ),
        "permit_info": _permit_info_line(site),
        "site": {
            "id": site.id,
            "site_code": site.site_code,
            "name": site.name,
            "status": status,
            "status_label": _labelize(status),
            "permit_expires_at": site.permit_end_date,
        },
    }


def _serialize_user(user):
    return {
        "id": user.id,
        "full_name": user.full_name,
        "email": user.email,
        "initials": _initials_for_user(user),
    }


def _default_member_summary(role_name):
    return {
        Role.Name.SUPERVISOR: "Coordinates permits, team planning, and excavation oversight.",
        Role.Name.EXPERT_ARCHAEOLOGIST: "Reviews finds, diagnostics, and specialist interpretation.",
        Role.Name.FIELD_STAFF: "Supports trench recording, logging, and day-to-day field activity.",
    }.get(role_name, "")


def _default_responsibility_note(role_name, site_name):
    return {
        Role.Name.SUPERVISOR: f"Oversees site operations, permit context, and team coordination for {site_name}.",
        Role.Name.EXPERT_ARCHAEOLOGIST: f"Provides specialist review and archaeological interpretation for {site_name}.",
        Role.Name.FIELD_STAFF: f"Handles field documentation, recording, and operational support at {site_name}.",
    }.get(role_name, "")


def _serialize_assigned_unit(unit):
    return {
        "id": unit.id,
        "unit_code": unit.unit_code,
        "title": unit.title,
        "status": unit.status,
        "status_label": _labelize(unit.status),
    }


def _serialize_team_member(membership, assigned_units):
    site_status = get_effective_site_status(membership.site)
    assigned_unit_label = membership.assignment_label
    if not assigned_unit_label:
        if assigned_units:
            assigned_unit_label = ", ".join(unit.unit_code for unit in assigned_units[:2])
            if len(assigned_units) > 2:
                assigned_unit_label = f"{assigned_unit_label} +{len(assigned_units) - 2} more"
        else:
            assigned_unit_label = "Unassigned"

    return {
        "id": membership.id,
        "user": _serialize_user(membership.user),
        "role": membership.role.name,
        "role_label": _role_label(membership.role.name),
        "status": site_status,
        "status_label": _labelize(site_status),
        "assignment_label": assigned_unit_label,
        "summary": membership.summary or _default_member_summary(membership.role.name),
        "responsibilities_notes": (
            membership.responsibilities_notes
            or _default_responsibility_note(membership.role.name, membership.site.name)
        ),
        "assigned_units_count": len(assigned_units),
        "assigned_units": [_serialize_assigned_unit(unit) for unit in assigned_units],
        "assigned_at": membership.assigned_at,
        "activated_at": membership.activated_at,
        "invited_by_email": membership.invited_by.email if membership.invited_by else None,
    }


def _serialize_invitation(invitation):
    return {
        "id": invitation.id,
        "email": invitation.email,
        "role": invitation.role.name,
        "role_label": _role_label(invitation.role.name),
        "status": invitation.status,
        "status_label": _labelize(invitation.status),
        "team_name": invitation.team.name if invitation.team else None,
        "message": invitation.message,
        "invited_by_email": invitation.invited_by.email if invitation.invited_by else None,
        "accepted_by_email": invitation.accepted_by.email if invitation.accepted_by else None,
        "expires_at": invitation.expires_at,
        "accepted_at": invitation.accepted_at,
        "created_at": invitation.created_at,
    }


def _serialize_unit_geometry_fields(unit):
    boundary_points = []
    for point in unit.boundary_points or []:
        if not isinstance(point, dict):
            continue
        latitude = point.get("latitude", point.get("lat"))
        longitude = point.get("longitude", point.get("lng"))
        if latitude is None or longitude is None:
            continue
        boundary_points.append(
            {
                "latitude": float(latitude),
                "longitude": float(longitude),
            }
        )

    return {
        "center_latitude": (
            float(unit.center_latitude)
            if unit.center_latitude is not None
            else None
        ),
        "center_longitude": (
            float(unit.center_longitude)
            if unit.center_longitude is not None
            else None
        ),
        "boundary_points": boundary_points,
        "has_geometry": (
            unit.center_latitude is not None
            and unit.center_longitude is not None
        )
        or bool(boundary_points),
    }


def _serialize_unit_list_item(unit, fragment_count, assigned_member_count):
    return {
        "id": unit.id,
        "unit_code": unit.unit_code,
        "title": unit.title,
        "description": unit.description,
        "status": unit.status,
        "status_label": _labelize(unit.status),
        "team_name": unit.team.name,
        "fragment_count": fragment_count,
        "assigned_member_count": assigned_member_count,
        "sector": unit.sector,
        "trench": unit.trench,
        "layer": unit.layer,
        "context_code": unit.context_code,
        "location_label": f"{unit.sector} | Trench {unit.trench} | Layer {unit.layer}",
        **_serialize_unit_geometry_fields(unit),
    }


def _serialize_unit_team_option(team):
    return {
        "id": team.id,
        "name": team.name,
    }


def _default_assignment_role_for_membership(membership):
    return {
        Role.Name.SUPERVISOR: WorkUnitAssignment.AssignmentRole.SUPERVISOR,
        Role.Name.EXPERT_ARCHAEOLOGIST: WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
        Role.Name.FIELD_STAFF: WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
    }[membership.role.name]


def _default_assignment_note(assignment_role, unit):
    return {
        WorkUnitAssignment.AssignmentRole.SUPERVISOR: f"Assigned as supervisor for {unit.title}.",
        WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST: (
            f"Assigned as responsible archaeologist for {unit.title}."
        ),
        WorkUnitAssignment.AssignmentRole.FIELD_STAFF: f"Assigned to field operations in {unit.title}.",
    }.get(assignment_role, f"Assigned within {unit.title}.")


def _serialize_fragment(fragment):
    created_by = fragment.created_by.full_name or fragment.created_by.email
    return {
        "id": fragment.id,
        "fragment_code": fragment.fragment_code,
        "title": fragment.title,
        "status": fragment.status,
        "status_label": _labelize(fragment.status),
        "created_at": fragment.created_at,
        "created_by": created_by,
        "summary": f"{fragment.fragment_code} | {fragment.title}",
        "detail": f"{_labelize(fragment.status)} by {created_by}",
    }


def _serialize_assigned_member(assignment, membership, unit):
    return {
        "membership_id": membership.id if membership else None,
        "assignment_id": assignment.id,
        "assignment_role": assignment.assignment_role,
        "assignment_role_label": _assignment_role_label(assignment.assignment_role),
        "assignment_note": _default_assignment_note(assignment.assignment_role, unit),
        "assigned_at": assignment.assigned_at,
        "user": _serialize_user(assignment.user),
        "role": membership.role.name if membership else assignment.assignment_role,
        "role_label": _role_label(membership.role.name) if membership else _assignment_role_label(assignment.assignment_role),
    }


def _site_permissions(membership):
    site_status = get_effective_site_status(membership.site)
    is_supervisor = membership.role.name == Role.Name.SUPERVISOR
    is_mutable_site = site_status == membership.site.Status.ACTIVE
    return {
        "can_switch_site": True,
        "can_manage_team": is_supervisor and is_mutable_site,
        "can_manage_units": is_supervisor and is_mutable_site,
        "can_invite_members": is_supervisor and is_mutable_site,
        "can_upload_permit": is_supervisor,
        "can_request_permit_renewal": is_supervisor
        and site_status
        not in (
            membership.site.Status.PENDING_APPROVAL,
            membership.site.Status.REJECTED,
        ),
    }


def _current_membership_or_403(user):
    membership = get_active_membership_for_user(user)
    if membership is None:
        raise PermissionDenied("No active site context is available for this account.")
    return membership


def _require_mutable_site(site):
    if get_effective_site_status(site) != site.Status.ACTIVE:
        raise ValidationError({"site": "This action is only available for ACTIVE sites."})


def _membership_assignments_for_site(site):
    assignments_by_user_id = defaultdict(list)
    assignments = (
        WorkUnitAssignment.objects.filter(work_unit__site=site, is_active=True)
        .select_related("work_unit")
        .order_by("work_unit__unit_code")
    )
    for assignment in assignments:
        assignments_by_user_id[assignment.user_id].append(assignment.work_unit)
    return assignments_by_user_id


def _build_team_payload(membership, request):
    site = membership.site
    memberships = list(
        SiteMembership.objects.filter(site=site, is_active=True)
        .select_related("user", "role", "invited_by")
        .order_by("role__name", "user__full_name", "user__email")
    )
    assignments_by_user_id = _membership_assignments_for_site(site)
    role_counts = Counter(membership.role.name for membership in memberships)

    return {
        "site": _serialize_site(site, request),
        "permissions": _site_permissions(membership),
        "summary": {
            "total_members": len(memberships),
            "supervisors": role_counts.get(Role.Name.SUPERVISOR, 0),
            "field_staff": role_counts.get(Role.Name.FIELD_STAFF, 0),
            "expert_archaeologists": role_counts.get(Role.Name.EXPERT_ARCHAEOLOGIST, 0),
        },
        "members": [
            _serialize_team_member(
                membership,
                assignments_by_user_id.get(membership.user_id, []),
            )
            for membership in memberships
        ],
    }


def _build_unit_detail_payload(membership, unit, request):
    site = membership.site
    memberships = list(
        SiteMembership.objects.filter(site=site, is_active=True)
        .select_related("user", "role")
        .order_by("user__full_name", "user__email")
    )
    memberships_by_user_id = {membership.user_id: membership for membership in memberships}
    assignments = list(
        WorkUnitAssignment.objects.filter(work_unit=unit, is_active=True)
        .select_related("user")
        .order_by("assignment_role", "user__full_name", "user__email")
    )
    fragments = list(
        CeramicFragment.objects.filter(work_unit=unit)
        .select_related("created_by", "current_reviewer")
        .order_by("-created_at")[:6]
    )
    assigned_user_ids = {assignment.user_id for assignment in assignments}

    return {
        "site": _serialize_site(site, request),
        "permissions": _site_permissions(membership),
        "unit": {
            "id": unit.id,
            "unit_code": unit.unit_code,
            "title": unit.title,
            "description": unit.description,
            "status": unit.status,
            "status_label": _labelize(unit.status),
            "team_name": unit.team.name,
            "sector": unit.sector,
            "trench": unit.trench,
            "layer": unit.layer,
            "context_code": unit.context_code,
            "qr_value": unit.qr_value,
            **_serialize_unit_geometry_fields(unit),
            "fragment_count": unit.fragments.count(),
            "assigned_member_count": len(assignments),
            "assigned_team": [
                _serialize_assigned_member(
                    assignment,
                    memberships_by_user_id.get(assignment.user_id),
                    unit,
                )
                for assignment in assignments
            ],
            "recent_fragments": [_serialize_fragment(fragment) for fragment in fragments],
        },
        "available_members": [
            {
                "membership_id": membership.id,
                "role": membership.role.name,
                "role_label": _role_label(membership.role.name),
                "is_assigned_here": membership.user_id in assigned_user_ids,
                "user": _serialize_user(membership.user),
            }
            for membership in memberships
        ],
    }


def _build_settings_payload(membership, request):
    site = membership.site
    latest_renewal_request = (
        site.permit_renewal_requests.select_related("requested_by").first()
    )
    permit_status = get_effective_site_status(site)
    permit_payload = {
        "permit_number": site.permit_number,
        "permit_start_date": site.permit_start_date,
        "permit_end_date": site.permit_end_date,
        "permit_file_url": _absolute_file_url(request, site.permit_file),
        "status": permit_status,
        "status_label": _labelize(permit_status),
        "is_permit_expiring_soon": site.is_permit_expiring_soon,
        "latest_renewal_request": (
            {
                "id": latest_renewal_request.id,
                "status": latest_renewal_request.status,
                "status_label": _labelize(latest_renewal_request.status),
                "note": latest_renewal_request.note,
                "requested_by": latest_renewal_request.requested_by.full_name,
                "created_at": latest_renewal_request.created_at,
                "supporting_file_url": _absolute_file_url(
                    request,
                    latest_renewal_request.supporting_file,
                ),
            }
            if latest_renewal_request is not None
            else None
        ),
    }

    return {
        "active_membership": _serialize_membership_context(
            membership,
            request,
            is_current=True,
        ),
        "site": _serialize_site(site, request),
        "permit": permit_payload,
        "permissions": _site_permissions(membership),
    }


def _build_dashboard_payload(membership, request):
    site = membership.site
    expire_pending_invitations(SiteInvitation.objects.filter(site=site))
    team_memberships = SiteMembership.objects.filter(site=site, is_active=True)
    invitations = SiteInvitation.objects.filter(site=site)
    units = site.work_units.all()

    unit_status_counts = Counter(units.values_list("status", flat=True))
    assigned_units_count = units.filter(assignments__is_active=True).distinct().count()
    team_role_counts = Counter(team_memberships.values_list("role__name", flat=True))

    site_status = get_effective_site_status(site)
    if site_status == site.Status.ACTIVE:
        quick_overview_text = (
            f"{site.name} is active with {team_memberships.count()} team members, "
            f"{unit_status_counts.get(WorkUnit.Status.ACTIVE, 0)} active units and "
            f"{invitations.filter(status=SiteInvitation.Status.PENDING).count()} pending invitations."
        )
    elif site_status == site.Status.PENDING_APPROVAL:
        quick_overview_text = (
            f"{site.name} is awaiting approval. Team and unit data remain visible, "
            "but invitation and unit updates stay restricted until the permit is active."
        )
    else:
        quick_overview_text = (
            f"{site.name} currently has an expired permit. Historical team, unit, and fragment "
            "activity remain available for review while operational actions are limited."
        )

    return {
        "active_membership": _serialize_membership_context(
            membership,
            request,
            is_current=True,
        ),
        "active_site": _serialize_site(site, request),
        "permit_summary": {
            "permit_number": site.permit_number,
            "permit_start_date": site.permit_start_date,
            "permit_end_date": site.permit_end_date,
            "status": site_status,
            "status_label": _labelize(site_status),
            "is_permit_expiring_soon": site.is_permit_expiring_soon,
        },
        "snapshot": {
            "team_members": team_memberships.count(),
            "pending_invitations": invitations.filter(status=SiteInvitation.Status.PENDING).count(),
            "accepted_invitations": invitations.filter(status=SiteInvitation.Status.ACCEPTED).count(),
            "expired_invitations": invitations.filter(status=SiteInvitation.Status.EXPIRED).count(),
            "units_total": units.count(),
            "active_units": unit_status_counts.get(WorkUnit.Status.ACTIVE, 0),
            "in_review_units": unit_status_counts.get(WorkUnit.Status.IN_REVIEW, 0),
            "archived_units": unit_status_counts.get(WorkUnit.Status.ARCHIVED, 0),
            "assigned_units": assigned_units_count,
            "field_staff": team_role_counts.get(Role.Name.FIELD_STAFF, 0),
            "expert_archaeologists": team_role_counts.get(Role.Name.EXPERT_ARCHAEOLOGIST, 0),
            "supervisors": team_role_counts.get(Role.Name.SUPERVISOR, 0),
        },
        "quick_overview_text": quick_overview_text,
    }


class SupervisorDashboardView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        return Response(_build_dashboard_payload(membership, request))


class SiteMembershipsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        active_membership = get_active_membership_for_user(request.user)
        memberships = list(get_memberships_for_user(request.user))
        current_membership_id = active_membership.id if active_membership else None

        return Response(
            {
                "user_email": request.user.email,
                "active_membership_id": current_membership_id,
                "memberships": [
                    _serialize_membership_context(
                        membership,
                        request,
                        is_current=membership.id == current_membership_id,
                    )
                    for membership in memberships
                ],
            }
        )


class SiteSwitchView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, *args, **kwargs):
        serializer = SiteSwitchRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        membership = get_object_or_404(
            get_memberships_for_user(request.user),
            pk=serializer.validated_data["membership_id"],
        )
        switch_active_membership(request.user, membership)
        request.user.refresh_from_db()

        current_membership = get_active_membership_for_user(request.user)
        memberships = list(get_memberships_for_user(request.user))
        return Response(
            AuthSessionSerializer(
                request.user,
                context={
                    "active_membership": current_membership,
                    "memberships": memberships,
                },
            ).data
        )


class CurrentSiteTeamView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        return Response(_build_team_payload(membership, request))


class CurrentSiteInvitationsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        site = membership.site
        expire_pending_invitations(SiteInvitation.objects.filter(site=site))
        invitations = list(
            SiteInvitation.objects.filter(site=site)
            .select_related("role", "team", "invited_by", "accepted_by")
            .order_by("-created_at", "email")
        )
        summary = Counter(invitation.status for invitation in invitations)

        return Response(
            {
                "site": _serialize_site(site, request),
                "permissions": _site_permissions(membership),
                "summary": {
                    "total": len(invitations),
                    "pending": summary.get(SiteInvitation.Status.PENDING, 0),
                    "accepted": summary.get(SiteInvitation.Status.ACCEPTED, 0),
                    "expired": summary.get(SiteInvitation.Status.EXPIRED, 0),
                    "cancelled": summary.get(SiteInvitation.Status.CANCELLED, 0),
                },
                "invitations": [_serialize_invitation(invitation) for invitation in invitations],
            }
        )

    def post(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        serializer = CurrentSiteInvitationCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        team = serializer.validated_data.get("team")
        if team is not None and team.site_id != membership.site_id:
            raise ValidationError({"team_id": "Selected team must belong to the current site."})

        invitation = create_site_invitation(
            invited_by=request.user,
            site=membership.site,
            role_name=serializer.validated_data["role"],
            email=serializer.validated_data["email"],
            team=team,
            message=serializer.validated_data.get("message", ""),
        )

        invitation = SiteInvitation.objects.select_related(
            "role",
            "team",
            "invited_by",
            "accepted_by",
        ).get(pk=invitation.pk)
        return Response(_serialize_invitation(invitation), status=201)


class CurrentSiteTeamDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get_object(self, request, membership_id):
        current_membership = require_active_supervisor_membership(request.user)
        return get_object_or_404(
            SiteMembership.objects.select_related("user", "role", "site", "invited_by"),
            pk=membership_id,
            site=current_membership.site,
        )

    def get(self, request, membership_id, *args, **kwargs):
        membership = self.get_object(request, membership_id)
        assigned_units = list(
            WorkUnit.objects.filter(
                site=membership.site,
                assignments__user=membership.user,
                assignments__is_active=True,
            )
            .select_related("team")
            .distinct()
            .order_by("unit_code")
        )

        return Response(
            {
                "site": _serialize_site(membership.site, request),
                "membership": _serialize_team_member(membership, assigned_units),
                "permissions": _site_permissions(
                    require_active_supervisor_membership(request.user)
                ),
            }
        )

    def patch(self, request, membership_id, *args, **kwargs):
        current_membership = require_active_supervisor_membership(request.user)
        _require_mutable_site(current_membership.site)
        membership = self.get_object(request, membership_id)

        serializer = TeamMemberUpdateSerializer(data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        validated = serializer.validated_data

        if "role" in validated:
            membership = update_site_membership_role(
                updated_by=request.user,
                membership=membership,
                role_name=validated["role"],
            )

        update_fields = ["updated_at"]
        for field in ("assignment_label", "summary", "responsibilities_notes"):
            if field in validated:
                setattr(membership, field, validated[field])
                update_fields.append(field)

        membership.save(update_fields=update_fields)
        membership.refresh_from_db()

        assigned_units = list(
            WorkUnit.objects.filter(
                site=membership.site,
                assignments__user=membership.user,
                assignments__is_active=True,
            )
            .select_related("team")
            .distinct()
            .order_by("unit_code")
        )

        return Response(
            {
                "site": _serialize_site(membership.site, request),
                "membership": _serialize_team_member(membership, assigned_units),
                "permissions": _site_permissions(current_membership),
            }
        )


class CurrentSiteUnitsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        site = membership.site
        teams = list(site.teams.filter(is_active=True).order_by("name"))
        units = list(
            site.work_units.select_related("team")
            .annotate(
                fragment_count=Count("fragments", distinct=True),
                assigned_member_count=Count(
                    "assignments__user",
                    filter=Q(assignments__is_active=True),
                    distinct=True,
                ),
            )
            .order_by("unit_code")
        )
        summary = Counter(unit.status for unit in units)

        return Response(
            {
                "site": _serialize_site(site, request),
                "permissions": _site_permissions(membership),
                "summary": {
                    "total": len(units),
                    "active": summary.get(WorkUnit.Status.ACTIVE, 0),
                    "in_review": summary.get(WorkUnit.Status.IN_REVIEW, 0),
                    "archived": summary.get(WorkUnit.Status.ARCHIVED, 0),
                    "assigned": sum(1 for unit in units if unit.assigned_member_count > 0),
                },
                "teams": [_serialize_unit_team_option(team) for team in teams],
                "units": [
                    _serialize_unit_list_item(
                        unit,
                        unit.fragment_count,
                        unit.assigned_member_count,
                    )
                    for unit in units
                ],
            }
        )

    def post(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        _require_mutable_site(membership.site)

        serializer = CurrentSiteUnitCreateSerializer(
            data=request.data,
            context={"site": membership.site},
        )
        serializer.is_valid(raise_exception=True)
        with transaction.atomic():
            unit = serializer.save()
            _sync_unit_qr_tag(unit)

        return Response(
            {
                "unit": _serialize_unit_list_item(
                    unit,
                    fragment_count=0,
                    assigned_member_count=0,
                )
            },
            status=201,
        )


class CurrentSiteUnitDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get_object(self, request, unit_id):
        membership = require_active_supervisor_membership(request.user)
        unit = get_object_or_404(
            WorkUnit.objects.select_related("site", "team"),
            pk=unit_id,
            site=membership.site,
        )
        return membership, unit

    def get(self, request, unit_id, *args, **kwargs):
        membership, unit = self.get_object(request, unit_id)
        return Response(_build_unit_detail_payload(membership, unit, request))

    def patch(self, request, unit_id, *args, **kwargs):
        membership, unit = self.get_object(request, unit_id)
        _require_mutable_site(membership.site)

        serializer = CurrentSiteUnitUpdateSerializer(
            data=request.data,
            partial=True,
            context={"unit": unit},
        )
        serializer.is_valid(raise_exception=True)

        for field in (
            "unit_code",
            "sector",
            "trench",
            "layer",
            "context_code",
            "qr_value",
            "title",
            "description",
            "center_latitude",
            "center_longitude",
            "boundary_points",
            "status",
        ):
            if field in serializer.validated_data:
                setattr(unit, field, serializer.validated_data[field])

        with transaction.atomic():
            unit.full_clean()
            unit.save()
            _sync_unit_qr_tag(unit)

        return Response(_build_unit_detail_payload(membership, unit, request))


class CurrentSiteUnitAssignMembersView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, unit_id, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        _require_mutable_site(membership.site)
        unit = get_object_or_404(
            WorkUnit.objects.select_related("site", "team"),
            pk=unit_id,
            site=membership.site,
        )

        serializer = AssignMembersSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        membership_ids = serializer.validated_data["membership_ids"]

        selected_memberships = list(
            SiteMembership.objects.filter(
                site=membership.site,
                is_active=True,
                pk__in=membership_ids,
            ).select_related("user", "role")
        )
        if len(selected_memberships) != len(membership_ids):
            raise ValidationError(
                {"membership_ids": "One or more memberships do not belong to the current site."}
            )

        memberships_by_user_id = {item.user_id: item for item in selected_memberships}

        with transaction.atomic():
            existing_assignments = list(
                WorkUnitAssignment.objects.select_for_update()
                .filter(work_unit=unit)
                .select_related("user")
            )

            for assignment in existing_assignments:
                desired_membership = memberships_by_user_id.get(assignment.user_id)
                if desired_membership is None:
                    if assignment.is_active:
                        assignment.is_active = False
                        assignment.save(update_fields=("is_active", "updated_at"))
                    continue

                desired_role = _default_assignment_role_for_membership(desired_membership)
                if assignment.assignment_role != desired_role and assignment.is_active:
                    assignment.is_active = False
                    assignment.save(update_fields=("is_active", "updated_at"))

            for selected_membership in selected_memberships:
                assignment_role = _default_assignment_role_for_membership(selected_membership)
                assignment, created = WorkUnitAssignment.objects.get_or_create(
                    work_unit=unit,
                    user=selected_membership.user,
                    assignment_role=assignment_role,
                    defaults={
                        "is_active": True,
                        "assigned_at": timezone.now(),
                    },
                )
                if not created and not assignment.is_active:
                    assignment.is_active = True
                    assignment.assigned_at = timezone.now()
                    assignment.save(update_fields=("is_active", "assigned_at", "updated_at"))

        return Response(_build_unit_detail_payload(membership, unit, request))


class CurrentSiteUnitUnassignMemberView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, unit_id, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        _require_mutable_site(membership.site)
        unit = get_object_or_404(
            WorkUnit.objects.select_related("site", "team"),
            pk=unit_id,
            site=membership.site,
        )
        serializer = UnassignMemberSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        member_membership = get_object_or_404(
            SiteMembership.objects.select_related("user"),
            pk=serializer.validated_data["membership_id"],
            site=membership.site,
        )

        WorkUnitAssignment.objects.filter(
            work_unit=unit,
            user=member_membership.user,
            is_active=True,
        ).update(is_active=False, updated_at=timezone.now())

        return Response(_build_unit_detail_payload(membership, unit, request))


class CurrentSiteSettingsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        return Response(_build_settings_payload(membership, request))


class CurrentSitePermitUploadView(APIView):
    permission_classes = [IsAuthenticated]
    parser_classes = (MultiPartParser, FormParser, JSONParser)

    def post(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        serializer = PermitUploadSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        site = membership.site
        site.permit_number = serializer.validated_data["permit_number"]
        site.permit_start_date = serializer.validated_data["permit_start_date"]
        site.permit_end_date = serializer.validated_data["permit_end_date"]
        site.permit_file = serializer.validated_data["permit_file"]

        if site.status in (site.Status.PENDING_APPROVAL, site.Status.REJECTED):
            site.status = site.Status.PENDING_APPROVAL
        elif site.permit_end_date and site.permit_end_date < timezone.localdate():
            site.status = site.Status.EXPIRED
        else:
            site.status = site.Status.ACTIVE

        site.full_clean()
        site.save()

        return Response(_build_settings_payload(membership, request))


class CurrentSitePermitRenewRequestView(APIView):
    permission_classes = [IsAuthenticated]
    parser_classes = (MultiPartParser, FormParser, JSONParser)

    def post(self, request, *args, **kwargs):
        membership = require_active_supervisor_membership(request.user)
        site_status = get_effective_site_status(membership.site)
        if site_status in (
            membership.site.Status.PENDING_APPROVAL,
            membership.site.Status.REJECTED,
        ):
            raise ValidationError(
                {
                    "site": "Renewal requests are only available for sites that have been approved."
                }
            )

        if membership.site.permit_renewal_requests.filter(
            status=PermitRenewalRequest.Status.PENDING
        ).exists():
            raise ValidationError(
                {"site": "A pending renewal request already exists for this site."}
            )

        serializer = PermitRenewalRequestCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        renewal_request = PermitRenewalRequest.objects.create(
            site=membership.site,
            requested_by=request.user,
            note=serializer.validated_data["note"],
            supporting_file=serializer.validated_data.get("supporting_file"),
        )

        return Response(
            {
                "renewal_request": {
                    "id": renewal_request.id,
                    "status": renewal_request.status,
                    "status_label": _labelize(renewal_request.status),
                    "note": renewal_request.note,
                    "requested_by": request.user.full_name,
                    "created_at": renewal_request.created_at,
                    "supporting_file_url": _absolute_file_url(
                        request,
                        renewal_request.supporting_file,
                    ),
                },
                "settings": _build_settings_payload(membership, request),
            },
            status=201,
        )
