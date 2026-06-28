from datetime import timedelta

from django.db import transaction
from django.db.models import Count, Prefetch, Q
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework.exceptions import ValidationError
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.services import require_active_field_staff_membership
from apps.ceramics.models import CeramicFragment, FragmentActivity, FragmentImage
from apps.fieldwork.models import ContextLocus, FindSpot, QrTag, WorkUnit, WorkUnitAssignment
from apps.fieldwork.services import get_effective_site_status
from apps.matching.services import queue_edge_contact_matching_for_fragment

from .field_staff_serializers import (
    CurrentSiteFragmentCreateSerializer,
    FieldFragmentBasicInfoUpdateSerializer,
    FieldFragmentFieldNoteUpdateSerializer,
    FieldFragmentLocationUpdateSerializer,
    FieldFragmentPhotoCreateSerializer,
    FieldFragmentPhotoReorderSerializer,
    LocationResolveSerializer,
    validate_assigned_work_unit,
)
from .supervisor_views import (
    _absolute_file_url,
    _labelize,
    _permit_info_line,
    _role_label,
    _serialize_site,
    _serialize_unit_geometry_fields,
)


def _current_membership_or_403(user):
    return require_active_field_staff_membership(user)


def _mutable_site_or_400(site):
    if get_effective_site_status(site) != site.Status.ACTIVE:
        raise ValidationError({"site": "This action is only available for ACTIVE sites."})


def _workflow_status(fragment):
    if fragment.status in (
        CeramicFragment.Status.DRAFT,
        CeramicFragment.Status.PHOTOS_UPLOADED,
        CeramicFragment.Status.QR_LINKED,
    ):
        return "DRAFT"
    if fragment.status in (
        CeramicFragment.Status.PENDING_REVIEW,
        CeramicFragment.Status.UNDER_REVIEW,
        CeramicFragment.Status.AI_SUGGESTED,
    ):
        return "IN_REVIEW"
    return "FINAL"


def _workflow_status_label(fragment):
    return {
        "DRAFT": "Draft",
        "IN_REVIEW": "In Review",
        "FINAL": "Final",
    }[_workflow_status(fragment)]


def _capture_source_label(value):
    return {
        CeramicFragment.CaptureSource.QR: "QR",
        CeramicFragment.CaptureSource.MANUAL: "Manual",
    }.get(value, _labelize(value))


def _unit_assignment_role(membership):
    return {
        "SUPERVISOR": WorkUnitAssignment.AssignmentRole.SUPERVISOR,
        "EXPERT_ARCHAEOLOGIST": WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
        "FIELD_STAFF": WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
    }.get(membership.role.name)


def _current_site_assigned_units(membership):
    assignment_role = _unit_assignment_role(membership)
    assignments = WorkUnitAssignment.objects.filter(
        user=membership.user,
        work_unit__site=membership.site,
        is_active=True,
    )
    if assignment_role is not None:
        assignments = assignments.filter(assignment_role=assignment_role)

    return (
        WorkUnit.objects.filter(assignments__in=assignments)
        .select_related("site", "team")
        .distinct()
        .order_by("unit_code")
    )


def _fragment_queryset_for_site(site):
    return CeramicFragment.objects.filter(site=site).select_related(
        "site",
        "work_unit",
        "find_spot",
        "find_spot__context_locus",
        "created_by",
        "current_reviewer",
    ).prefetch_related(
        Prefetch("images", queryset=FragmentImage.objects.order_by("image_order", "created_at"))
    )


def _mine_queryset(membership):
    return _fragment_queryset_for_site(membership.site).filter(created_by=membership.user)


def _resolve_reviewer(fragment):
    if not fragment.work_unit_id:
        return None

    assignment = (
        WorkUnitAssignment.objects.filter(
            work_unit=fragment.work_unit,
            is_active=True,
            assignment_role=WorkUnitAssignment.AssignmentRole.RESPONSIBLE_ARCHAEOLOGIST,
        )
        .select_related("user")
        .order_by("assigned_at", "id")
        .first()
    )
    return assignment.user if assignment else None


def _record_activity(fragment, actor, action, description, metadata=None):
    FragmentActivity.objects.create(
        fragment=fragment,
        site=fragment.site,
        actor=actor,
        action=action,
        description=description,
        metadata=metadata or {},
    )


