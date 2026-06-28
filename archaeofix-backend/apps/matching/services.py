import sys
from collections import defaultdict
from decimal import Decimal, InvalidOperation
import logging
from pathlib import Path

from django.conf import settings
from django.core.files import File
from django.db import transaction
from django.utils import timezone

from apps.ceramics.models import CeramicFragment

from .models import AIMatchCandidate
from .models import FragmentEmbedding


EDGE_CONTACT_PIPELINE_TASK = "fragment_edge_contact_matching"
DEFAULT_EDGE_CONTACT_TOP_MATCHES = 120
DEFAULT_EDGE_CONTACT_TOP_K_PER_FRAGMENT = 30
DEFAULT_EDGE_CONTACT_FINAL_TOP_K_PER_FRAGMENT = 6
logger = logging.getLogger(__name__)


def queue_fragment_embedding_generation(fragment, model_name="placeholder-model"):
    with transaction.atomic():
        embedding, _ = FragmentEmbedding.objects.get_or_create(
            fragment=fragment,
            model_name=model_name,
        )

        from .tasks import generate_fragment_embedding

        async_result = generate_fragment_embedding.delay(fragment.id, model_name)

    return async_result, embedding


def queue_edge_contact_matching_for_fragment(fragment):
    """Queue the default edge/contact matcher after a fragment photo changes."""

    def _enqueue():
        from .tasks import run_edge_contact_matching_for_fragment

        try:
            run_edge_contact_matching_for_fragment.delay(fragment.id)
        except Exception:
            logger.exception("Could not queue edge/contact matching for fragment %s", fragment.id)

    transaction.on_commit(_enqueue)


def run_edge_contact_matching_for_fragment_id(fragment_id, output_root=None):
    """Run the local edge/contact matcher for the fragment's current site."""

    fragment = CeramicFragment.objects.select_related("site").get(pk=fragment_id)
    fragments = list(
        CeramicFragment.objects.filter(site=fragment.site)
        .prefetch_related("images")
        .order_by("id")
    )
    fragments = [item for item in fragments if _primary_image_path(item) is not None]
    if len(fragments) < 2:
        return {
            "status": "not_enough_fragments",
            "fragment_id": fragment_id,
            "site_id": fragment.site_id,
            "fragment_count": len(fragments),
        }

    ai_root = settings.ROOT_DIR / "archaeofixAI"
    if str(ai_root) not in sys.path:
        sys.path.insert(0, str(ai_root))

    try:
        from archaeofix_segmentation import PipelineConfig, process_records
        from archaeofix_segmentation.matching import MatchingConfig, match_output_root
        from archaeofix_segmentation.records import PartRecord
    except Exception as exc:
        return {
            "status": "missing_ai_dependencies",
            "fragment_id": fragment_id,
            "site_id": fragment.site_id,
            "error": str(exc),
        }

    records = [
        PartRecord(
            part_id=_part_id_for_fragment(item),
            image_path=_primary_image_path(item),
            source_type="uploaded_fragment_photo",
            display_name=item.fragment_code,
            attributes={
                "fragment_pk": item.pk,
                "fragment_code": item.fragment_code,
                "site_id": item.site_id,
            },
        )
        for item in fragments
    ]
    fragments_by_part_id = {_part_id_for_fragment(item): item for item in fragments}
    output_dir = Path(output_root) if output_root is not None else _default_matching_output_root(fragment.site_id)
    output_dir.mkdir(parents=True, exist_ok=True)

    process_records(
        records=records,
        output_root=output_dir,
        config=PipelineConfig(save_qc_montage=False),
        project_root=ai_root,
    )
    _, payload = match_output_root(
        output_root=output_dir,
        matches_output_dir=output_dir / "matches",
        config=MatchingConfig(
            top_k_per_fragment=DEFAULT_EDGE_CONTACT_TOP_K_PER_FRAGMENT,
            top_matches=DEFAULT_EDGE_CONTACT_TOP_MATCHES,
            top_overlays=DEFAULT_EDGE_CONTACT_TOP_MATCHES,
            final_top_k_per_fragment=DEFAULT_EDGE_CONTACT_FINAL_TOP_K_PER_FRAGMENT,
            workers=1,
        ),
        project_root=ai_root,
    )
    summary = defaultdict(int)
    with transaction.atomic():
        persist_edge_contact_matches(
            payload=payload,
            fragments_by_part_id=fragments_by_part_id,
            ai_root=ai_root,
            summary=summary,
        )
    return {
        "status": "ok",
        "fragment_id": fragment_id,
        "site_id": fragment.site_id,
        "fragment_count": len(fragments),
        "match_count": payload.get("match_count", 0),
        "candidate_summary": dict(summary),
        "output_root": str(output_dir),
    }


