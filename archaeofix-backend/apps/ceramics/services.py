from decimal import Decimal, InvalidOperation

from django.db import transaction
from django.utils import timezone

from .models import BrokenEdgeCandidate


STATUS_MAP = {
    "auto_generated": BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED,
    "auto-generated": BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED,
    "candidate": BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED,
    "approved": BrokenEdgeCandidate.ReviewStatus.APPROVED,
    "accepted": BrokenEdgeCandidate.ReviewStatus.APPROVED,
    "rejected": BrokenEdgeCandidate.ReviewStatus.REJECTED,
    "uncertain": BrokenEdgeCandidate.ReviewStatus.UNCERTAIN,
    BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED: BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED,
    BrokenEdgeCandidate.ReviewStatus.APPROVED: BrokenEdgeCandidate.ReviewStatus.APPROVED,
    BrokenEdgeCandidate.ReviewStatus.REJECTED: BrokenEdgeCandidate.ReviewStatus.REJECTED,
    BrokenEdgeCandidate.ReviewStatus.UNCERTAIN: BrokenEdgeCandidate.ReviewStatus.UNCERTAIN,
}

FAMILY_MAP = {
    "jagged": BrokenEdgeCandidate.ProposalFamily.JAGGED,
    "long_straight": BrokenEdgeCandidate.ProposalFamily.LONG_STRAIGHT,
    "long-straight": BrokenEdgeCandidate.ProposalFamily.LONG_STRAIGHT,
    "mixed": BrokenEdgeCandidate.ProposalFamily.MIXED,
    BrokenEdgeCandidate.ProposalFamily.JAGGED: BrokenEdgeCandidate.ProposalFamily.JAGGED,
    BrokenEdgeCandidate.ProposalFamily.LONG_STRAIGHT: BrokenEdgeCandidate.ProposalFamily.LONG_STRAIGHT,
    BrokenEdgeCandidate.ProposalFamily.MIXED: BrokenEdgeCandidate.ProposalFamily.MIXED,
}


def normalize_broken_edge_status(value):
    normalized = str(value or "").strip()
    if not normalized:
        return BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED
    mapped = STATUS_MAP.get(normalized)
    if mapped:
        return mapped
    return STATUS_MAP.get(
        normalized.lower().replace(" ", "_"),
        BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED,
    )


def normalize_proposal_family(value):
    normalized = str(value or "").strip()
    if not normalized:
        return BrokenEdgeCandidate.ProposalFamily.UNKNOWN
    mapped = FAMILY_MAP.get(normalized)
    if mapped:
        return mapped
    return FAMILY_MAP.get(
        normalized.lower().replace(" ", "_"),
        BrokenEdgeCandidate.ProposalFamily.UNKNOWN,
    )


def score_decimal(value):
    try:
        score = Decimal(str(value if value is not None else "0"))
    except (InvalidOperation, ValueError):
        score = Decimal("0")
    return max(Decimal("0"), min(Decimal("1"), score)).quantize(Decimal("0.00001"))


def should_preserve_review(existing, incoming_status):
    if existing is None:
        return False
    reviewed_statuses = {
        BrokenEdgeCandidate.ReviewStatus.APPROVED,
        BrokenEdgeCandidate.ReviewStatus.REJECTED,
        BrokenEdgeCandidate.ReviewStatus.UNCERTAIN,
    }
    return (
        existing.review_status in reviewed_statuses
        and incoming_status == BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED
    )


@transaction.atomic
def upsert_broken_edge_candidates(fragment, payload, image=None):
    task_outputs = payload.get("task1_outputs", {})
    created_or_updated = []
    for item in payload.get("candidates", []):
        candidate_code = item.get("candidate_id") or item.get("local_id")
        if not candidate_code:
            continue

        incoming_status = normalize_broken_edge_status(item.get("status"))
        existing = BrokenEdgeCandidate.objects.filter(
            fragment=fragment,
            candidate_code=candidate_code,
        ).first()
        preserve_review = should_preserve_review(existing, incoming_status)

        defaults = {
            "image": image,
            "local_id": item.get("local_id", ""),
            "source_mask_path": task_outputs.get("mask", ""),
            "source_contour_path": task_outputs.get("contour", ""),
            "start_contour_index": item.get("start_contour_index") or item.get("start_index") or 0,
            "end_contour_index": item.get("end_contour_index") or item.get("end_index") or 0,
            "contour_points": item.get("contour_points") or [],
            "simplified_points": item.get("simplified_points") or [],
            "metrics": item.get("metrics") or {},
            "score_components": item.get("score_components")
            or item.get("score_breakdown")
            or {},
            "score": score_decimal(item.get("candidate_score", item.get("score"))),
            "proposal_family": normalize_proposal_family(item.get("proposal_family")),
            "proposal_source": item.get("proposal_source", ""),
            "generated_at": timezone.now(),
            "source_payload": item,
        }
        if not preserve_review:
            defaults.update(
                {
                    "review_status": incoming_status,
                    "review_note": item.get("review_note", ""),
                    "reviewed_at": None
                    if incoming_status == BrokenEdgeCandidate.ReviewStatus.AUTO_GENERATED
                    else timezone.now(),
                }
            )

        candidate, _ = BrokenEdgeCandidate.objects.update_or_create(
            fragment=fragment,
            candidate_code=candidate_code,
            defaults=defaults,
        )
        created_or_updated.append(candidate)

    return created_or_updated


@transaction.atomic
def review_broken_edge_candidate(candidate, status, reviewer, note=""):
    candidate.review_status = normalize_broken_edge_status(status)
    candidate.review_note = note or ""
    candidate.reviewed_by = reviewer
    candidate.reviewed_at = timezone.now()
    candidate.save(
        update_fields=(
            "review_status",
            "review_note",
            "reviewed_by",
            "reviewed_at",
            "updated_at",
        )
    )
    return candidate