def _build_fragment_code(site, fragment_id):
    prefix = site.site_code.split("-", 1)[0]
    return f"{prefix}-FR-{fragment_id:04d}"


def _location_summary(
    *,
    site=None,
    work_unit=None,
    context_locus=None,
    find_spot=None,
    capture_source,
    qr_value=None,
    qr_tag=None,
):
    if site is None:
        site = getattr(find_spot, "site", None) or getattr(work_unit, "site", None)
    if work_unit is None:
        work_unit = getattr(find_spot, "work_unit", None) or getattr(context_locus, "work_unit", None)
    if context_locus is None:
        context_locus = getattr(find_spot, "context_locus", None)

    if qr_tag is None and site is not None and qr_value:
        qr_tag = (
            QrTag.objects.filter(site=site, qr_value__iexact=qr_value)
            .only("target_type")
            .first()
        )

    path_parts = [
        site.name if site is not None else "",
        work_unit.unit_code if work_unit else "",
        context_locus.code if context_locus else "",
        (find_spot.spot_code or find_spot.title) if find_spot is not None else "",
    ]
    return {
        "capture_source": capture_source,
        "capture_source_label": _capture_source_label(capture_source),
        "qr_value": qr_value,
        "qr_tag_target_type": qr_tag.target_type if qr_tag is not None else None,
        "qr_tag_target_type_label": (
            _labelize(qr_tag.target_type) if qr_tag is not None else ""
        ),
        "path_label": " / ".join(part for part in path_parts if part),
        "site": (
            {
                "id": site.id,
                "site_code": site.site_code,
                "name": site.name,
            }
            if site is not None
            else None
        ),
        "unit": (
            {
                "id": work_unit.id,
                "unit_code": work_unit.unit_code,
                "title": work_unit.title,
                "context_code": work_unit.context_code,
                "status": work_unit.status,
                "status_label": _labelize(work_unit.status),
                **_serialize_unit_geometry_fields(work_unit),
            }
            if work_unit is not None
            else None
        ),
        "context_locus": (
            {
                "id": context_locus.id,
                "code": context_locus.code,
                "title": context_locus.title,
            }
            if context_locus is not None
            else None
        ),
        "find_spot": (
            {
                "id": find_spot.id,
                "spot_code": find_spot.spot_code,
                "title": find_spot.title,
                "operational_note": find_spot.operational_note,
                "input_method": find_spot.input_method,
                "input_method_label": _labelize(find_spot.input_method),
            }
            if find_spot is not None
            else None
        ),
    }


def _serialize_photo(request, photo):
    return {
        "id": photo.id,
        "image_url": _absolute_file_url(request, photo.file_path),
        "label": photo.caption,
        "caption": photo.caption,
        "is_primary": photo.is_primary,
        "image_order": photo.image_order,
        "uploaded_at": photo.created_at,
    }


def _thumbnail_url(request, fragment):
    photos = list(fragment.images.all())
    if not photos:
        return None
    primary = next((photo for photo in photos if photo.is_primary), photos[0])
    return _absolute_file_url(request, primary.file_path)


def _allowed_actions(fragment, user):
    is_owner = fragment.created_by_id == user.id
    workflow_status = _workflow_status(fragment)
    is_draft = workflow_status == "DRAFT"
    can_return_to_draft = workflow_status == "IN_REVIEW"
    return {
        "can_continue_editing": is_owner and is_draft,
        "can_add_photos": is_owner and is_draft,
        "can_delete_draft": is_owner and is_draft,
        "can_edit_location": is_owner and is_draft,
        "can_edit_basic_info": is_owner and is_draft,
        "can_edit_field_note": is_owner and is_draft,
        "can_submit_for_review": is_owner and is_draft,
        "can_save_draft": is_owner and can_return_to_draft,
    }


def _fragment_summary(fragment):
    return {
        "id": fragment.id,
        "code": fragment.fragment_code,
        "label": fragment.title,
        "status": _workflow_status(fragment),
        "status_label": _workflow_status_label(fragment),
        "raw_status": fragment.status,
        "fragment_part": fragment.fragment_part,
        "fragment_part_label": _labelize(fragment.fragment_part),
        "capture_source": fragment.capture_source,
        "capture_source_label": _capture_source_label(fragment.capture_source),
    }


