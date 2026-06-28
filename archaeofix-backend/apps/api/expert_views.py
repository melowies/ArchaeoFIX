from django.db import transaction
from django.db.models import Prefetch, Q
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import Role, SiteMembership
from apps.accounts.services import require_active_expert_membership
from apps.ceramics.models import (
    BrokenEdgeCandidate,
    CeramicFragment,
    FragmentActivity,
    FragmentImage,
)
from apps.ceramics.services import review_broken_edge_candidate
from apps.matching.models import (
    AIMatchCandidate,
    ExpertReview,
    ExpertReviewDecisionHistory,
)

from .expert_serializers import (
    ExpertActivityQuerySerializer,
    ExpertBrokenEdgeReviewSerializer,
    ExpertComparisonQuerySerializer,
    ExpertDecisionSerializer,
    ExpertMatchExplorerQuerySerializer,
    EXPERT_QUEUE_STATUS_CHOICES,
    ExpertQueueQuerySerializer,
)
from .supervisor_views import _absolute_file_url, _labelize, _role_label, _serialize_site


QUEUE_FRAGMENT_STATUSES = (
    CeramicFragment.Status.PENDING_REVIEW,
    CeramicFragment.Status.AI_SUGGESTED,
    CeramicFragment.Status.UNDER_REVIEW,
    CeramicFragment.Status.MATCHED,
)

ACTIVE_QUEUE_STATES = ("pending", "in_review", "needs_attention")

ARCHIVE_CANDIDATE_STATUSES = (
    CeramicFragment.Status.FINALIZED,
    CeramicFragment.Status.MATCHED,
    CeramicFragment.Status.ARCHIVED,
)

RETIRED_DEMO_FRAGMENT_PREFIXES = ("AI-DEMO-FR-", "SAGALASSOS-FR-")
PLACEHOLDER_DEMO_IMAGE_PREFIXES = ("demo/fragments/",)


def _expert_membership_or_403(user):
    return require_active_expert_membership(user)


def _fragment_queryset():
    review_prefetch = Prefetch(
        "expert_reviews",
        queryset=ExpertReview.objects.select_related("expert_user").order_by(
            "-reviewed_at",
            "-id",
        ),
    )
    history_prefetch = Prefetch(
        "decision_history",
        queryset=ExpertReviewDecisionHistory.objects.select_related(
            "expert_user"
        ).order_by("-reviewed_at", "-id"),
    )
    candidate_prefetch = Prefetch(
        "ai_match_suggestions",
        queryset=AIMatchCandidate.objects.select_related(
            "candidate_fragment",
            "candidate_fragment__site",
            "candidate_fragment__work_unit",
            "candidate_fragment__find_spot",
            "candidate_fragment__find_spot__context_locus",
            "surfaced_by",
        )
        .prefetch_related(review_prefetch)
        .prefetch_related(history_prefetch)
        .prefetch_related("candidate_fragment__images")
        .order_by("rank_order", "-score", "-generated_at"),
    )
    photo_prefetch = Prefetch(
        "images",
        queryset=FragmentImage.objects.order_by("image_order", "created_at"),
    )
    broken_edge_prefetch = Prefetch(
        "broken_edge_candidates",
        queryset=BrokenEdgeCandidate.objects.select_related("reviewed_by").order_by(
            "-score",
            "candidate_code",
        ),
    )

    return CeramicFragment.objects.select_related(
        "site",
        "work_unit",
        "find_spot",
        "find_spot__context_locus",
        "created_by",
        "current_reviewer",
    ).prefetch_related(photo_prefetch, candidate_prefetch, broken_edge_prefetch)


def _exclude_retired_demo_fragments(queryset):
    for prefix in RETIRED_DEMO_FRAGMENT_PREFIXES:
        queryset = queryset.exclude(fragment_code__startswith=prefix)
    for prefix in PLACEHOLDER_DEMO_IMAGE_PREFIXES:
        queryset = queryset.exclude(images__file_path__startswith=prefix)
    return queryset.distinct()


def _queue_queryset_for_site(site):
    return _exclude_retired_demo_fragments(
        _fragment_queryset().filter(site=site, status__in=QUEUE_FRAGMENT_STATUSES)
    )


def _archive_queryset():
    return _exclude_retired_demo_fragments(
        _fragment_queryset().filter(status__in=ARCHIVE_CANDIDATE_STATUSES)
    )


def _photo_backed_archive_queryset():
    return _archive_queryset().filter(images__isnull=False).distinct()


def _first_photo(fragment):
    photos = list(fragment.images.all())
    if not photos:
        return None
    return next((photo for photo in photos if photo.is_primary), photos[0])


def _serialize_fragment_image(request, photo):
    return {
        "id": photo.id,
        "url": _absolute_file_url(request, photo.file_path),
        "caption": photo.caption,
        "is_primary": photo.is_primary,
        "image_order": photo.image_order,
    }


def _fragment_image_url(request, fragment):
    photo = _first_photo(fragment)
    if photo is None:
        return None
    return _absolute_file_url(request, photo.file_path)


def _float_score(value):
    if value is None:
        return 0.0
    return float(value)


def _optional_float_score(value):
    if value is None:
        return None
    return float(value)


def _score_percent(value):
    if value is None:
        return None
    return round(float(value) * 100, 1)


def _candidate_list(fragment):
    return list(fragment.ai_match_suggestions.all())


def _latest_candidate_review(candidate):
    reviews = list(candidate.expert_reviews.all())
    return reviews[0] if reviews else None


def _latest_fragment_review(fragment):
    latest = None
    for candidate in _candidate_list(fragment):
        review = _latest_candidate_review(candidate)
        if review is None:
            continue
        if latest is None or review.reviewed_at > latest.reviewed_at:
            latest = review
    return latest


def _top_candidate(fragment, suggestion_source=None):
    candidates = _candidate_list(fragment)
    if suggestion_source is not None:
        candidates = [
            candidate
            for candidate in candidates
            if candidate.suggestion_source == suggestion_source
        ]
    if not candidates:
        return None
    candidates.sort(
        key=lambda candidate: (
            -_float_score(candidate.score),
            candidate.rank_order,
            candidate.generated_at,
        )
    )
    return candidates[0]


def _queue_state_for_fragment(fragment):
    if fragment.status == CeramicFragment.Status.MATCHED:
        return "matched"
    latest_review = _latest_fragment_review(fragment)
    if (
        latest_review is not None
        and latest_review.decision == ExpertReview.Decision.NEEDS_REVIEW
    ):
        return "needs_attention"
    if (
        latest_review is not None
        and latest_review.decision == ExpertReview.Decision.REJECTED
    ):
        return "rejected"
    if fragment.status in (
        CeramicFragment.Status.UNDER_REVIEW,
        CeramicFragment.Status.AI_SUGGESTED,
    ):
        return "in_review"
    return "pending"


def _queue_state_label(value):
    return {
        "pending": "Pending",
        "in_review": "In Review",
        "matched": "Matched",
        "rejected": "Rejected",
        "needs_attention": "Needs More Review",
    }.get(value, _labelize(value))


def _priority_for_fragment(fragment):
    latest_review = _latest_fragment_review(fragment)
    top_candidate = _top_candidate(fragment) or _top_candidate(
        fragment,
        AIMatchCandidate.SuggestionSource.AI,
    )
    top_score = _float_score(top_candidate.score) if top_candidate is not None else 0.0
    if (
        latest_review is not None
        and latest_review.decision == ExpertReview.Decision.NEEDS_REVIEW
    ) or top_score >= 0.9:
        return "high"
    if fragment.status in (
        CeramicFragment.Status.UNDER_REVIEW,
        CeramicFragment.Status.AI_SUGGESTED,
    ) or top_score >= 0.75:
        return "medium"
    return "low"