def persist_edge_contact_matches(payload, fragments_by_part_id, ai_root, summary=None):
    """Persist edge/contact match JSON as directional AIMatchCandidate rows."""

    summary = summary if summary is not None else defaultdict(int)
    directional_matches = defaultdict(list)
    for raw_match in payload.get("matches", []):
        fragment_a = fragments_by_part_id.get(str(raw_match.get("fragment_a_id")))
        fragment_b = fragments_by_part_id.get(str(raw_match.get("fragment_b_id")))
        if fragment_a is None or fragment_b is None or fragment_a.id == fragment_b.id:
            continue
        directional_matches[fragment_a.id].append((fragment_a, fragment_b, raw_match, False))
        directional_matches[fragment_b.id].append((fragment_b, fragment_a, raw_match, True))

    touched_source_ids = set()
    for rows in directional_matches.values():
        rows.sort(key=lambda row: float(row[2].get("match_score") or 0.0), reverse=True)
        for rank, (source, candidate_fragment, raw_match, reversed_direction) in enumerate(rows, start=1):
            candidate, created = AIMatchCandidate.objects.update_or_create(
                source_fragment=source,
                candidate_fragment=candidate_fragment,
                defaults={
                    "score": _score_decimal(raw_match.get("match_score")),
                    "merge_score": _score_decimal_or_none(raw_match.get("contact_length_ratio")),
                    "confidence": _score_decimal_or_none(
                        raw_match.get("confidence", raw_match.get("match_score"))
                    ),
                    "reconstruction_score": _score_decimal_or_none(
                        (raw_match.get("score_components") or {}).get("geometry_score")
                        or raw_match.get("match_score")
                    ),
                    "suggestion_source": AIMatchCandidate.SuggestionSource.AI,
                    "rank_order": rank,
                    "reason": _match_reason(raw_match, source, candidate_fragment),
                    "pipeline_status": str(raw_match.get("status") or ""),
                    "pipeline_version": (
                        f"{payload.get('task', EDGE_CONTACT_PIPELINE_TASK)}:"
                        f"{payload.get('schema_version', '1.0')}"
                    ),
                    "pipeline_payload": _payload_for_direction(raw_match, reversed_direction),
                    "generated_at": timezone.now(),
                },
            )
            store_edge_contact_preview(candidate, raw_match, ai_root)
            summary["ai_match_candidates_created" if created else "ai_match_candidates_updated"] += 1
            touched_source_ids.add(source.id)

    if touched_source_ids:
        CeramicFragment.objects.filter(
            id__in=touched_source_ids,
            status=CeramicFragment.Status.PENDING_REVIEW,
        ).update(status=CeramicFragment.Status.AI_SUGGESTED)
    return summary


def store_edge_contact_preview(candidate, raw_match, ai_root):
    raw_overlay = (raw_match.get("outputs") or {}).get("overlay")
    if not raw_overlay:
        return
    overlay_path = Path(str(raw_overlay))
    if not overlay_path.is_absolute():
        overlay_path = (Path(ai_root) / overlay_path).resolve()
    if not overlay_path.exists():
        return

    if candidate.reconstruction_preview:
        candidate.reconstruction_preview.delete(save=False)
    with overlay_path.open("rb") as handle:
        candidate.reconstruction_preview.save(overlay_path.name, File(handle), save=True)


def _default_matching_output_root(site_id):
    return Path(settings.MEDIA_ROOT) / "ai_matching" / f"site_{site_id}" / "edge_contact"


def _primary_image_path(fragment):
    photos = list(fragment.images.all())
    if not photos:
        return None
    photo = next((item for item in photos if item.is_primary), photos[0])
    if not photo.file_path:
        return None
    try:
        return Path(photo.file_path.path)
    except NotImplementedError:
        return None


def _part_id_for_fragment(fragment):
    return f"fragment_{fragment.pk}"


def _payload_for_direction(raw_match, reversed_direction):
    payload = dict(raw_match)
    payload["direction"] = "b_to_a" if reversed_direction else "a_to_b"
    payload["source_match_id"] = raw_match.get("match_id")
    payload["matched_edge_ids"] = {
        "source": raw_match.get("edge_candidate_b_id" if reversed_direction else "edge_candidate_a_id"),
        "candidate": raw_match.get("edge_candidate_a_id" if reversed_direction else "edge_candidate_b_id"),
    }
    payload["transform"] = {
        "rotation_degrees": raw_match.get("rotation_angle_degrees"),
        "offset_px": raw_match.get("translation_offset_px") or {},
    }
    overlay = (raw_match.get("outputs") or {}).get("overlay")
    if overlay:
        payload["preview_images"] = {
            "full_match_preview": overlay,
            "zoom_join_preview": overlay,
            "edge_contact_gap_overlay": overlay,
        }
    if reversed_direction:
        payload["fragment_a_id"] = raw_match.get("fragment_b_id")
        payload["fragment_b_id"] = raw_match.get("fragment_a_id")
        payload["edge_candidate_a_id"] = raw_match.get("edge_candidate_b_id")
        payload["edge_candidate_b_id"] = raw_match.get("edge_candidate_a_id")
    return payload


def _match_reason(raw_match, source, candidate_fragment):
    status = _display_status(raw_match.get("status"))
    contact = raw_match.get("contact_length_ratio")
    gap = raw_match.get("edge_gap_mean_px")
    parts = [f"{status} from the edge/contact matching pipeline."]
    if contact is not None:
        parts.append(f"Contact ratio {float(contact):.2f}.")
    if gap is not None:
        parts.append(f"Mean edge gap {float(gap):.2f}px.")
    parts.append(
        f"Possible combination: {source.fragment_code} + {candidate_fragment.fragment_code}."
    )
    return " ".join(parts)


def _display_status(value):
    return str(value or "review_candidate").replace("_", " ").title()


def _score_decimal(value):
    normalized = _score_decimal_or_none(value)
    return normalized if normalized is not None else Decimal("0.00000")


def _score_decimal_or_none(value):
    if value in (None, ""):
        return None
    try:
        decimal_value = Decimal(str(value))
    except (InvalidOperation, ValueError):
        return None
    decimal_value = max(Decimal("0"), min(Decimal("1"), decimal_value))
    return decimal_value.quantize(Decimal("0.00001"))