def _fragment_metadata(fragment):
    return {
        "created_at": fragment.created_at,
        "updated_at": fragment.updated_at,
        "submitted_for_review_at": fragment.submitted_for_review_at,
        "finalized_at": fragment.finalized_at,
        "created_by": {
            "id": fragment.created_by_id,
            "full_name": fragment.created_by.full_name,
            "email": fragment.created_by.email,
        },
        "current_reviewer": (
            {
                "id": fragment.current_reviewer_id,
                "full_name": fragment.current_reviewer.full_name,
                "email": fragment.current_reviewer.email,
            }
            if fragment.current_reviewer is not None
            else None
        ),
        "photo_count": fragment.images.count(),
    }


def _serialize_fragment_list_item(request, fragment):
    context_locus = getattr(fragment.find_spot, "context_locus", None)
    return {
        "id": fragment.id,
        "code": fragment.fragment_code,
        "label": fragment.title,
        "status": _workflow_status(fragment),
        "status_label": _workflow_status_label(fragment),
        "raw_status": fragment.status,
        "capture_source": fragment.capture_source,
        "capture_source_label": _capture_source_label(fragment.capture_source),
        "unit_summary": (
            {
                "id": fragment.work_unit_id,
                "unit_code": fragment.work_unit.unit_code,
                "title": fragment.work_unit.title,
                "status": fragment.work_unit.status,
                "status_label": _labelize(fragment.work_unit.status),
            }
            if fragment.work_unit is not None
            else None
        ),
        "context_summary": (
            {
                "id": context_locus.id,
                "code": context_locus.code,
                "title": context_locus.title,
            }
            if context_locus is not None
            else None
        ),
        "updated_at": fragment.updated_at,
        "thumbnail_url": _thumbnail_url(request, fragment),
    }


def _serialize_fragment_detail(request, fragment):
    return {
        "fragment_summary": _fragment_summary(fragment),
        "location_summary": _location_summary(
            site=fragment.site,
            work_unit=fragment.work_unit,
            context_locus=getattr(fragment.find_spot, "context_locus", None),
            find_spot=fragment.find_spot,
            capture_source=fragment.capture_source,
            qr_value=fragment.captured_qr_value or None,
        ),
        "field_note": fragment.field_note,
        "photos": [_serialize_photo(request, photo) for photo in fragment.images.all()],
        "metadata": _fragment_metadata(fragment),
        "allowed_actions": _allowed_actions(fragment, request.user),
    }


def _serialize_activity_item(activity):
    return {
        "id": activity.id,
        "fragment_id": activity.fragment_id,
        "fragment_code": activity.fragment.fragment_code,
        "action": activity.action,
        "action_label": _labelize(activity.action),
        "description": activity.description,
        "created_at": activity.created_at,
    }


def _fragment_for_user_or_404(membership, fragment_id):
    return get_object_or_404(_mine_queryset(membership), pk=fragment_id)


def _editable_fragment_or_400(membership, fragment_id):
    fragment = _fragment_for_user_or_404(membership, fragment_id)
    if _workflow_status(fragment) != "DRAFT":
        raise ValidationError(
            {"fragment": "Only draft fragment records can be modified by field staff."}
        )
    return fragment


def _location_options_payload(membership, request):
    units = list(
        _current_site_assigned_units(membership)
        .exclude(status=WorkUnit.Status.ARCHIVED)
        .annotate(
            recent_fragment_count=Count(
                "fragments",
                filter=Q(fragments__created_at__gte=timezone.now() - timedelta(days=30)),
                distinct=True,
            )
        )
    )
    unit_ids = [unit.id for unit in units]
    contexts = list(
        ContextLocus.objects.filter(work_unit_id__in=unit_ids)
        .select_related("site", "work_unit")
        .order_by("work_unit__unit_code", "code")
    )
    find_spots = list(
        FindSpot.objects.filter(work_unit_id__in=unit_ids)
        .select_related("site", "work_unit", "context_locus")
        .order_by("work_unit__unit_code", "context_locus__code", "spot_code", "title")
    )

    return {
        "site": _serialize_site(membership.site, request),
        "units": [
            {
                "id": unit.id,
                "unit_code": unit.unit_code,
                "title": unit.title,
                "context_code": unit.context_code,
                "status": unit.status,
                "status_label": _labelize(unit.status),
                "recent_fragment_count": unit.recent_fragment_count,
                "operational_note": unit.description,
                **_serialize_unit_geometry_fields(unit),
            }
            for unit in units
        ],
        "contexts_loci": [
            {
                "id": context.id,
                "unit_id": context.work_unit_id,
                "code": context.code,
                "title": context.title,
                "description": context.description,
            }
            for context in contexts
        ],
        "find_spots": [
            {
                "id": find_spot.id,
                "unit_id": find_spot.work_unit_id,
                "context_locus_id": find_spot.context_locus_id,
                "spot_code": find_spot.spot_code,
                "title": find_spot.title,
                "operational_note": find_spot.operational_note,
                "input_method": find_spot.input_method,
                "input_method_label": _labelize(find_spot.input_method),
            }
            for find_spot in find_spots
        ],
    }