def _priority_label(value):
    return {
        "high": "High",
        "medium": "Medium",
        "low": "Low",
    }[value]


def _context_summary(fragment):
    context = getattr(fragment.find_spot, "context_locus", None)
    if context is not None:
        return {
            "id": context.id,
            "code": context.code,
            "title": context.title,
            "description": context.description,
        }

    if fragment.work_unit and fragment.work_unit.context_code:
        return {
            "id": None,
            "code": fragment.work_unit.context_code,
            "title": fragment.work_unit.title,
            "description": fragment.work_unit.description,
        }

    return None


def _unit_summary(fragment):
    unit = fragment.work_unit
    if unit is None:
        return None
    return {
        "id": unit.id,
        "unit_code": unit.unit_code,
        "title": unit.title,
        "sector": unit.sector,
        "trench": unit.trench,
        "layer": unit.layer,
        "context_code": unit.context_code,
        "status": unit.status,
        "status_label": _labelize(unit.status),
    }


def _find_spot_summary(fragment):
    find_spot = fragment.find_spot
    if find_spot is None:
        return None
    return {
        "id": find_spot.id,
        "spot_code": find_spot.spot_code,
        "title": find_spot.title,
        "operational_note": find_spot.operational_note,
        "input_method": find_spot.input_method,
        "input_method_label": _labelize(find_spot.input_method),
        "sector": find_spot.sector,
        "trench": find_spot.trench,
        "layer": find_spot.layer,
    }


def _fragment_reference(fragment, request):
    return {
        "id": fragment.id,
        "code": fragment.fragment_code,
        "title": fragment.title,
        "status": fragment.status,
        "status_label": _labelize(fragment.status),
        "material": fragment.material,
        "color": fragment.color,
        "fragment_part": fragment.fragment_part,
        "fragment_part_label": _labelize(fragment.fragment_part),
        "condition_note": fragment.condition_note,
        "field_note": fragment.field_note,
        "description": fragment.description,
        "site": _serialize_site(fragment.site, request),
        "unit": _unit_summary(fragment),
        "context": _context_summary(fragment),
        "find_spot": _find_spot_summary(fragment),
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
        "thumbnail_url": _fragment_image_url(request, fragment),
        "images": [
            _serialize_fragment_image(request, photo)
            for photo in list(fragment.images.all())
        ],
        "submitted_for_review_at": fragment.submitted_for_review_at,
        "finalized_at": fragment.finalized_at,
        "updated_at": fragment.updated_at,
        "created_at": fragment.created_at,
    }


def _status_line_for_fragment(fragment):
    latest_review = _latest_fragment_review(fragment)
    timestamp = fragment.updated_at or fragment.created_at
    timestamp_label = timezone.localtime(timestamp).strftime("%d %b %H:%M")
    if fragment.status == CeramicFragment.Status.MATCHED:
        if (
            latest_review is not None
            and latest_review.decision == ExpertReview.Decision.APPROVED
        ):
            return f"Accepted candidate on file | Updated {timestamp_label}"
        return f"Matched fragment pair on file | Updated {timestamp_label}"
    if latest_review is not None:
        if latest_review.decision == ExpertReview.Decision.NEEDS_REVIEW:
            return f"Needs more review context | Updated {timestamp_label}"
        if latest_review.decision == ExpertReview.Decision.APPROVED:
            return f"Accepted candidate on file | Updated {timestamp_label}"
        if latest_review.decision == ExpertReview.Decision.REJECTED:
            return f"Candidate rejected | Updated {timestamp_label}"
    return f"Ready for specialist review | Updated {timestamp_label}"


def _serialize_review(review):
    if review is None:
        return None
    return {
        "id": review.id,
        "decision": review.decision,
        "decision_label": review.get_decision_display(),
        "note": review.note,
        "reviewed_at": review.reviewed_at,
        "expert_user": {
            "id": review.expert_user_id,
            "full_name": review.expert_user.full_name,
            "email": review.expert_user.email,
        },
    }


def _decision_status_for_review(review):
    if review is None:
        return "pending"
    return {
        ExpertReview.Decision.APPROVED: "accepted",
        ExpertReview.Decision.REJECTED: "rejected",
        ExpertReview.Decision.NEEDS_REVIEW: "needs_more_review",
    }[review.decision]


def _decision_status_label(value):
    return {
        "accepted": "Accepted Match",
        "rejected": "Rejected Match",
        "needs_more_review": "Needs More Review",
        "pending": "Pending Review",
    }.get(value, _labelize(value))


def _expert_action_label_for_review(review):
    if review is None:
        return "Pending review"
    return {
        ExpertReview.Decision.APPROVED: "Accepted match",
        ExpertReview.Decision.REJECTED: "Rejected match",
        ExpertReview.Decision.NEEDS_REVIEW: "Requested more review",
    }[review.decision]


def _decision_message_for_review(fragment, review):
    if review is None:
        return "This case is still waiting for an expert decision."

    candidate_code = review.candidate.candidate_fragment.fragment_code
    if review.decision == ExpertReview.Decision.APPROVED:
        return (
            f"{fragment.fragment_code} was accepted as a match with "
            f"{candidate_code}."
        )
    if review.decision == ExpertReview.Decision.REJECTED:
        return "AI suggested this candidate, but the expert rejected the match."
    return "This case needs more expert review before a final match decision."


def _review_candidate_card(fragment, review, request):
    if review is None:
        return None
    return _serialize_candidate_card(
        fragment,
        review.candidate.candidate_fragment,
        request,
        candidate=review.candidate,
    )


def _decision_result_for_review(fragment, review, request):
    decision_status = _decision_status_for_review(review)
    candidate_card = _review_candidate_card(fragment, review, request)
    decided_by = None
    if review is not None:
        decided_by = {
            "id": review.expert_user_id,
            "full_name": review.expert_user.full_name,
            "email": review.expert_user.email,
        }

    return {
        "decision_status": decision_status,
        "decision_status_label": _decision_status_label(decision_status),
        "is_completed": decision_status in ("accepted", "rejected"),
        "expert_action": _expert_action_label_for_review(review),
        "message": _decision_message_for_review(fragment, review),
        "candidate": candidate_card,
        "decision": _serialize_review(review),
        "decision_note": review.note if review is not None else "",
        "decision_date": review.reviewed_at if review is not None else None,
        "decided_by": decided_by,
        "explanation": (
            review.note
            if review is not None and review.note
            else _decision_message_for_review(fragment, review)
        ),
    }


def _serialize_decision_history_item(history, request):
    candidate_fragment = history.candidate.candidate_fragment
    decision_status = _decision_status_for_review(history)
    return {
        "id": history.id,
        "candidate_id": history.candidate_id,
        "candidate_fragment": {
            "id": candidate_fragment.id,
            "code": candidate_fragment.fragment_code,
            "title": candidate_fragment.title,
            "thumbnail_url": _fragment_image_url(request, candidate_fragment),
        },
        "decision": history.decision,
        "decision_label": history.get_decision_display(),
        "decision_status": decision_status,
        "decision_status_label": _decision_status_label(decision_status),
        "note": history.note,
        "reviewed_at": history.reviewed_at,
        "expert_user": {
            "id": history.expert_user_id,
            "full_name": history.expert_user.full_name,
            "email": history.expert_user.email,
        },
        "expert_action": _expert_action_label_for_review(history),
    }


def _decision_history_for_fragment(fragment, request):
    histories = (
        ExpertReviewDecisionHistory.objects.filter(candidate__source_fragment=fragment)
        .select_related(
            "candidate",
            "candidate__candidate_fragment",
            "expert_user",
        )
        .prefetch_related("candidate__candidate_fragment__images")
        .order_by("-reviewed_at", "-id")
    )
    return [
        _serialize_decision_history_item(history, request)
        for history in histories
    ]


def _broken_edge_candidates(fragment):
    return list(fragment.broken_edge_candidates.all())


def _serialize_broken_edge_candidate(candidate):
    return {
        "id": candidate.id,
        "candidate_code": candidate.candidate_code,
        "local_id": candidate.local_id,
        "review_status": candidate.review_status,
        "review_status_label": candidate.get_review_status_display(),
        "score": round(_float_score(candidate.score), 4),
        "score_percent": round(_float_score(candidate.score) * 100, 1),
        "proposal_family": candidate.proposal_family,
        "proposal_family_label": candidate.get_proposal_family_display(),
        "proposal_source": candidate.proposal_source,
        "start_contour_index": candidate.start_contour_index,
        "end_contour_index": candidate.end_contour_index,
        "simplified_points": candidate.simplified_points,
        "metrics": candidate.metrics,
        "review_note": candidate.review_note,
        "reviewed_at": candidate.reviewed_at,
        "reviewed_by": (
            {
                "id": candidate.reviewed_by_id,
                "full_name": candidate.reviewed_by.full_name,
                "email": candidate.reviewed_by.email,
            }
            if candidate.reviewed_by is not None
            else None
        ),
        "generated_at": candidate.generated_at,
    }


def _broken_edge_summary(fragment):
    candidates = _broken_edge_candidates(fragment)
    status_counts = {
        BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED: 0,
        BrokenEdgeCandidate.ReviewStatus.APPROVED: 0,
        BrokenEdgeCandidate.ReviewStatus.REJECTED: 0,
        BrokenEdgeCandidate.ReviewStatus.UNCERTAIN: 0,
    }
    for candidate in candidates:
        status_counts[candidate.review_status] = status_counts.get(candidate.review_status, 0) + 1
    approved = status_counts[BrokenEdgeCandidate.ReviewStatus.APPROVED]
    uncertain = status_counts[BrokenEdgeCandidate.ReviewStatus.UNCERTAIN]
    auto_generated = status_counts[BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED]
    if approved:
        state = "approved"
    elif uncertain:
        state = "uncertain"
    elif auto_generated:
        state = "needs_review"
    elif candidates:
        state = "reviewed"
    else:
        state = "not_generated"
    return {
        "candidate_count": len(candidates),
        "status_counts": status_counts,
        "state": state,
        "state_label": _labelize(state),
    }


def _serialize_queue_record(fragment, request):
    latest_review = _latest_fragment_review(fragment)
    ai_candidates = [
        candidate
        for candidate in _candidate_list(fragment)
        if candidate.suggestion_source == AIMatchCandidate.SuggestionSource.AI
    ]
    expert_candidates = [
        candidate
        for candidate in _candidate_list(fragment)
        if candidate.suggestion_source == AIMatchCandidate.SuggestionSource.EXPERT
    ]
    top_ai_candidate = _top_candidate(fragment, AIMatchCandidate.SuggestionSource.AI)
    queue_state = _queue_state_for_fragment(fragment)
    review_priority = _priority_for_fragment(fragment)
    broken_edge_summary = _broken_edge_summary(fragment)

    return {
        **_fragment_reference(fragment, request),
        "queue_state": queue_state,
        "queue_state_label": _queue_state_label(queue_state),
        "review_priority": review_priority,
        "review_priority_label": _priority_label(review_priority),
        "status_line": _status_line_for_fragment(fragment),
        "ai_suggestion_count": len(ai_candidates),
        "expert_candidate_count": len(expert_candidates),
        "has_ai_suggestions": bool(ai_candidates),
        "broken_edge_candidate_count": broken_edge_summary["candidate_count"],
        "broken_edge_review_state": broken_edge_summary["state"],
        "broken_edge_review_state_label": broken_edge_summary["state_label"],
        "top_similarity_score": (
            round(_float_score(top_ai_candidate.score), 4)
            if top_ai_candidate is not None
            else None
        ),
        "top_similarity_percent": (
            round(_float_score(top_ai_candidate.score) * 100, 1)
            if top_ai_candidate is not None
            else None
        ),
        "top_merge_score": (
            round(_float_score(top_ai_candidate.merge_score), 4)
            if top_ai_candidate is not None and top_ai_candidate.merge_score is not None
            else None
        ),
        "top_merge_percent": (
            round(_float_score(top_ai_candidate.merge_score) * 100, 1)
            if top_ai_candidate is not None and top_ai_candidate.merge_score is not None
            else None
        ),
        "top_confidence_percent": (
            round(
                _float_score(
                    top_ai_candidate.confidence
                    if top_ai_candidate.confidence is not None
                    else top_ai_candidate.score
                )
                * 100,
                1,
            )
            if top_ai_candidate is not None
            else None
        ),
        "decision_status": _decision_status_for_review(latest_review),
        "decision_status_label": _decision_status_label(
            _decision_status_for_review(latest_review)
        ),
        "decision_note": latest_review.note if latest_review is not None else "",
        "decision_date": latest_review.reviewed_at if latest_review is not None else None,
        "decided_by": (
            {
                "id": latest_review.expert_user_id,
                "full_name": latest_review.expert_user.full_name,
                "email": latest_review.expert_user.email,
            }
            if latest_review is not None
            else None
        ),
        "expert_action": _expert_action_label_for_review(latest_review),
        "latest_review": _serialize_review(latest_review),
    }


def _has_value(value):
    return value is not None and str(value).strip() != ""


def _values_match(current_value, candidate_value):
    if not _has_value(current_value) or not _has_value(candidate_value):
        return False
    return str(current_value).strip().lower() == str(candidate_value).strip().lower()


def _manual_confidence(current_fragment, candidate_fragment):
    score = 0.35
    if _values_match(current_fragment.material, candidate_fragment.material):
        score += 0.2
    if current_fragment.fragment_part and (
        current_fragment.fragment_part == candidate_fragment.fragment_part
    ):
        score += 0.15
    if current_fragment.site_id == candidate_fragment.site_id:
        score += 0.1
    if (
        current_fragment.work_unit_id
        and current_fragment.work_unit_id == candidate_fragment.work_unit_id
    ):
        score += 0.1
    current_context = _context_summary(current_fragment)
    candidate_context = _context_summary(candidate_fragment)
    if (
        current_context is not None
        and candidate_context is not None
        and current_context["code"] == candidate_context["code"]
    ):
        score += 0.08
    if _values_match(current_fragment.color, candidate_fragment.color):
        score += 0.07
    return round(min(score, 0.98), 4)


def _manual_rationale(current_fragment, candidate_fragment):
    alignments = []
    if _values_match(current_fragment.material, candidate_fragment.material):
        alignments.append("material alignment")
    if current_fragment.fragment_part and (
        current_fragment.fragment_part == candidate_fragment.fragment_part
    ):
        alignments.append("fragment part overlap")
    if current_fragment.site_id == candidate_fragment.site_id:
        alignments.append("same excavation site")
    if (
        current_fragment.work_unit_id
        and current_fragment.work_unit_id == candidate_fragment.work_unit_id
    ):
        alignments.append("same work unit")

    if alignments:
        return (
            "Manual search surfaced this fragment because of "
            f"{', '.join(alignments[:3])}."
        )
    return (
        "Manual search surfaced this fragment as a broader archive comparison "
        "candidate that still requires expert checking."
    )