class FieldHomeView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        site = membership.site
        mine = _mine_queryset(membership)
        recent_activity = list(
            FragmentActivity.objects.filter(site=site, fragment__created_by=request.user)
            .select_related("fragment")
            .order_by("-created_at", "-id")[:6]
        )
        assigned_units_count = _current_site_assigned_units(membership).count()

        return Response(
            {
                "active_site_summary": _serialize_site(site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "permit_summary": {
                    "permit_number": site.permit_number,
                    "permit_start_date": site.permit_start_date,
                    "permit_end_date": site.permit_end_date,
                    "status": get_effective_site_status(site),
                    "status_label": _labelize(get_effective_site_status(site)),
                    "permit_info": _permit_info_line(site),
                    "is_permit_expiring_soon": site.is_permit_expiring_soon,
                },
                "assigned_units_count": assigned_units_count,
                "draft_fragments_count": mine.filter(
                    status__in=(
                        CeramicFragment.Status.DRAFT,
                        CeramicFragment.Status.PHOTOS_UPLOADED,
                        CeramicFragment.Status.QR_LINKED,
                    )
                ).count(),
                "in_review_fragments_count": mine.filter(
                    status__in=(
                        CeramicFragment.Status.PENDING_REVIEW,
                        CeramicFragment.Status.UNDER_REVIEW,
                        CeramicFragment.Status.AI_SUGGESTED,
                    )
                ).count(),
                "recent_fragment_activity": [
                    _serialize_activity_item(activity) for activity in recent_activity
                ],
                "quick_actions": {
                    "can_create_fragment": get_effective_site_status(site) == site.Status.ACTIVE,
                    "can_switch_site": True,
                },
            }
        )


class CurrentSiteAssignedUnitsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        recent_cutoff = timezone.now() - timedelta(days=30)
        units = list(
            _current_site_assigned_units(membership).annotate(
                recent_fragment_count=Count(
                    "fragments",
                    filter=Q(fragments__created_at__gte=recent_cutoff),
                    distinct=True,
                )
            )
        )
        return Response(
            {
                "site": _serialize_site(membership.site, request),
                "assigned_units": [
                    {
                "id": unit.id,
                "unit_code": unit.unit_code,
                "title": unit.title,
                "context_code": unit.context_code,
                "status": unit.status,
                "status_label": _labelize(unit.status),
                "recent_fragment_count": unit.recent_fragment_count,
                "operational_note": unit.description,
                **_serialize_unit_geometry_fields(unit),
                    }
                    for unit in units
                ],
            }
        )


class CurrentSiteLocationOptionsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        return Response(_location_options_payload(membership, request))


class CurrentSiteQrResolveView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        serializer = LocationResolveSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        qr_value = serializer.validated_data["qr_value"].strip()

        qr_tag = (
            QrTag.objects.filter(site=membership.site, qr_value__iexact=qr_value, is_active=True)
            .select_related(
                "site",
                "work_unit",
                "context_locus",
                "context_locus__work_unit",
                "find_spot",
                "find_spot__work_unit",
                "find_spot__context_locus",
            )
            .first()
        )
        if qr_tag is None:
            raise ValidationError({"qr_value": "QR tag could not be resolved in the active site."})

        work_unit = (
            qr_tag.work_unit
            or getattr(qr_tag.context_locus, "work_unit", None)
            or getattr(qr_tag.find_spot, "work_unit", None)
        )
        context_locus = qr_tag.context_locus or getattr(qr_tag.find_spot, "context_locus", None)
        find_spot = qr_tag.find_spot if qr_tag.target_type == QrTag.TargetType.FIND_SPOT else None

        if qr_tag.target_type == QrTag.TargetType.UNIT and work_unit is None:
            raise ValidationError({"qr_value": "QR tag is missing its linked work unit."})
        if qr_tag.target_type == QrTag.TargetType.CONTEXT_LOCUS and (
            work_unit is None or context_locus is None
        ):
            raise ValidationError({"qr_value": "QR tag is missing its linked context/locus."})
        if qr_tag.target_type == QrTag.TargetType.FIND_SPOT and (
            work_unit is None or context_locus is None or find_spot is None
        ):
            raise ValidationError({"qr_value": "QR tag is missing its linked find spot."})

        validate_assigned_work_unit(membership, work_unit, field_name="qr_value")

        return Response(
            {
                "resolved_location": _location_summary(
                    site=membership.site,
                    work_unit=work_unit,
                    context_locus=context_locus,
                    find_spot=find_spot,
                    capture_source=CeramicFragment.CaptureSource.QR,
                    qr_value=qr_value,
                    qr_tag=qr_tag,
                ),
                "matched_tag": {
                    "id": qr_tag.id,
                    "target_type": qr_tag.target_type,
                    "target_type_label": _labelize(qr_tag.target_type),
                    "label": qr_tag.label,
                    "description": qr_tag.description,
                },
            }
        )


class CurrentSiteMyFragmentsView(APIView):
    permission_classes = [IsAuthenticated]
    parser_classes = (MultiPartParser, FormParser, JSONParser)

    def get(self, request, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        queryset = _mine_queryset(membership)

        search = request.query_params.get("search", "").strip()
        status_value = request.query_params.get("status", "").strip().upper()

        if search:
            queryset = queryset.filter(Q(fragment_code__icontains=search) | Q(title__icontains=search))

        if status_value == "DRAFT":
            queryset = queryset.filter(
                status__in=(
                    CeramicFragment.Status.DRAFT,
                    CeramicFragment.Status.PHOTOS_UPLOADED,
                    CeramicFragment.Status.QR_LINKED,
                )
            )
        elif status_value == "IN_REVIEW":
            queryset = queryset.filter(
                status__in=(
                    CeramicFragment.Status.PENDING_REVIEW,
                    CeramicFragment.Status.UNDER_REVIEW,
                    CeramicFragment.Status.AI_SUGGESTED,
                )
            )
        elif status_value == "FINAL":
            queryset = queryset.exclude(
                status__in=(
                    CeramicFragment.Status.DRAFT,
                    CeramicFragment.Status.PHOTOS_UPLOADED,
                    CeramicFragment.Status.QR_LINKED,
                    CeramicFragment.Status.PENDING_REVIEW,
                    CeramicFragment.Status.UNDER_REVIEW,
                    CeramicFragment.Status.AI_SUGGESTED,
                )
            )

        fragments = list(queryset.order_by("-updated_at", "-id"))
        return Response(
            {
                "site": _serialize_site(membership.site, request),
                "fragments": [
                    _serialize_fragment_list_item(request, fragment) for fragment in fragments
                ],
            }
        )

    def post(self, request, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        serializer = CurrentSiteFragmentCreateSerializer(
            data=request.data,
            context={"membership": membership, "request": request},
        )
        serializer.is_valid(raise_exception=True)
        validated = serializer.validated_data
        photo_files = request.FILES.getlist("photos")
        photo_labels = validated.get("photo_labels", [])
        workflow_action = validated["workflow_action"]
        context_locus = validated["context_locus"]

        with transaction.atomic():
            fragment = CeramicFragment.objects.create(
                fragment_code="PENDING",
                title=validated["label"].strip(),
                description="",
                material="",
                color="",
                condition_note="",
                fragment_part=validated["fragment_part"],
                field_note=validated["field_note"].strip(),
                captured_qr_value=(
                    validated.get("qr_value", "").strip()
                    if validated["capture_source"] == CeramicFragment.CaptureSource.QR
                    else ""
                ),
                capture_source=validated["capture_source"],
                status=(
                    CeramicFragment.Status.DRAFT
                    if workflow_action == "SAVE_DRAFT"
                    else CeramicFragment.Status.PENDING_REVIEW
                ),
                site=membership.site,
                work_unit=validated["work_unit"],
                find_spot=validated["find_spot"],
                created_by=request.user,
                current_reviewer=None,
                submitted_for_review_at=(
                    timezone.now() if workflow_action == "SUBMIT_FOR_REVIEW" else None
                ),
            )
            fragment.fragment_code = _build_fragment_code(membership.site, fragment.id)
            if workflow_action == "SUBMIT_FOR_REVIEW":
                fragment.current_reviewer = _resolve_reviewer(fragment)
            fragment.save(update_fields=("fragment_code", "current_reviewer", "updated_at"))

            for index, photo_file in enumerate(photo_files):
                caption = photo_labels[index].strip() if index < len(photo_labels) else ""
                FragmentImage.objects.create(
                    fragment=fragment,
                    file_path=photo_file,
                    is_primary=index == 0,
                    caption=caption,
                    image_order=index,
                    uploaded_by=request.user,
                )

            _record_activity(
                fragment,
                request.user,
                FragmentActivity.Action.CREATED,
                f"Fragment {fragment.fragment_code} created in {context_locus.code}.",
                metadata={"workflow_action": workflow_action},
            )
            if workflow_action == "SAVE_DRAFT":
                _record_activity(
                    fragment,
                    request.user,
                    FragmentActivity.Action.DRAFT_SAVED,
                    f"{fragment.fragment_code} saved as draft.",
                )
            else:
                _record_activity(
                    fragment,
                    request.user,
                    FragmentActivity.Action.SUBMITTED_FOR_REVIEW,
                    f"{fragment.fragment_code} submitted for review.",
                )
                queue_edge_contact_matching_for_fragment(fragment)

        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment), status=201)


class CurrentSiteFragmentDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        fragment = _fragment_for_user_or_404(membership, fragment_id)
        return Response(_serialize_fragment_detail(request, fragment))

    def delete(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        fragment.delete()
        return Response(status=204)


class CurrentSiteFragmentLocationView(APIView):
    permission_classes = [IsAuthenticated]

    def patch(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        serializer = FieldFragmentLocationUpdateSerializer(
            data=request.data,
            partial=True,
            context={"membership": membership, "fragment": fragment},
        )
        serializer.is_valid(raise_exception=True)
        validated = serializer.validated_data

        fragment.work_unit = validated.get("work_unit", fragment.work_unit)
        fragment.find_spot = validated.get("find_spot", fragment.find_spot)
        fragment.capture_source = validated.get("capture_source", fragment.capture_source)
        fragment.captured_qr_value = (
            validated.get("qr_value", fragment.captured_qr_value).strip()
            if fragment.capture_source == CeramicFragment.CaptureSource.QR
            else ""
        )
        fragment.clean()
        fragment.save(
            update_fields=(
                "work_unit",
                "find_spot",
                "capture_source",
                "captured_qr_value",
                "updated_at",
            )
        )
        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.LOCATION_UPDATED,
            f"{fragment.fragment_code} location updated.",
        )
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment))