def _fit_indicators(current_fragment, candidate_fragment):
    indicators = []
    indicators.append(
        {
            "label": "Material alignment",
            "state": _comparison_alignment(
                current_fragment.material,
                candidate_fragment.material,
            ),
        }
    )
    if current_fragment.fragment_part and candidate_fragment.fragment_part:
        indicators.append(
            {
                "label": "Fragment profile",
                "state": (
                    "ALIGNED"
                    if current_fragment.fragment_part == candidate_fragment.fragment_part
                    else "CHECK_MANUALLY"
                ),
            }
        )

    current_context = _context_summary(current_fragment)
    candidate_context = _context_summary(candidate_fragment)
    indicators.append(
        {
            "label": "Context relationship",
            "state": (
                "ALIGNED"
                if current_context is not None
                and candidate_context is not None
                and current_context["code"] == candidate_context["code"]
                else "CHECK_MANUALLY"
            ),
        }
    )
    return indicators


def _candidate_source_label(candidate):
    if candidate.suggestion_source == AIMatchCandidate.SuggestionSource.EXPERT:
        return "Expert surfaced"
    return "AI surfaced"


def _candidate_match_id(candidate):
    payload = candidate.pipeline_payload or {}
    match_id = payload.get("match_id") or payload.get("source_match_id")
    return str(match_id) if match_id not in (None, "") else ""


def _candidate_pipeline_metrics(candidate):
    payload = candidate.pipeline_payload or {}
    score_components = payload.get("score_components")
    transform = payload.get("transform")
    if not isinstance(transform, dict):
        transform = {
            "rotation_degrees": payload.get("rotation_angle_degrees"),
            "offset_px": payload.get("translation_offset_px") or {},
        }
    matched_edge_ids = payload.get("matched_edge_ids")
    if not isinstance(matched_edge_ids, dict):
        matched_edge_ids = {
            "source": payload.get("edge_candidate_a_id", ""),
            "candidate": payload.get("edge_candidate_b_id", ""),
        }
    return {
        "match_id": _candidate_match_id(candidate),
        "status": candidate.pipeline_status,
        "status_label": _labelize(candidate.pipeline_status),
        "system_recommendation": payload.get("system_recommendation", ""),
        "review_flags": payload.get("review_flags") or [],
        "edge_candidate_a_id": payload.get("edge_candidate_a_id", ""),
        "edge_candidate_b_id": payload.get("edge_candidate_b_id", ""),
        "contact_length_ratio": payload.get("contact_length_ratio"),
        "contact_ratio": payload.get("contact_length_ratio"),
        "joined_edge_length_px": payload.get("joined_edge_length_px"),
        "edge_gap_mean_px": payload.get("edge_gap_mean_px"),
        "edge_gap_p90_px": payload.get("edge_gap_p90_px"),
        "edge_gap_max_px": payload.get("edge_gap_max_px"),
        "edge_gap_std_px": payload.get("edge_gap_std_px"),
        "gap_statistics_px": payload.get("gap_statistics_px") or {},
        "mask_overlap_ratio": payload.get("mask_overlap_ratio"),
        "mask_overlap_penalty": payload.get("mask_overlap_penalty"),
        "transform": transform,
        "rotation_angle_degrees": payload.get("rotation_angle_degrees"),
        "translation_offset_px": payload.get("translation_offset_px") or {},
        "matched_edge_ids": matched_edge_ids,
        "join_samples": payload.get("join_samples") or [],
        "preview_images": payload.get("preview_images") or {},
        "score_components": score_components if isinstance(score_components, dict) else {},
    }


def _serialize_candidate_card(
    current_fragment,
    candidate_fragment,
    request,
    candidate=None,
):
    if candidate is None:
        similarity = _manual_confidence(current_fragment, candidate_fragment)
        confidence = similarity
        merge_score = None
        reconstruction_score = None
        rationale = _manual_rationale(current_fragment, candidate_fragment)
        suggestion_source = "MANUAL_RESULT"
        source_label = "Manual result"
        latest_review = None
        suggestion_status = None
        suggestion_status_label = None
        candidate_id = None
        surfaced_by = None
        pipeline_status = ""
        pipeline_status_label = None
        pipeline_version = ""
        reconstruction_preview_url = None
        pipeline_metrics = {}
        match_id = ""
    else:
        similarity = _float_score(candidate.score)
        confidence = _optional_float_score(candidate.confidence)
        if confidence is None:
            confidence = similarity
        merge_score = _optional_float_score(candidate.merge_score)
        reconstruction_score = _optional_float_score(candidate.reconstruction_score)
        rationale = candidate.reason or _manual_rationale(current_fragment, candidate_fragment)
        suggestion_source = candidate.suggestion_source
        source_label = _candidate_source_label(candidate)
        latest_review = _latest_candidate_review(candidate)
        suggestion_status = candidate.suggestion_status
        suggestion_status_label = _labelize(candidate.suggestion_status)
        candidate_id = candidate.id
        surfaced_by = (
            {
                "id": candidate.surfaced_by_id,
                "full_name": candidate.surfaced_by.full_name,
                "email": candidate.surfaced_by.email,
            }
            if candidate.surfaced_by is not None
            else None
        )
        pipeline_status = candidate.pipeline_status
        pipeline_status_label = _labelize(candidate.pipeline_status)
        pipeline_version = candidate.pipeline_version
        reconstruction_preview_url = _absolute_file_url(
            request,
            candidate.reconstruction_preview,
        )
        pipeline_metrics = _candidate_pipeline_metrics(candidate)
        match_id = pipeline_metrics["match_id"]

    return {
        "candidate_id": candidate_id,
        "candidate_fragment_id": candidate_fragment.id,
        "source": suggestion_source,
        "source_label": source_label,
        "similarity_score": round(similarity, 4),
        "similarity_percent": round(similarity * 100, 1),
        "confidence_score": round(confidence, 4),
        "confidence_percent": round(confidence * 100, 1),
        "merge_score": None if merge_score is None else round(merge_score, 4),
        "merge_score_percent": _score_percent(merge_score),
        "reconstruction_score": (
            None if reconstruction_score is None else round(reconstruction_score, 4)
        ),
        "reconstruction_score_percent": _score_percent(reconstruction_score),
        "pipeline_status": pipeline_status,
        "pipeline_status_label": pipeline_status_label,
        "pipeline_version": pipeline_version,
        "pipeline_match_id": match_id,
        "pipeline_metrics": pipeline_metrics,
        "reconstruction_preview_url": reconstruction_preview_url,
        "suggestion_status": suggestion_status,
        "suggestion_status_label": suggestion_status_label,
        "surfaced_by": surfaced_by,
        "fragment": _fragment_reference(candidate_fragment, request),
        "combination": {
            "fragment_ids": [current_fragment.id, candidate_fragment.id],
            "fragment_codes": [
                current_fragment.fragment_code,
                candidate_fragment.fragment_code,
            ],
        },
        "rationale": rationale,
        "fit_indicators": _fit_indicators(current_fragment, candidate_fragment),
        "latest_review": _serialize_review(latest_review),
    }


def _comparison_alignment(current_value, candidate_value):
    if not _has_value(current_value) or not _has_value(candidate_value):
        return "CHECK_MANUALLY"
    if _values_match(current_value, candidate_value):
        return "ALIGNED"
    return "MISMATCH"


def _comparison_summary(confidence):
    if confidence >= 0.85:
        return (
            "Strong contextual and material alignment. This candidate is ready "
            "for final expert review."
        )
    if confidence >= 0.7:
        return (
            "Promising comparison lead, but one or more archaeological "
            "attributes still need manual checking."
        )
    return (
        "Useful comparison candidate, but the evidence still reads as cautious "
        "rather than conclusive."
    )


def _comparison_caution(current_fragment, candidate_fragment):
    if not _has_value(current_fragment.material) or not _has_value(candidate_fragment.material):
        return "Material classification is incomplete; verify it manually before final acceptance."
    if not _values_match(current_fragment.material, candidate_fragment.material):
        return "Material mismatch should be checked before any final acceptance."
    if current_fragment.site_id != candidate_fragment.site_id:
        return "Cross-site comparison looks useful, but provenance should be checked manually."
    return "Keep the visual evidence stable before finalizing the decision."


def _comparison_matrix(current_fragment, candidate_fragment):
    current_unit = current_fragment.work_unit.unit_code if current_fragment.work_unit else ""
    candidate_unit = (
        candidate_fragment.work_unit.unit_code if candidate_fragment.work_unit else ""
    )
    current_context = (_context_summary(current_fragment) or {}).get("code", "")
    candidate_context = (_context_summary(candidate_fragment) or {}).get("code", "")

    return [
        {
            "label": "Site",
            "current_value": current_fragment.site.name,
            "candidate_value": candidate_fragment.site.name,
            "alignment": _comparison_alignment(
                current_fragment.site.site_code,
                candidate_fragment.site.site_code,
            ),
        },
        {
            "label": "Unit",
            "current_value": current_unit,
            "candidate_value": candidate_unit,
            "alignment": _comparison_alignment(current_unit, candidate_unit),
        },
        {
            "label": "Context",
            "current_value": current_context,
            "candidate_value": candidate_context,
            "alignment": _comparison_alignment(current_context, candidate_context),
        },
        {
            "label": "Material",
            "current_value": current_fragment.material,
            "candidate_value": candidate_fragment.material,
            "alignment": _comparison_alignment(
                current_fragment.material,
                candidate_fragment.material,
            ),
        },
        {
            "label": "Fragment Part",
            "current_value": _labelize(current_fragment.fragment_part),
            "candidate_value": _labelize(candidate_fragment.fragment_part),
            "alignment": _comparison_alignment(
                current_fragment.fragment_part,
                candidate_fragment.fragment_part,
            ),
        },
        {
            "label": "Color",
            "current_value": current_fragment.color,
            "candidate_value": candidate_fragment.color,
            "alignment": _comparison_alignment(
                current_fragment.color,
                candidate_fragment.color,
            ),
        },
    ]


def _decision_preview(fragment, candidate, decision):
    if decision == ExpertReview.Decision.APPROVED:
        return f"{fragment.fragment_code} will be marked as matched with {candidate.candidate_fragment.fragment_code}."
    if decision == ExpertReview.Decision.REJECTED:
        return f"{candidate.candidate_fragment.fragment_code} will be rejected for {fragment.fragment_code}."
    return f"{fragment.fragment_code} will remain under review while more context is requested."


def _activity_role_map(site, user_ids):
    memberships = SiteMembership.objects.filter(
        site=site,
        is_active=True,
        user_id__in=[user_id for user_id in user_ids if user_id],
    ).select_related("role")
    return {membership.user_id: membership.role.name for membership in memberships}


def _activity_action_label(value):
    return {
        "MATCH_APPROVED": "Match approved",
        "MATCH_REJECTED": "Match rejected",
        "MORE_REVIEW_REQUESTED": "More review requested",
        "EXPERT_SURFACED": "Expert surfaced candidate",
    }.get(value, _labelize(value))


def _activity_items_for_site(site):
    field_activities = list(
        FragmentActivity.objects.filter(site=site)
        .select_related("fragment", "fragment__work_unit", "actor")
        .order_by("-created_at", "-id")
    )
    expert_reviews = list(
        ExpertReview.objects.filter(candidate__source_fragment__site=site)
        .select_related(
            "candidate",
            "candidate__source_fragment",
            "candidate__source_fragment__work_unit",
            "candidate__candidate_fragment",
            "expert_user",
        )
        .order_by("-reviewed_at", "-id")
    )
    expert_candidates = list(
        AIMatchCandidate.objects.filter(
            source_fragment__site=site,
            suggestion_source=AIMatchCandidate.SuggestionSource.EXPERT,
        )
        .select_related(
            "source_fragment",
            "source_fragment__work_unit",
            "candidate_fragment",
            "surfaced_by",
        )
        .order_by("-generated_at", "-id")
    )

    user_ids = (
        [activity.actor_id for activity in field_activities if activity.actor_id]
        + [review.expert_user_id for review in expert_reviews]
        + [
            candidate.surfaced_by_id
            for candidate in expert_candidates
            if candidate.surfaced_by_id
        ]
    )
    role_map = _activity_role_map(site, user_ids)
    items = []

    for activity in field_activities:
        person_name = activity.actor.full_name if activity.actor is not None else "System"
        role_name = role_map.get(activity.actor_id)
        items.append(
            {
                "id": f"field-{activity.id}",
                "timestamp": activity.created_at,
                "person_name": person_name,
                "person_id": activity.actor_id,
                "role": role_name,
                "role_label": _role_label(role_name) if role_name else "System",
                "action": activity.action,
                "action_label": _activity_action_label(activity.action),
                "related_code": activity.fragment.fragment_code,
                "unit_code": (
                    activity.fragment.work_unit.unit_code
                    if activity.fragment.work_unit is not None
                    else ""
                ),
                "site_name": site.name,
                "description": activity.description,
            }
        )

    for review in expert_reviews:
        action = {
            ExpertReview.Decision.APPROVED: "MATCH_APPROVED",
            ExpertReview.Decision.REJECTED: "MATCH_REJECTED",
            ExpertReview.Decision.NEEDS_REVIEW: "MORE_REVIEW_REQUESTED",
        }[review.decision]
        items.append(
            {
                "id": f"review-{review.id}",
                "timestamp": review.reviewed_at,
                "person_name": review.expert_user.full_name,
                "person_id": review.expert_user_id,
                "role": Role.Name.EXPERT_ARCHAEOLOGIST,
                "role_label": "Expert",
                "action": action,
                "action_label": _activity_action_label(action),
                "related_code": review.candidate.source_fragment.fragment_code,
                "unit_code": (
                    review.candidate.source_fragment.work_unit.unit_code
                    if review.candidate.source_fragment.work_unit is not None
                    else ""
                ),
                "site_name": site.name,
                "description": review.note
                or (
                    f"{review.expert_user.full_name} recorded an expert review "
                    f"decision for {review.candidate.source_fragment.fragment_code}."
                ),
            }
        )

    for candidate in expert_candidates:
        actor_name = (
            candidate.surfaced_by.full_name
            if candidate.surfaced_by is not None
            else "Expert user"
        )
        items.append(
            {
                "id": f"candidate-{candidate.id}",
                "timestamp": candidate.generated_at,
                "person_name": actor_name,
                "person_id": candidate.surfaced_by_id,
                "role": Role.Name.EXPERT_ARCHAEOLOGIST,
                "role_label": "Expert",
                "action": "EXPERT_SURFACED",
                "action_label": _activity_action_label("EXPERT_SURFACED"),
                "related_code": candidate.candidate_fragment.fragment_code,
                "unit_code": (
                    candidate.source_fragment.work_unit.unit_code
                    if candidate.source_fragment.work_unit is not None
                    else ""
                ),
                "site_name": site.name,
                "description": candidate.reason
                or (
                    f"{actor_name} surfaced {candidate.candidate_fragment.fragment_code} "
                    f"for {candidate.source_fragment.fragment_code}."
                ),
            }
        )

    items.sort(key=lambda item: item["timestamp"], reverse=True)
    return items