class CurrentSiteFragmentBasicInfoView(APIView):
    permission_classes = [IsAuthenticated]

    def patch(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        serializer = FieldFragmentBasicInfoUpdateSerializer(data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        validated = serializer.validated_data

        if "label" in validated:
            fragment.title = validated["label"].strip()
        if "fragment_part" in validated:
            fragment.fragment_part = validated["fragment_part"]
        fragment.save(update_fields=("title", "fragment_part", "updated_at"))
        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.BASIC_INFO_UPDATED,
            f"{fragment.fragment_code} basic information updated.",
        )
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment))


class CurrentSiteFragmentFieldNoteView(APIView):
    permission_classes = [IsAuthenticated]

    def patch(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        serializer = FieldFragmentFieldNoteUpdateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        fragment.field_note = serializer.validated_data["field_note"].strip()
        fragment.save(update_fields=("field_note", "updated_at"))
        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.FIELD_NOTE_UPDATED,
            f"{fragment.fragment_code} field note updated.",
        )
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment))


class CurrentSiteFragmentPhotosView(APIView):
    permission_classes = [IsAuthenticated]
    parser_classes = (MultiPartParser, FormParser, JSONParser)

    def post(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        serializer = FieldFragmentPhotoCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        next_order = fragment.images.count()
        photo = FragmentImage.objects.create(
            fragment=fragment,
            file_path=serializer.validated_data["file_path"],
            caption=serializer.validated_data.get("caption", "").strip(),
            image_order=next_order,
            is_primary=next_order == 0,
            uploaded_by=request.user,
        )
        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.PHOTO_ADDED,
            f"Photo added to {fragment.fragment_code}.",
        )
        queue_edge_contact_matching_for_fragment(fragment)
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(
            {
                "photo": _serialize_photo(request, photo),
                "fragment": _serialize_fragment_detail(request, fragment),
            },
            status=201,
        )


class CurrentSiteFragmentPhotoDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def delete(self, request, fragment_id, photo_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        photo = get_object_or_404(fragment.images.all(), pk=photo_id)
        photo.delete()
        remaining = list(fragment.images.order_by("image_order", "created_at"))
        for index, item in enumerate(remaining):
            item.image_order = index
            item.is_primary = index == 0
            item.save(update_fields=("image_order", "is_primary", "updated_at"))
        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.PHOTO_REMOVED,
            f"Photo removed from {fragment.fragment_code}.",
        )
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment))


class CurrentSiteFragmentPhotoReorderView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        serializer = FieldFragmentPhotoReorderSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        photo_ids = serializer.validated_data["photo_ids"]

        photos = list(fragment.images.order_by("image_order", "created_at"))
        existing_ids = [photo.id for photo in photos]
        if sorted(existing_ids) != sorted(photo_ids):
            raise ValidationError(
                {"photo_ids": "Reorder payload must include each current fragment photo exactly once."}
            )

        photos_by_id = {photo.id: photo for photo in photos}
        for temp_index, photo_id in enumerate(photo_ids):
            photo = photos_by_id[photo_id]
            photo.image_order = 1000 + temp_index
            photo.is_primary = False
            photo.save(update_fields=("image_order", "is_primary", "updated_at"))

        for index, photo_id in enumerate(photo_ids):
            photo = photos_by_id[photo_id]
            photo.image_order = index
            photo.is_primary = index == 0
            photo.save(update_fields=("image_order", "is_primary", "updated_at"))

        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.PHOTOS_REORDERED,
            f"Photos reordered for {fragment.fragment_code}.",
        )
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment))