class ExpertDashboardView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        site = membership.site
        queue_fragments = list(_queue_queryset_for_site(site))
        queue_items = [_serialize_queue_record(fragment, request) for fragment in queue_fragments]
        active_queue_items = [
            item for item in queue_items if item.get("queue_state") in ACTIVE_QUEUE_STATES
        ]
        active_queue_items.sort(key=_queue_record_sort_key)

        lead_case = active_queue_items[0] if active_queue_items else None
        site_reviews = ExpertReview.objects.filter(candidate__source_fragment__site=site)
        site_ai_candidates = AIMatchCandidate.objects.filter(
            source_fragment__site=site,
            suggestion_source=AIMatchCandidate.SuggestionSource.AI,
        )
        activity_items = _activity_items_for_site(site)

        return Response(
            {
                "active_site": _serialize_site(site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "overview": {
                    "pending_review_count": sum(
                        1
                        for item in active_queue_items
                        if item["queue_state"] in ACTIVE_QUEUE_STATES
                    ),
                    "ai_suggested_matches_count": site_ai_candidates.count(),
                    "approved_count": site_reviews.filter(
                        decision=ExpertReview.Decision.APPROVED
                    ).count(),
                    "rejected_count": site_reviews.filter(
                        decision=ExpertReview.Decision.REJECTED
                    ).count(),
                },
                "lead_case": lead_case,
                "recent_activity": activity_items[:2],
            }
        )


def _queue_record_search_text(record):
    site = record.get("site") or {}
    unit = record.get("unit") or {}
    context = record.get("context") or {}
    find_spot = record.get("find_spot") or {}
    values = (
        record.get("code"),
        record.get("title"),
        record.get("material"),
        record.get("color"),
        site.get("site_code"),
        site.get("name"),
        unit.get("unit_code"),
        unit.get("title"),
        context.get("code"),
        context.get("title"),
        find_spot.get("spot_code"),
        find_spot.get("title"),
    )
    return " ".join(str(value) for value in values if value).lower()


def _queue_record_sort_key(record):
    timestamp = record.get("updated_at") or record.get("created_at")
    timestamp_value = timestamp.timestamp() if timestamp is not None else 0
    return (
        -int(record.get("ai_suggestion_count") or 0),
        {"high": 0, "medium": 1, "low": 2}.get(record.get("review_priority"), 3),
        -timestamp_value,
        -int(record.get("id") or 0),
    )


class ExpertQueueView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        serializer = ExpertQueueQuerySerializer(data=request.query_params)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        records = [
            _serialize_queue_record(fragment, request)
            for fragment in _queue_queryset_for_site(membership.site)
        ]

        search_value = (data.get("search") or "").strip().lower()
        if search_value:
            records = [
                record
                for record in records
                if search_value in _queue_record_search_text(record)
            ]

        requested_status = data.get("status") or ""
        if requested_status:
            records = [
                record
                for record in records
                if record.get("queue_state") == requested_status
            ]
        else:
            records = [
                record
                for record in records
                if record.get("queue_state") in ACTIVE_QUEUE_STATES
            ]
        if data.get("priority"):
            records = [
                record
                for record in records
                if record.get("review_priority") == data["priority"]
            ]
        if data.get("ai_only"):
            records = [record for record in records if record.get("has_ai_suggestions")]

        records.sort(key=_queue_record_sort_key)

        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "records": records,
                "summary": {
                    "total": len(records),
                    "pending": sum(
                        1 for record in records if record.get("queue_state") == "pending"
                    ),
                    "in_review": sum(
                        1
                        for record in records
                        if record.get("queue_state") == "in_review"
                    ),
                    "matched": sum(
                        1 for record in records if record.get("queue_state") == "matched"
                    ),
                    "rejected": sum(
                        1 for record in records if record.get("queue_state") == "rejected"
                    ),
                    "needs_attention": sum(
                        1
                        for record in records
                        if record.get("queue_state") == "needs_attention"
                    ),
                },
                "available_filters": {
                    "statuses": [
                        {"value": value, "label": label}
                        for value, label in EXPERT_QUEUE_STATUS_CHOICES
                    ],
                    "priorities": [
                        {"value": "high", "label": "High"},
                        {"value": "medium", "label": "Medium"},
                        {"value": "low", "label": "Low"},
                    ],
                },
            }
        )


class ExpertCaseReviewView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, fragment_id, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        fragment = get_object_or_404(_fragment_queryset(), pk=fragment_id, site=membership.site)
        latest_review = _latest_fragment_review(fragment)
        ai_candidates = [
            candidate
            for candidate in _candidate_list(fragment)
            if candidate.suggestion_source == AIMatchCandidate.SuggestionSource.AI
        ]
        top_candidate = _top_candidate(fragment, AIMatchCandidate.SuggestionSource.AI)
        broken_edge_candidates = _broken_edge_candidates(fragment)
        broken_edge_candidates.sort(key=lambda candidate: _float_score(candidate.score), reverse=True)
        decision_result = _decision_result_for_review(fragment, latest_review, request)
        decision_status = decision_result["decision_status"]
        accepted_candidate = (
            decision_result["candidate"] if decision_status == "accepted" else None
        )
        rejected_candidate = (
            decision_result["candidate"] if decision_status == "rejected" else None
        )

        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "fragment": _fragment_reference(fragment, request),
                "decision_status": decision_status,
                "decision_status_label": decision_result["decision_status_label"],
                "accepted_candidate": accepted_candidate,
                "rejected_candidate": rejected_candidate,
                "decision_note": decision_result["decision_note"],
                "decision_date": decision_result["decision_date"],
                "decided_by": decision_result["decided_by"],
                "expert_action": decision_result["expert_action"],
                "match_result": (
                    decision_result if decision_status == "accepted" else None
                ),
                "review_result": decision_result,
                "decision_history": _decision_history_for_fragment(fragment, request),
                "case_summary": {
                    "queue_state": _queue_state_for_fragment(fragment),
                    "queue_state_label": _queue_state_label(_queue_state_for_fragment(fragment)),
                    "review_priority": _priority_for_fragment(fragment),
                    "review_priority_label": _priority_label(_priority_for_fragment(fragment)),
                    "status_line": _status_line_for_fragment(fragment),
                    "decision_status": decision_status,
                    "decision_status_label": decision_result["decision_status_label"],
                    "decision_note": decision_result["decision_note"],
                    "decision_date": decision_result["decision_date"],
                    "decided_by": decision_result["decided_by"],
                    "expert_action": decision_result["expert_action"],
                    "review_result": decision_result,
                    "ai_suggestion_count": len(ai_candidates),
                    "top_similarity_percent": (
                        round(_float_score(top_candidate.score) * 100, 1)
                        if top_candidate is not None
                        else None
                    ),
                    "top_merge_percent": (
                        round(_float_score(top_candidate.merge_score) * 100, 1)
                        if top_candidate is not None and top_candidate.merge_score is not None
                        else None
                    ),
                    "top_confidence_percent": (
                        round(
                            _float_score(
                                top_candidate.confidence
                                if top_candidate.confidence is not None
                                else top_candidate.score
                            )
                            * 100,
                            1,
                        )
                        if top_candidate is not None
                        else None
                    ),
                    "latest_review": _serialize_review(latest_review),
                },
                "overview": {
                    "object_summary": fragment.description or fragment.condition_note,
                    "field_note": fragment.field_note,
                    "condition_note": fragment.condition_note,
                },
                "broken_edges": {
                    "summary": _broken_edge_summary(fragment),
                    "candidates": [
                        _serialize_broken_edge_candidate(candidate)
                        for candidate in broken_edge_candidates
                    ],
                },
                "context": {
                    "site": _serialize_site(fragment.site, request),
                    "unit": _unit_summary(fragment),
                    "context": _context_summary(fragment),
                    "find_spot": _find_spot_summary(fragment),
                },
                "notes_and_reasoning": {
                    "field_note": fragment.field_note,
                    "description": fragment.description,
                    "ai_context": top_candidate.reason if top_candidate is not None else "",
                    "latest_review_note": latest_review.note if latest_review else "",
                },
            }
        )