class CurrentSiteFragmentSubmitForReviewView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _editable_fragment_or_400(membership, fragment_id)
        if fragment.images.count() == 0:
            raise ValidationError({"photos": "Add at least one photo before submitting for review."})
        if not fragment.field_note.strip():
            raise ValidationError({"field_note": "Field note is required before review."})
        if not fragment.title.strip():
            raise ValidationError({"label": "Short label is required before review."})
        if not fragment.fragment_part:
            raise ValidationError(
                {"fragment_part": "Fragment part is required before review."}
            )

        fragment.status = CeramicFragment.Status.PENDING_REVIEW
        fragment.submitted_for_review_at = timezone.now()
        fragment.current_reviewer = _resolve_reviewer(fragment)
        fragment.save(
            update_fields=(
                "status",
                "submitted_for_review_at",
                "current_reviewer",
                "updated_at",
            )
        )
        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.SUBMITTED_FOR_REVIEW,
            f"{fragment.fragment_code} submitted for review.",
        )
        queue_edge_contact_matching_for_fragment(fragment)
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment))


class CurrentSiteFragmentSaveDraftView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        _mutable_site_or_400(membership.site)
        fragment = _fragment_for_user_or_404(membership, fragment_id)
        if _workflow_status(fragment) == "FINAL":
            raise ValidationError({"fragment": "Final fragment records cannot be returned to draft."})

        fragment.status = CeramicFragment.Status.DRAFT
        fragment.current_reviewer = None
        fragment.submitted_for_review_at = None
        fragment.save(
            update_fields=("status", "current_reviewer", "submitted_for_review_at", "updated_at")
        )
        _record_activity(
            fragment,
            request.user,
            FragmentActivity.Action.DRAFT_SAVED,
            f"{fragment.fragment_code} saved as draft.",
        )
        fragment = _mine_queryset(membership).get(pk=fragment.pk)
        return Response(_serialize_fragment_detail(request, fragment))


class CurrentSiteFragmentEditMenuSummaryView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, fragment_id, *args, **kwargs):
        membership = _current_membership_or_403(request.user)
        fragment = _fragment_for_user_or_404(membership, fragment_id)
        detail = _serialize_fragment_detail(request, fragment)
        return Response(
            {
                "fragment_summary": detail["fragment_summary"],
                "allowed_actions": detail["allowed_actions"],
                "location_summary": detail["location_summary"],
                "photo_count": detail["metadata"]["photo_count"],
            }
        )