class ExpertMatchExplorerView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, fragment_id, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        serializer = ExpertMatchExplorerQuerySerializer(data=request.query_params)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        fragment = get_object_or_404(_fragment_queryset(), pk=fragment_id, site=membership.site)
        ai_candidates = [
            _serialize_candidate_card(
                fragment,
                candidate.candidate_fragment,
                request,
                candidate=candidate,
            )
            for candidate in _candidate_list(fragment)
            if candidate.suggestion_source == AIMatchCandidate.SuggestionSource.AI
        ]
        ai_candidates.sort(key=lambda item: item["confidence_score"], reverse=True)

        manual_queryset = (
            _photo_backed_archive_queryset()
            .filter(site=fragment.site)
            .exclude(pk=fragment.pk)
        )
        search_value = (data.get("search") or "").strip()
        if search_value:
            manual_queryset = manual_queryset.filter(
                Q(fragment_code__icontains=search_value)
                | Q(title__icontains=search_value)
                | Q(description__icontains=search_value)
                | Q(material__icontains=search_value)
                | Q(color__icontains=search_value)
                | Q(fragment_part__icontains=search_value)
                | Q(condition_note__icontains=search_value)
                | Q(field_note__icontains=search_value)
                | Q(site__site_code__icontains=search_value)
                | Q(site__name__icontains=search_value)
                | Q(work_unit__unit_code__icontains=search_value)
                | Q(work_unit__title__icontains=search_value)
                | Q(work_unit__sector__icontains=search_value)
                | Q(work_unit__trench__icontains=search_value)
                | Q(work_unit__layer__icontains=search_value)
                | Q(work_unit__context_code__icontains=search_value)
                | Q(find_spot__spot_code__icontains=search_value)
                | Q(find_spot__title__icontains=search_value)
                | Q(find_spot__operational_note__icontains=search_value)
                | Q(find_spot__manual_description__icontains=search_value)
                | Q(find_spot__sector__icontains=search_value)
                | Q(find_spot__trench__icontains=search_value)
                | Q(find_spot__layer__icontains=search_value)
                | Q(find_spot__context_locus__code__icontains=search_value)
                | Q(find_spot__context_locus__title__icontains=search_value)
                | Q(find_spot__context_locus__description__icontains=search_value)
            )
        if data.get("site") and data["site"] != fragment.site_id:
            manual_queryset = manual_queryset.none()
        if data.get("unit"):
            manual_queryset = manual_queryset.filter(work_unit_id=data["unit"])
        if data.get("material"):
            manual_queryset = manual_queryset.filter(
                material__iexact=data["material"].strip()
            )
        if data.get("context"):
            context_value = data["context"].strip()
            manual_queryset = manual_queryset.filter(
                Q(find_spot__context_locus__code__icontains=context_value)
                | Q(work_unit__context_code__icontains=context_value)
            )
        if data.get("date_from"):
            manual_queryset = manual_queryset.filter(
                created_at__date__gte=data["date_from"]
            )
        if data.get("date_to"):
            manual_queryset = manual_queryset.filter(
                created_at__date__lte=data["date_to"]
            )

        manual_results = []
        for candidate_fragment in manual_queryset.order_by(
            "-updated_at",
            "fragment_code",
        )[:12]:
            manual_results.append(
                _serialize_candidate_card(
                    fragment,
                    candidate_fragment,
                    request,
                )
            )

        archive_fragments = list(
            _photo_backed_archive_queryset()
            .filter(site=fragment.site)
            .exclude(pk=fragment.pk)
        )
        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "fragment": _fragment_reference(fragment, request),
                "mode": data["mode"],
                "ai_suggestions": ai_candidates,
                "manual_results": manual_results,
                "available_filters": {
                    "sites": [
                        {"id": site_id, "site_code": site_code, "name": name}
                        for site_id, site_code, name in sorted(
                            {
                                (item.site_id, item.site.site_code, item.site.name)
                                for item in archive_fragments
                            }
                        )
                    ],
                    "units": [
                        {"id": unit_id, "unit_code": unit_code}
                        for unit_id, unit_code in sorted(
                            {
                                (item.work_unit_id, item.work_unit.unit_code)
                                for item in archive_fragments
                                if item.work_unit_id
                            }
                        )
                    ],
                    "materials": sorted(
                        {item.material for item in archive_fragments if item.material}
                    ),
                },
            }
        )


class ExpertComparisonView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, fragment_id, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        serializer = ExpertComparisonQuerySerializer(data=request.query_params)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        fragment = get_object_or_404(_fragment_queryset(), pk=fragment_id, site=membership.site)
        candidate = data.get("candidate_id")
        candidate_fragment = data.get("candidate_fragment")

        if candidate is not None:
            if candidate.source_fragment_id != fragment.id:
                return Response(
                    {"detail": "The selected candidate does not belong to this fragment."},
                    status=400,
                )
            candidate_fragment = candidate.candidate_fragment

        candidate_card = _serialize_candidate_card(
            fragment,
            candidate_fragment,
            request,
            candidate=candidate,
        )
        confidence = candidate_card["confidence_score"]

        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "fragment": _fragment_reference(fragment, request),
                "candidate": candidate_card,
                "comparison": {
                    "summary": _comparison_summary(confidence),
                    "caution": _comparison_caution(fragment, candidate_fragment),
                    "confidence_score": confidence,
                    "confidence_percent": candidate_card["confidence_percent"],
                    "similarity_score": candidate_card["similarity_score"],
                    "similarity_percent": candidate_card["similarity_percent"],
                    "merge_score": candidate_card["merge_score"],
                    "merge_score_percent": candidate_card["merge_score_percent"],
                    "reconstruction_score": candidate_card["reconstruction_score"],
                    "reconstruction_score_percent": candidate_card[
                        "reconstruction_score_percent"
                    ],
                    "pipeline_status": candidate_card["pipeline_status"],
                    "pipeline_status_label": candidate_card["pipeline_status_label"],
                    "pipeline_metrics": candidate_card["pipeline_metrics"],
                    "reconstruction_preview_url": candidate_card[
                        "reconstruction_preview_url"
                    ],
                    "source_label": candidate_card["source_label"],
                    "attribute_matrix": _comparison_matrix(fragment, candidate_fragment),
                    "observed_notes": {
                        "current_fragment": fragment.field_note or fragment.description,
                        "candidate_fragment": (
                            candidate_fragment.field_note or candidate_fragment.description
                        ),
                    },
                    "evidence": {
                        "summary": candidate_card["rationale"],
                        "fit_indicators": candidate_card["fit_indicators"],
                    },
                },
            }
        )


class ExpertDecisionView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, fragment_id, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        serializer = ExpertDecisionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        fragment = get_object_or_404(_fragment_queryset(), pk=fragment_id, site=membership.site)
        candidate = data.get("candidate_id")
        candidate_fragment = data.get("candidate_fragment")

        if candidate is not None:
            if candidate.source_fragment_id != fragment.id:
                return Response(
                    {"detail": "The selected candidate does not belong to this fragment."},
                    status=400,
                )
        else:
            if candidate_fragment.id == fragment.id:
                return Response(
                    {"detail": "A fragment cannot be compared with itself."},
                    status=400,
                )
            candidate, created = AIMatchCandidate.objects.get_or_create(
                source_fragment=fragment,
                candidate_fragment=candidate_fragment,
                defaults={
                    "score": _manual_confidence(fragment, candidate_fragment),
                    "suggestion_source": AIMatchCandidate.SuggestionSource.EXPERT,
                    "surfaced_by": request.user,
                    "rank_order": AIMatchCandidate.objects.filter(
                        source_fragment=fragment
                    ).count()
                    + 1,
                    "reason": _manual_rationale(fragment, candidate_fragment),
                    "generated_at": timezone.now(),
                },
            )
            if not created and candidate.surfaced_by_id is None:
                candidate.surfaced_by = request.user
                candidate.save(update_fields=("surfaced_by", "updated_at"))

        decision_map = {
            "ACCEPT": ExpertReview.Decision.APPROVED,
            "REJECT": ExpertReview.Decision.REJECTED,
            "NEEDS_MORE_REVIEW": ExpertReview.Decision.NEEDS_REVIEW,
        }
        review_decision = decision_map[data["decision"]]
        note = data.get("note") or ""

        with transaction.atomic():
            reviewed_at = timezone.now()
            review, _ = ExpertReview.objects.update_or_create(
                candidate=candidate,
                expert_user=request.user,
                defaults={
                    "decision": review_decision,
                    "note": note,
                    "reviewed_at": reviewed_at,
                },
            )
            ExpertReviewDecisionHistory.objects.create(
                candidate=candidate,
                expert_user=request.user,
                decision=review_decision,
                note=note,
                reviewed_at=reviewed_at,
            )
            candidate.suggestion_status = AIMatchCandidate.SuggestionStatus.REVIEWED
            candidate.save(update_fields=("suggestion_status", "updated_at"))

            fragment.current_reviewer = request.user
            if review_decision == ExpertReview.Decision.APPROVED:
                fragment.status = CeramicFragment.Status.MATCHED
                candidate_fragment = candidate.candidate_fragment
                if candidate_fragment.status != CeramicFragment.Status.MATCHED:
                    candidate_fragment.status = CeramicFragment.Status.MATCHED
                    candidate_fragment.current_reviewer = request.user
                    candidate_fragment.save(
                        update_fields=(
                            "current_reviewer",
                            "status",
                            "updated_at",
                        )
                    )
            elif review_decision == ExpertReview.Decision.REJECTED:
                remaining_candidates = AIMatchCandidate.objects.filter(
                    source_fragment=fragment
                ).exclude(pk=candidate.pk)
                fragment.status = (
                    CeramicFragment.Status.UNDER_REVIEW
                    if remaining_candidates.exists()
                    else CeramicFragment.Status.PENDING_REVIEW
                )
            else:
                fragment.status = CeramicFragment.Status.UNDER_REVIEW
            fragment.save(update_fields=("current_reviewer", "status", "updated_at"))

        decision_result = _decision_result_for_review(fragment, review, request)
        decision_status = decision_result["decision_status"]

        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "fragment": _fragment_reference(fragment, request),
                "candidate": _serialize_candidate_card(
                    fragment,
                    candidate.candidate_fragment,
                    request,
                    candidate=candidate,
                ),
                "decision_status": decision_status,
                "decision_status_label": decision_result["decision_status_label"],
                "accepted_candidate": (
                    decision_result["candidate"]
                    if decision_status == "accepted"
                    else None
                ),
                "rejected_candidate": (
                    decision_result["candidate"]
                    if decision_status == "rejected"
                    else None
                ),
                "decision_note": decision_result["decision_note"],
                "decision_date": decision_result["decision_date"],
                "decided_by": decision_result["decided_by"],
                "expert_action": decision_result["expert_action"],
                "match_result": (
                    decision_result if decision_status == "accepted" else None
                ),
                "review_result": decision_result,
                "decision_history": _decision_history_for_fragment(fragment, request),
                "decision": {
                    "id": review.id,
                    "decision": review.decision,
                    "decision_label": review.get_decision_display(),
                    "note": review.note,
                    "reviewed_at": review.reviewed_at,
                    "result_preview": _decision_preview(fragment, candidate, review.decision),
                },
            }
        )


class ExpertBrokenEdgeCandidatesView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, fragment_id, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        fragment = get_object_or_404(_fragment_queryset(), pk=fragment_id, site=membership.site)
        candidates = _broken_edge_candidates(fragment)
        candidates.sort(key=lambda candidate: _float_score(candidate.score), reverse=True)

        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "fragment": _fragment_reference(fragment, request),
                "summary": _broken_edge_summary(fragment),
                "candidates": [
                    _serialize_broken_edge_candidate(candidate)
                    for candidate in candidates
                ],
            }
        )


class ExpertBrokenEdgeCandidateReviewView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, fragment_id, candidate_id, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        fragment = get_object_or_404(_fragment_queryset(), pk=fragment_id, site=membership.site)
        candidate = get_object_or_404(
            BrokenEdgeCandidate.objects.select_related("fragment", "reviewed_by"),
            pk=candidate_id,
            fragment=fragment,
        )
        serializer = ExpertBrokenEdgeReviewSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        candidate = review_broken_edge_candidate(
            candidate,
            serializer.validated_data["review_status"],
            request.user,
            serializer.validated_data.get("note") or "",
        )
        fragment = get_object_or_404(_fragment_queryset(), pk=fragment.id, site=membership.site)

        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "fragment": _fragment_reference(fragment, request),
                "candidate": _serialize_broken_edge_candidate(candidate),
                "summary": _broken_edge_summary(fragment),
            }
        )


class ExpertActivityView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, *args, **kwargs):
        membership = _expert_membership_or_403(request.user)
        serializer = ExpertActivityQuerySerializer(data=request.query_params)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        items = _activity_items_for_site(membership.site)
        available_people = sorted({item["person_name"] for item in items if item["person_name"]})
        available_units = sorted({item["unit_code"] for item in items if item["unit_code"]})
        available_actions = sorted({item["action"] for item in items if item["action"]})

        if data.get("date"):
            items = [
                item
                for item in items
                if timezone.localtime(item["timestamp"]).date() == data["date"]
            ]
        else:
            if data.get("date_from"):
                items = [
                    item
                    for item in items
                    if timezone.localtime(item["timestamp"]).date() >= data["date_from"]
                ]
            if data.get("date_to"):
                items = [
                    item
                    for item in items
                    if timezone.localtime(item["timestamp"]).date() <= data["date_to"]
                ]

        person_value = (data.get("person") or "").strip().lower()
        if person_value:
            items = [
                item for item in items if person_value in item["person_name"].lower()
            ]

        if data.get("role") and data["role"] != "ALL":
            items = [item for item in items if item["role"] == data["role"]]

        if data.get("activity_type"):
            items = [item for item in items if item["action"] == data["activity_type"]]

        unit_code_value = (data.get("unit_code") or "").strip().lower()
        if unit_code_value:
            items = [item for item in items if unit_code_value in item["unit_code"].lower()]

        return Response(
            {
                "active_site": _serialize_site(membership.site, request),
                "current_role": membership.role.name,
                "current_role_label": _role_label(membership.role.name),
                "filters": {
                    "people": available_people,
                    "roles": [
                        Role.Name.FIELD_STAFF,
                        Role.Name.EXPERT_ARCHAEOLOGIST,
                    ],
                    "activity_types": available_actions,
                    "units": available_units,
                },
                "items": items,
            }
        )
