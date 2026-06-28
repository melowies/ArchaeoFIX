"""Fragment edge/corner matching for segmented ceramic sherds.

The matcher consumes the existing first-stage outputs:

- ``outputs/masks/*_mask.png``
- ``outputs/contours/*_contour.json``
- optional ``outputs/metadata/*_metadata.json`` records for source image paths

Contour JSON files may already contain explicit break-edge candidates. When
they do not, this module derives candidate edge arcs from the saved outer
contour using broad curvature/corner structure.
"""

from __future__ import annotations

import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
import sys
from dataclasses import asdict, dataclass, field, fields
from datetime import datetime, timezone
from itertools import combinations
from pathlib import Path
import time
from typing import Any

import cv2
import numpy as np

if __package__ in (None, ""):
    package_root = Path(__file__).resolve().parents[1]
    if str(package_root) not in sys.path:
        sys.path.insert(0, str(package_root))
    from archaeofix_segmentation.contours import contour_points, external_contours, select_main_contour
    from archaeofix_segmentation.io_utils import (
        read_image,
        read_json,
        read_mask,
        relative_or_absolute,
        safe_stem,
        write_image,
        write_json,
    )
else:
    from .contours import contour_points, external_contours, select_main_contour
    from .io_utils import (
        read_image,
        read_json,
        read_mask,
        relative_or_absolute,
        safe_stem,
        write_image,
        write_json,
    )


MATCH_HEADER_HEIGHT = 190
_LAB_IMAGE_CACHE: dict[tuple[str, int, int], np.ndarray] = {}
_EDGE_DESCRIPTOR_CACHE: dict[tuple[Any, ...], "EdgeDescriptor"] = {}

STRONG_STATUS = "strong_candidate"
PROBABLE_STATUS = "probable_match"
REVIEW_STATUS = "review_candidate"
WEAK_STATUS = "weak_candidate"
COMPETING_STATUS = "competing_candidates"
STATUS_ORDER = (STRONG_STATUS, PROBABLE_STATUS, REVIEW_STATUS, COMPETING_STATUS, WEAK_STATUS)

EXPERT_PENDING = "pending"
EXPERT_APPROVED = "approved"
EXPERT_REJECTED = "rejected"
EXPERT_NEEDS_REVIEW = "needs_review"
EXPERT_DECISION_OPTIONS = (
    EXPERT_PENDING,
    EXPERT_APPROVED,
    EXPERT_REJECTED,
    EXPERT_NEEDS_REVIEW,
)


@dataclass(frozen=True)
class MatchingConfig:
    """Tunable settings for edge candidate extraction and pairwise matching."""

    min_candidate_length_px: float = 45.0
    max_edge_candidates_per_fragment: int = 6
    max_keypoints_per_edge: int = 8
    keypoint_window_px: float = 16.0
    min_corner_angle_degrees: float = 24.0

    resample_points: int = 48
    distance_tolerance_px: float = 7.0
    strong_match_min_edge_length_px: float = 120.0
    relative_join_length_scale: float = 0.26
    strong_match_min_score: float = 0.75
    strong_match_min_contact_length_ratio: float = 0.90
    strong_match_min_joined_edge_length_px: float = 180.0
    strong_match_max_edge_gap_mean_px: float = 3.0
    strong_match_max_edge_gap_max_px: float = 10.0
    strong_match_max_mask_overlap_penalty: float = 0.01
    probable_match_min_score: float = 0.68
    probable_match_min_contact_length_ratio: float = 0.75
    probable_match_min_joined_edge_length_px: float = 120.0
    probable_match_max_edge_gap_mean_px: float = 4.0
    probable_match_max_edge_gap_max_px: float = 18.0
    probable_match_max_mask_overlap_penalty: float = 0.035
    review_match_min_score: float = 0.38
    min_primary_contact_length_ratio: float = 0.24
    mask_overlap_penalty_ratio: float = 0.12
    max_alternative_alignments_per_pair: int = 8
    texture_sample_radius_px: int = 5
    rotation_offsets_degrees: tuple[float, ...] = (-9.0, 0.0, 9.0)
    anchor_fractions: tuple[float, ...] = (0.0, 0.5, 1.0)
    max_mask_overlap_sample_points: int = 2500

    top_k_per_fragment: int | None = 30
    min_prefilter_score: float = 0.12
    max_candidate_edge_pairs_per_pair: int = 10
    workers: int = 1
    progress_log_interval_seconds: float = 5.0
    partial_save_interval_seconds: float = 30.0
    partial_save_interval_pairs: int = 25

    min_output_score: float = 0.16
    top_matches: int = 120
    top_overlays: int = 120
    final_top_k_per_fragment: int | None = 6
    save_overlays: bool = True
    overlay_max_side: int = 1800
    overlay_edge_dilation_px: int = 6


@dataclass
class EdgeCandidate:
    """One ordered break-edge candidate on a fragment contour."""

    edge_id: str
    points: np.ndarray
    source: str
    length_px: float
    keypoints: list[dict[str, Any]]


@dataclass(frozen=True)
class EdgeDescriptor:
    """Cached shape, texture, and sampled geometry for one candidate edge."""

    fragment_id: str
    edge_id: str
    length_px: float
    samples: np.ndarray
    reversed_samples: np.ndarray
    normals: np.ndarray
    reversed_normals: np.ndarray
    curvature: np.ndarray
    reversed_curvature: np.ndarray
    bbox_xyxy: tuple[float, float, float, float]
    bbox_width_px: float
    bbox_height_px: float
    bbox_diagonal_px: float
    chord_length_px: float
    chord_ratio: float
    curvature_mean_abs: float
    color_mean_lab: tuple[float, float, float] | None
    texture_std_lab: tuple[float, float, float] | None


@dataclass(frozen=True)
class EdgePairPlan:
    """A cheap prefilter-approved edge pair to evaluate with full alignment."""

    edge_a_index: int
    edge_b_index: int
    prefilter_score: float


@dataclass(frozen=True)
class FragmentPairPlan:
    """A prefilter-approved fragment pair and the edge pairs worth trying."""

    pair_index: int
    fragment_a_index: int
    fragment_b_index: int
    pair_key: str
    prefilter_score: float
    edge_pair_plans: tuple[EdgePairPlan, ...]


@dataclass
class FragmentProfile:
    """Loaded mask, contour, source image path, and edge candidates for a fragment."""

    fragment_id: str
    output_stem: str
    mask_path: Path
    contour_path: Path
    image_path: Path | None
    mask: np.ndarray
    contour_points: np.ndarray
    edge_candidates: list[EdgeCandidate]
    mask_sample_points_xy: np.ndarray
    mask_area_px: int
    bbox_xyxy: tuple[float, float, float, float] = (0.0, 0.0, 0.0, 0.0)
    bbox_width_px: float = 0.0
    bbox_height_px: float = 0.0
    bbox_diagonal_px: float = 0.0
    color_mean_lab: tuple[float, float, float] | None = None
    texture_std_lab: tuple[float, float, float] | None = None
    cached_features: dict[str, Any] | None = None
    feature_vector: tuple[float, ...] | None = None
    edge_descriptors: dict[str, EdgeDescriptor] = field(default_factory=dict)


@dataclass
class MatchResult:
    """Best transform and scores for a fragment pair."""

    match_id: str
    fragment_a: FragmentProfile
    fragment_b: FragmentProfile
    edge_a: EdgeCandidate
    edge_b: EdgeCandidate
    rotation_angle_degrees: float
    translation_xy: tuple[float, float]
    match_score: float
    join_ratio: float
    mask_overlap_ratio: float
    contact_length_ratio: float
    edge_length_balance: float
    normal_opposition_score: float
    curvature_similarity_score: float
    edge_gap_mean_px: float
    edge_gap_p90_px: float
    edge_gap_max_px: float
    edge_gap_std_px: float
    joined_edge_length_px: float
    mask_overlap_penalty: float
    endpoint_alignment_score: float
    texture_color_similarity_score: float | None
    score_components: dict[str, float | None]
    confidence: float
    status: str
    reversed_b_edge: bool
    system_recommendation: str = ""
    expert_decision: str = EXPERT_PENDING
    rank_for_fragment_pair: int = 1
    is_primary_match: bool = True
    is_primary_candidate: bool = True
    review_flags: list[str] = field(default_factory=list)
    competing_edge_id: str | None = None
    competing_with_match_id: str | None = None
    alternative_alignments: list["MatchResult"] = field(default_factory=list)
    overlay_path: Path | None = None


def polyline_length(points: np.ndarray, closed: bool = False) -> float:
    """Return the arclength of an ordered polyline."""

    points = _coerce_points(points)
    if len(points) < 2:
        return 0.0
    working = np.vstack([points, points[:1]]) if closed else points
    return float(np.linalg.norm(np.diff(working, axis=0), axis=1).sum())


def resample_polyline(points: np.ndarray, count: int, closed: bool = False) -> np.ndarray:
    """Uniformly resample an ordered polyline by arclength."""

    points = _coerce_points(points)
    if count <= 0:
        return np.zeros((0, 2), dtype=np.float32)
    if len(points) == 0:
        return np.zeros((count, 2), dtype=np.float32)
    if len(points) == 1:
        return np.repeat(points.astype(np.float32), count, axis=0)

    working = np.vstack([points, points[:1]]) if closed else points
    segment_lengths = np.linalg.norm(np.diff(working, axis=0), axis=1)
    distances = np.concatenate([[0.0], np.cumsum(segment_lengths)])
    keep = np.concatenate([[True], np.diff(distances) > 1e-6])
    distances = distances[keep]
    working = working[keep]
    if len(distances) < 2 or distances[-1] <= 1e-6:
        return np.repeat(working[:1].astype(np.float32), count, axis=0)

    targets = np.linspace(0.0, float(distances[-1]), count)
    x = np.interp(targets, distances, working[:, 0])
    y = np.interp(targets, distances, working[:, 1])
    return np.column_stack([x, y]).astype(np.float32)


def detect_edge_keypoints(
    points: np.ndarray,
    config: MatchingConfig,
    closed: bool = False,
) -> list[dict[str, Any]]:
    """Detect endpoints and high-curvature corners along one break edge."""

    points = _coerce_points(points)
    length = polyline_length(points, closed=closed)
    if len(points) < 2 or length <= 0.0:
        return []

    sample_count = int(np.clip(length / 3.0, 24, 260))
    sampled = resample_polyline(points, sample_count, closed=closed)
    step_px = length / max(sample_count - 1, 1)
    window = max(2, int(round(config.keypoint_window_px / max(step_px, 1e-6))))
    candidates: list[dict[str, Any]] = []
    index_range = range(sample_count) if closed else range(window, sample_count - window)

    for index in index_range:
        prev_index = (index - window) % sample_count
        next_index = (index + window) % sample_count
        if not closed and (prev_index < 0 or next_index >= sample_count):
            continue
        prev_pt = sampled[prev_index]
        pt = sampled[index]
        next_pt = sampled[next_index]
        v1 = prev_pt - pt
        v2 = next_pt - pt
        norm = float(np.linalg.norm(v1) * np.linalg.norm(v2))
        if norm <= 1e-6:
            continue
        cosine = float(np.clip(np.dot(v1, v2) / norm, -1.0, 1.0))
        interior_angle = float(np.degrees(np.arccos(cosine)))
        turn_angle = abs(180.0 - interior_angle)
        if turn_angle < config.min_corner_angle_degrees:
            continue
        candidates.append(
            {
                "x": float(pt[0]),
                "y": float(pt[1]),
                "index_fraction": round(index / max(sample_count - 1, 1), 4),
                "angle_degrees": round(turn_angle, 3),
                "score": round(min(turn_angle / 90.0, 1.0), 4),
                "kind": "corner",
            }
        )

    selected: list[dict[str, Any]] = []
    min_separation = max(10.0, config.keypoint_window_px * 1.8)
    for candidate in sorted(candidates, key=lambda item: item["score"], reverse=True):
        point = np.array([candidate["x"], candidate["y"]], dtype=np.float32)
        if all(
            np.linalg.norm(point - np.array([item["x"], item["y"]], dtype=np.float32))
            >= min_separation
            for item in selected
        ):
            selected.append(candidate)
        if len(selected) >= config.max_keypoints_per_edge:
            break

    if not closed:
        endpoints = [
            {
                "x": float(points[0, 0]),
                "y": float(points[0, 1]),
                "index_fraction": 0.0,
                "angle_degrees": None,
                "score": 0.5,
                "kind": "endpoint",
            },
            {
                "x": float(points[-1, 0]),
                "y": float(points[-1, 1]),
                "index_fraction": 1.0,
                "angle_degrees": None,
                "score": 0.5,
                "kind": "endpoint",
            },
        ]
        selected.extend(endpoints)

    selected.sort(key=lambda item: item["index_fraction"])
    for index, item in enumerate(selected, start=1):
        item["keypoint_id"] = f"kp_{index:03d}"
    return selected


def load_fragments_from_output_root(
    output_root: Path,
    config: MatchingConfig | None = None,
    project_root: Path | None = None,
    limit: int | None = None,
) -> list[FragmentProfile]:
    """Load fragment profiles from a segmentation output root."""

    config = config or MatchingConfig()
    output_root = output_root.resolve()
    project_root = project_root or Path.cwd()
    metadata_paths = sorted((output_root / "metadata").glob("*_metadata.json"))
    fragments: list[FragmentProfile] = []

    if metadata_paths:
        for metadata_path in metadata_paths:
            metadata = read_json(metadata_path)
            if metadata.get("success") is False:
                continue
            outputs = metadata.get("outputs", {})
            contour_path = _resolve_existing_path(outputs.get("contour"), project_root, output_root)
            mask_path = _resolve_existing_path(outputs.get("mask"), project_root, output_root)
            source_path = metadata.get("source_path") or metadata.get("part_record", {}).get("image_path")
            image_path = _resolve_existing_path(source_path, project_root, output_root, required=False)
            if contour_path is None or mask_path is None or not contour_path.exists() or not mask_path.exists():
                continue
            fragments.append(
                load_fragment_profile(
                    mask_path=mask_path,
                    contour_path=contour_path,
                    config=config,
                    image_path=image_path if image_path and image_path.exists() else None,
                    fallback_fragment_id=str(metadata.get("part_id") or metadata_path.stem),
                )
            )
            if limit is not None and len(fragments) >= limit:
                return fragments
        return fragments

    for contour_path in sorted((output_root / "contours").glob("*_contour.json")):
        output_stem = contour_path.name.removesuffix("_contour.json")
        mask_path = output_root / "masks" / f"{output_stem}_mask.png"
        if not mask_path.exists():
            continue
        fragments.append(
            load_fragment_profile(
                mask_path=mask_path,
                contour_path=contour_path,
                config=config,
            )
        )
        if limit is not None and len(fragments) >= limit:
            break
    return fragments


def load_fragment_profile(
    mask_path: Path,
    contour_path: Path,
    config: MatchingConfig | None = None,
    image_path: Path | None = None,
    fallback_fragment_id: str | None = None,
) -> FragmentProfile:
    """Load one fragment mask/contour pair and extract edge candidates."""

    config = config or MatchingConfig()
    payload = read_json(contour_path)
    mask = read_mask(mask_path)
    contour = _coerce_points(payload.get("outer_contour_points", []))
    if len(contour) < 3:
        contour = _contour_from_mask(mask)

    candidates = _explicit_edge_candidates(payload, contour, config)
    if not candidates:
        candidates = _derive_edge_candidates_from_outer_contour(contour, config)
    if not candidates and len(contour) >= 2:
        length = polyline_length(contour, closed=True)
        candidates = [
            EdgeCandidate(
                edge_id="outer_contour",
                points=contour,
                source="outer_contour_fallback",
                length_px=length,
                keypoints=detect_edge_keypoints(contour, config, closed=True),
            )
        ]

    candidates = sorted(candidates, key=lambda item: item.length_px, reverse=True)[
        : config.max_edge_candidates_per_fragment
    ]
    fragment_id = str(payload.get("part_id") or fallback_fragment_id or contour_path.name.removesuffix("_contour.json"))
    output_stem = contour_path.name.removesuffix("_contour.json")
    sample_points = _sample_mask_points(mask, config.max_mask_overlap_sample_points)
    bbox_xyxy, bbox_width, bbox_height, bbox_diagonal = _mask_bbox(mask)
    return FragmentProfile(
        fragment_id=fragment_id,
        output_stem=output_stem,
        mask_path=mask_path,
        contour_path=contour_path,
        image_path=image_path,
        mask=mask,
        contour_points=contour,
        edge_candidates=candidates,
        mask_sample_points_xy=sample_points,
        mask_area_px=int(np.count_nonzero(mask > 0)),
        bbox_xyxy=bbox_xyxy,
        bbox_width_px=bbox_width,
        bbox_height_px=bbox_height,
        bbox_diagonal_px=bbox_diagonal,
    )


def match_output_root(
    output_root: Path,
    matches_output_dir: Path | None = None,
    config: MatchingConfig | None = None,
    project_root: Path | None = None,
    limit: int | None = None,
    max_pairs: int | None = None,
    resume: bool = False,
    features_path: Path | None = None,
) -> tuple[Path, dict[str, Any]]:
    """Run pairwise matching for all fragments in a segmentation output root."""

    config = config or MatchingConfig()
    project_root = project_root or Path.cwd()
    output_root = output_root.resolve()
    matches_output_dir = matches_output_dir or output_root / "matches"
    fragments = load_fragments_from_output_root(
        output_root=output_root,
        config=config,
        project_root=project_root,
        limit=limit,
    )
    payload = match_fragment_profiles(
        fragments=fragments,
        matches_output_dir=matches_output_dir,
        config=config,
        project_root=project_root,
        source_root=output_root,
        max_pairs=max_pairs,
        resume=resume,
        features_path=features_path,
    )
    json_path = matches_output_dir / "fragment_matches.json"
    write_json(json_path, payload)
    return json_path, payload


def match_fragment_profiles(
    fragments: list[FragmentProfile],
    matches_output_dir: Path,
    config: MatchingConfig | None = None,
    project_root: Path | None = None,
    source_root: Path | None = None,
    max_pairs: int | None = None,
    resume: bool = False,
    features_path: Path | None = None,
) -> dict[str, Any]:
    """Compare all fragment pairs and save overlays for the strongest matches."""

    config = config or MatchingConfig()
    project_root = project_root or Path.cwd()
    source_root = source_root or Path.cwd()
    matches_output_dir.mkdir(parents=True, exist_ok=True)

    if features_path is not None:
        _attach_cached_fragment_features(fragments, features_path)
    _prepare_fragment_descriptors(fragments, config)
    raw_pair_count = len(fragments) * max(len(fragments) - 1, 0) // 2
    pair_plans = _build_prefiltered_pair_plan(fragments, config)
    prefiltered_pair_count = len(pair_plans)
    if max_pairs is not None:
        pair_plans = pair_plans[: max(0, max_pairs)]
    plan_keys = {plan.pair_key for plan in pair_plans}
    checkpoint_path = matches_output_dir / "fragment_matches.partial.json"

    processed_pair_keys: set[str] = set()
    matches: list[MatchResult] = []
    if resume:
        processed_pair_keys, matches = _load_match_checkpoint(
            checkpoint_path=checkpoint_path,
            fragments=fragments,
            plan_keys=plan_keys,
            project_root=project_root,
        )

    pending_pair_plans = [plan for plan in pair_plans if plan.pair_key not in processed_pair_keys]
    aligned_pair_count = len(processed_pair_keys & plan_keys)
    _log_prefilter_summary(
        selected_count=len(pair_plans),
        prefiltered_count=prefiltered_pair_count,
        raw_count=raw_pair_count,
        pending_count=len(pending_pair_plans),
        resumed_count=aligned_pair_count,
        config=config,
    )

    start_time = time.monotonic()
    session_start_pair_count = aligned_pair_count
    last_progress_at = 0.0
    last_checkpoint_at = start_time
    pairs_since_checkpoint = 0

    def handle_result(pair_plan: FragmentPairPlan, result: MatchResult | None) -> None:
        nonlocal aligned_pair_count, matches, last_progress_at, last_checkpoint_at, pairs_since_checkpoint
        processed_pair_keys.add(pair_plan.pair_key)
        aligned_pair_count += 1
        pairs_since_checkpoint += 1
        if result is not None and result.match_score >= config.min_output_score:
            matches.append(result)
            matches = _prune_matches(matches, config)

        now = time.monotonic()
        should_log = (
            aligned_pair_count == 1
            or aligned_pair_count == len(pair_plans)
            or now - last_progress_at >= max(float(config.progress_log_interval_seconds), 0.0)
        )
        if should_log:
            _log_match_progress(
                fragments=fragments,
                pair_plan=pair_plan,
                processed_count=aligned_pair_count,
                total_count=len(pair_plans),
                match_count=len(matches),
                start_time=start_time,
                session_start_count=session_start_pair_count,
            )
            last_progress_at = now

        should_checkpoint = (
            len(pair_plans) > 0
            and (
                pairs_since_checkpoint >= max(int(config.partial_save_interval_pairs), 1)
                or now - last_checkpoint_at >= max(float(config.partial_save_interval_seconds), 1.0)
            )
        )
        if should_checkpoint:
            _save_match_checkpoint(
                checkpoint_path=checkpoint_path,
                fragments=fragments,
                matches=matches,
                processed_pair_keys=processed_pair_keys & plan_keys,
                total_pair_count=len(pair_plans),
                project_root=project_root,
                source_root=source_root,
                config=config,
                completed=False,
            )
            last_checkpoint_at = now
            pairs_since_checkpoint = 0

    try:
        if pending_pair_plans:
            worker_count = max(1, int(config.workers))
            if worker_count == 1:
                for pair_plan in pending_pair_plans:
                    result = _match_fragment_pair_plan(fragments, pair_plan, config)
                    handle_result(pair_plan, result)
            else:
                with ThreadPoolExecutor(max_workers=worker_count) as executor:
                    futures = {
                        executor.submit(_match_fragment_pair_plan, fragments, pair_plan, config): pair_plan
                        for pair_plan in pending_pair_plans
                    }
                    for future in as_completed(futures):
                        pair_plan = futures[future]
                        try:
                            result = future.result()
                        except Exception as exc:  # pragma: no cover - defensive long-run logging
                            print(
                                "[matching] pair failed "
                                f"{_pair_label(fragments, pair_plan)}: {exc}",
                                file=sys.stderr,
                                flush=True,
                            )
                            result = None
                        handle_result(pair_plan, result)
    except KeyboardInterrupt:
        _save_match_checkpoint(
            checkpoint_path=checkpoint_path,
            fragments=fragments,
            matches=matches,
            processed_pair_keys=processed_pair_keys & plan_keys,
            total_pair_count=len(pair_plans),
            project_root=project_root,
            source_root=source_root,
            config=config,
            completed=False,
        )
        raise

    if pair_plans:
        _save_match_checkpoint(
            checkpoint_path=checkpoint_path,
            fragments=fragments,
            matches=matches,
            processed_pair_keys=processed_pair_keys & plan_keys,
            total_pair_count=len(pair_plans),
            project_root=project_root,
            source_root=source_root,
            config=config,
            completed=True,
        )

    matches = _prune_matches(matches, config)
    _prepare_matches_for_output(matches, config)
    if config.save_overlays:
        for match in matches[: config.top_overlays]:
            overlay_name = (
                f"{safe_stem(match.fragment_a.fragment_id)}__"
                f"{safe_stem(match.fragment_b.fragment_id)}__"
                f"{safe_stem(match.edge_a.edge_id)}__"
                f"{safe_stem(match.edge_b.edge_id)}_match_overlay.png"
            )
            overlay_path = matches_output_dir / overlay_name
            overlay = draw_match_overlay(match, config)
            write_image(overlay_path, overlay)
            match.overlay_path = overlay_path

    return _build_match_payload(
        fragments=fragments,
        matches=matches,
        pair_count=aligned_pair_count,
        project_root=project_root,
        source_root=source_root,
        config=config,
    )


def _prepare_fragment_descriptors(fragments: list[FragmentProfile], config: MatchingConfig) -> None:
    for fragment in fragments:
        cached_color_texture = _cached_fragment_color_texture(fragment)
        if cached_color_texture is not None:
            fragment.color_mean_lab, fragment.texture_std_lab = cached_color_texture
        else:
            fragment.color_mean_lab, fragment.texture_std_lab = _fragment_color_texture(fragment)
        for edge in fragment.edge_candidates:
            _edge_descriptor(fragment, edge, config)


def _attach_cached_fragment_features(fragments: list[FragmentProfile], features_path: Path) -> None:
    features_path = features_path.resolve()
    if not features_path.exists():
        print(
            f"[matching] cached feature file not found: {features_path}",
            file=sys.stderr,
            flush=True,
        )
        return
    try:
        payload = read_json(features_path)
    except Exception as exc:  # pragma: no cover - defensive cache loading
        print(
            f"[matching] could not read cached features {features_path}: {exc}",
            file=sys.stderr,
            flush=True,
        )
        return

    records: dict[str, dict[str, Any]] = {}
    for item in payload.get("fragments", []):
        if not isinstance(item, dict):
            continue
        for key_name in ("fragment_id", "output_stem"):
            key = item.get(key_name)
            if key not in ("", None):
                records[str(key)] = item

    attached_count = 0
    for fragment in fragments:
        record = records.get(fragment.fragment_id) or records.get(fragment.output_stem)
        if record is None:
            continue
        vector = record.get("feature_vector")
        if isinstance(vector, list):
            try:
                fragment.feature_vector = tuple(float(value) for value in vector)
            except (TypeError, ValueError):
                fragment.feature_vector = None
        fragment.cached_features = record
        attached_count += 1

    print(
        f"[matching] loaded cached features for {attached_count}/{len(fragments)} fragments from {features_path}",
        file=sys.stderr,
        flush=True,
    )


def _cached_fragment_color_texture(
    fragment: FragmentProfile,
) -> tuple[tuple[float, float, float] | None, tuple[float, float, float] | None] | None:
    if not fragment.cached_features:
        return None
    color = fragment.cached_features.get("color", {})
    if not isinstance(color, dict):
        return None
    mean_lab = _float_tuple(color.get("mean_lab"), expected_length=3)
    std_lab = _float_tuple(color.get("std_lab"), expected_length=3)
    if mean_lab is None:
        return None
    return mean_lab, std_lab


def _float_tuple(value: Any, expected_length: int) -> tuple[float, ...] | None:
    if not isinstance(value, (list, tuple)) or len(value) < expected_length:
        return None
    try:
        return tuple(float(item) for item in value[:expected_length])
    except (TypeError, ValueError):
        return None


def _build_prefiltered_pair_plan(
    fragments: list[FragmentProfile],
    config: MatchingConfig,
) -> list[FragmentPairPlan]:
    threshold = max(0.0, float(config.min_prefilter_score))
    pair_plans: list[FragmentPairPlan] = []
    for pair_index, (index_a, index_b) in enumerate(combinations(range(len(fragments)), 2), start=1):
        pair_plan = _prefilter_fragment_pair(
            pair_index=pair_index,
            fragment_a_index=index_a,
            fragment_b_index=index_b,
            fragment_a=fragments[index_a],
            fragment_b=fragments[index_b],
            config=config,
        )
        if pair_plan is not None and pair_plan.prefilter_score >= threshold:
            pair_plans.append(pair_plan)

    top_k = config.top_k_per_fragment
    if top_k is None or top_k <= 0:
        return pair_plans

    plans_by_fragment: dict[int, list[FragmentPairPlan]] = defaultdict(list)
    for pair_plan in pair_plans:
        plans_by_fragment[pair_plan.fragment_a_index].append(pair_plan)
        plans_by_fragment[pair_plan.fragment_b_index].append(pair_plan)

    keep_keys: set[str] = set()
    for fragment_pair_plans in plans_by_fragment.values():
        ranked = sorted(
            fragment_pair_plans,
            key=lambda item: (-item.prefilter_score, item.pair_index),
        )
        keep_keys.update(item.pair_key for item in ranked[:top_k])

    return [pair_plan for pair_plan in pair_plans if pair_plan.pair_key in keep_keys]


def _prefilter_fragment_pair(
    pair_index: int,
    fragment_a_index: int,
    fragment_b_index: int,
    fragment_a: FragmentProfile,
    fragment_b: FragmentProfile,
    config: MatchingConfig,
) -> FragmentPairPlan | None:
    candidate_edge_pair_count = len(fragment_a.edge_candidates) * len(fragment_b.edge_candidates)
    if candidate_edge_pair_count <= 0:
        return None

    edge_scores: list[tuple[float, int, int]] = []
    for edge_a_index, edge_a in enumerate(fragment_a.edge_candidates):
        descriptor_a = _edge_descriptor(fragment_a, edge_a, config)
        for edge_b_index, edge_b in enumerate(fragment_b.edge_candidates):
            descriptor_b = _edge_descriptor(fragment_b, edge_b, config)
            edge_score = _edge_prefilter_score(descriptor_a, descriptor_b)
            if edge_score > 0.0:
                edge_scores.append((edge_score, edge_a_index, edge_b_index))

    if not edge_scores:
        return None

    edge_scores.sort(key=lambda item: item[0], reverse=True)
    best_edge_score = edge_scores[0][0]
    top_edge_scores = [item[0] for item in edge_scores[: min(3, len(edge_scores))]]
    edge_support_score = float(np.mean(top_edge_scores)) if top_edge_scores else 0.0
    size_score = _fragment_size_score(fragment_a, fragment_b)
    bbox_score = _fragment_bbox_score(fragment_a, fragment_b)
    color_texture_score = _color_texture_similarity(
        fragment_a.color_mean_lab,
        fragment_b.color_mean_lab,
        fragment_a.texture_std_lab,
        fragment_b.texture_std_lab,
    )
    candidate_count_score = _candidate_edge_count_score(candidate_edge_pair_count, config)
    prefilter_score = float(
        np.clip(
            0.45 * best_edge_score
            + 0.18 * edge_support_score
            + 0.14 * size_score
            + 0.10 * bbox_score
            + 0.08 * color_texture_score
            + 0.05 * candidate_count_score,
            0.0,
            1.0,
        )
    )
    feature_vector_score = _feature_vector_similarity_score(fragment_a, fragment_b)
    if feature_vector_score is not None:
        prefilter_score = float(np.clip(0.89 * prefilter_score + 0.11 * feature_vector_score, 0.0, 1.0))
    max_edge_pairs = max(1, int(config.max_candidate_edge_pairs_per_pair))
    edge_pair_plans = tuple(
        EdgePairPlan(
            edge_a_index=edge_a_index,
            edge_b_index=edge_b_index,
            prefilter_score=round(float(edge_score), 4),
        )
        for edge_score, edge_a_index, edge_b_index in edge_scores[:max_edge_pairs]
    )
    if not edge_pair_plans:
        return None

    return FragmentPairPlan(
        pair_index=pair_index,
        fragment_a_index=fragment_a_index,
        fragment_b_index=fragment_b_index,
        pair_key=_pair_key(fragment_a, fragment_b),
        prefilter_score=round(prefilter_score, 4),
        edge_pair_plans=edge_pair_plans,
    )


def _edge_prefilter_score(descriptor_a: EdgeDescriptor, descriptor_b: EdgeDescriptor) -> float:
    length_score = _ratio_score(descriptor_a.length_px, descriptor_b.length_px)
    bbox_score = _extent_score(
        descriptor_a.bbox_width_px,
        descriptor_a.bbox_height_px,
        descriptor_b.bbox_width_px,
        descriptor_b.bbox_height_px,
    )
    diagonal_score = _ratio_score(descriptor_a.bbox_diagonal_px, descriptor_b.bbox_diagonal_px)
    chord_score = 0.5 * _ratio_score(descriptor_a.chord_length_px, descriptor_b.chord_length_px) + 0.5 * _ratio_score(
        descriptor_a.chord_ratio,
        descriptor_b.chord_ratio,
    )
    curvature_score = float(
        np.exp(-abs(descriptor_a.curvature_mean_abs - descriptor_b.curvature_mean_abs) / 0.45)
    )
    color_texture_score = _color_texture_similarity(
        descriptor_a.color_mean_lab,
        descriptor_b.color_mean_lab,
        descriptor_a.texture_std_lab,
        descriptor_b.texture_std_lab,
    )
    return float(
        np.clip(
            0.34 * length_score
            + 0.20 * bbox_score
            + 0.12 * diagonal_score
            + 0.16 * chord_score
            + 0.10 * curvature_score
            + 0.08 * color_texture_score,
            0.0,
            1.0,
        )
    )


def _match_fragment_pair_plan(
    fragments: list[FragmentProfile],
    pair_plan: FragmentPairPlan,
    config: MatchingConfig,
) -> MatchResult | None:
    return match_fragment_pair(
        fragments[pair_plan.fragment_a_index],
        fragments[pair_plan.fragment_b_index],
        config,
        edge_pair_plans=pair_plan.edge_pair_plans,
    )


def _prune_matches(matches: list[MatchResult], config: MatchingConfig) -> list[MatchResult]:
    matches.sort(key=lambda item: item.match_score, reverse=True)
    return matches[: max(int(config.top_matches), 0)]


def _prepare_matches_for_output(matches: list[MatchResult], config: MatchingConfig) -> None:
    matches.sort(key=lambda item: item.match_score, reverse=True)
    _assign_match_ids(matches)
    records = [_match_review_record(match) for match in matches]
    finalize_match_review_records(records, config)
    for match, record in zip(matches, records):
        match.status = str(record.get("status", match.status))
        match.system_recommendation = str(record.get("system_recommendation", match.status))
        match.expert_decision = str(record.get("expert_decision", EXPERT_PENDING))
        match.is_primary_candidate = bool(record.get("is_primary_candidate", match.is_primary_match))
        flags = record.get("review_flags", [])
        match.review_flags = list(flags) if isinstance(flags, list) else []
        competing_edge_id = record.get("competing_edge_id")
        competing_with_match_id = record.get("competing_with_match_id")
        match.competing_edge_id = None if competing_edge_id in ("", None) else str(competing_edge_id)
        match.competing_with_match_id = (
            None if competing_with_match_id in ("", None) else str(competing_with_match_id)
        )

        for alternative in match.alternative_alignments:
            alternative.status = _match_status(
                match_score=alternative.match_score,
                contact_length_ratio=alternative.contact_length_ratio,
                joined_edge_length_px=alternative.joined_edge_length_px,
                mask_overlap_ratio=alternative.mask_overlap_ratio,
                mask_overlap_penalty=alternative.mask_overlap_penalty,
                normal_opposition_score=alternative.normal_opposition_score,
                curvature_similarity_score=alternative.curvature_similarity_score,
                gap_mean_px=alternative.edge_gap_mean_px,
                gap_max_px=alternative.edge_gap_max_px,
                config=config,
            )
            alternative.system_recommendation = system_recommendation_for_status(alternative.status)
            alternative.expert_decision = EXPERT_PENDING
            alternative.is_primary_candidate = False


def _match_review_record(match: MatchResult) -> dict[str, Any]:
    return {
        "match_id": match.match_id,
        "is_primary_match": match.is_primary_match,
        "fragment_a_id": match.fragment_a.fragment_id,
        "fragment_b_id": match.fragment_b.fragment_id,
        "edge_candidate_a_id": match.edge_a.edge_id,
        "edge_candidate_b_id": match.edge_b.edge_id,
        "match_score": match.match_score,
        "system_recommendation": match.system_recommendation or match.status,
        "contact_length_ratio": match.contact_length_ratio,
        "joined_edge_length_px": match.joined_edge_length_px,
        "mask_overlap_ratio": match.mask_overlap_ratio,
        "mask_overlap_penalty": match.mask_overlap_penalty,
        "normal_opposition_score": match.normal_opposition_score,
        "curvature_similarity_score": match.curvature_similarity_score,
        "edge_gap_mean_px": match.edge_gap_mean_px,
        "edge_gap_max_px": match.edge_gap_max_px,
    }


def _assign_match_ids(matches: list[MatchResult]) -> None:
    for index, match in enumerate(matches, start=1):
        match.match_id = f"match_{index:04d}"
        for alternative_index, alternative in enumerate(match.alternative_alignments, start=1):
            alternative.match_id = f"{match.match_id}_alt_{alternative_index:02d}"


def _build_match_payload(
    fragments: list[FragmentProfile],
    matches: list[MatchResult],
    pair_count: int,
    project_root: Path,
    source_root: Path,
    config: MatchingConfig,
) -> dict[str, Any]:
    _prepare_matches_for_output(matches, config)
    payload = {
        "schema_version": "1.0",
        "task": "fragment_edge_contact_matching",
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "source_output_root": relative_or_absolute(source_root, project_root),
        "fragment_count": len(fragments),
        "pair_count": pair_count,
        "match_count": len(matches),
        "parameters": asdict(config),
        "matches": [_match_to_json(match, project_root) for match in matches],
    }
    return finalize_match_review_payload(payload, config)


def _save_match_checkpoint(
    checkpoint_path: Path,
    fragments: list[FragmentProfile],
    matches: list[MatchResult],
    processed_pair_keys: set[str],
    total_pair_count: int,
    project_root: Path,
    source_root: Path,
    config: MatchingConfig,
    completed: bool,
) -> None:
    payload = _build_match_payload(
        fragments=fragments,
        matches=matches,
        pair_count=len(processed_pair_keys),
        project_root=project_root,
        source_root=source_root,
        config=config,
    )
    payload["checkpoint_version"] = "1.0"
    payload["completed"] = completed
    payload["processed_pair_ids"] = sorted(processed_pair_keys)
    payload["total_pair_count"] = total_pair_count
    write_json(checkpoint_path, payload)


def _load_match_checkpoint(
    checkpoint_path: Path,
    fragments: list[FragmentProfile],
    plan_keys: set[str],
    project_root: Path,
) -> tuple[set[str], list[MatchResult]]:
    if not checkpoint_path.exists():
        return set(), []

    try:
        payload = read_json(checkpoint_path)
    except Exception as exc:  # pragma: no cover - defensive long-run logging
        print(f"[matching] could not read checkpoint {checkpoint_path}: {exc}", file=sys.stderr, flush=True)
        return set(), []

    processed_pair_keys = set(str(item) for item in payload.get("processed_pair_ids", [])) & plan_keys
    fragments_by_id = {fragment.fragment_id: fragment for fragment in fragments}
    matches: list[MatchResult] = []
    for item in payload.get("matches", []):
        match = _match_from_json(item, fragments_by_id, project_root)
        if match is None:
            continue
        if _pair_key(match.fragment_a, match.fragment_b) in plan_keys:
            matches.append(match)

    print(
        "[matching] resumed checkpoint "
        f"processed={len(processed_pair_keys)} matches={len(matches)} path={checkpoint_path}",
        file=sys.stderr,
        flush=True,
    )
    return processed_pair_keys, matches


def _match_from_json(
    payload: dict[str, Any],
    fragments_by_id: dict[str, FragmentProfile],
    project_root: Path,
) -> MatchResult | None:
    match = _alignment_from_json(payload, fragments_by_id, project_root)
    if match is None:
        return None
    alternatives: list[MatchResult] = []
    for item in payload.get("alternative_alignments", []):
        alternative = _alignment_from_json(item, fragments_by_id, project_root)
        if alternative is not None:
            alternatives.append(alternative)
    match.alternative_alignments = alternatives
    return match


def _alignment_from_json(
    payload: dict[str, Any],
    fragments_by_id: dict[str, FragmentProfile],
    project_root: Path,
) -> MatchResult | None:
    fragment_a = fragments_by_id.get(str(payload.get("fragment_a_id")))
    fragment_b = fragments_by_id.get(str(payload.get("fragment_b_id")))
    if fragment_a is None or fragment_b is None:
        return None
    edge_a = _edge_by_id(fragment_a, str(payload.get("edge_candidate_a_id")))
    edge_b = _edge_by_id(fragment_b, str(payload.get("edge_candidate_b_id")))
    if edge_a is None or edge_b is None:
        return None

    translation = payload.get("translation_offset_px", {})
    overlay_path = None
    outputs = payload.get("outputs", {})
    if isinstance(outputs, dict) and outputs.get("overlay"):
        overlay_path = _resolve_existing_path(outputs.get("overlay"), project_root, project_root, required=False)

    review_flags = payload.get("review_flags", [])
    if not isinstance(review_flags, list):
        review_flags = []

    return MatchResult(
        match_id=str(payload.get("match_id", "")),
        fragment_a=fragment_a,
        fragment_b=fragment_b,
        edge_a=edge_a,
        edge_b=edge_b,
        rotation_angle_degrees=float(payload.get("rotation_angle_degrees", 0.0)),
        translation_xy=(float(translation.get("x", 0.0)), float(translation.get("y", 0.0))),
        match_score=float(payload.get("match_score", 0.0)),
        join_ratio=float(payload.get("join_ratio", 0.0)),
        mask_overlap_ratio=float(payload.get("mask_overlap_ratio", 0.0)),
        contact_length_ratio=float(payload.get("contact_length_ratio", 0.0)),
        edge_length_balance=float(payload.get("edge_length_balance", 0.0)),
        normal_opposition_score=float(payload.get("normal_opposition_score", 0.0)),
        curvature_similarity_score=float(payload.get("curvature_similarity_score", 0.0)),
        edge_gap_mean_px=float(payload.get("edge_gap_mean_px", 0.0)),
        edge_gap_p90_px=float(payload.get("edge_gap_p90_px", 0.0)),
        edge_gap_max_px=float(payload.get("edge_gap_max_px", 0.0)),
        edge_gap_std_px=float(payload.get("edge_gap_std_px", 0.0)),
        joined_edge_length_px=float(payload.get("joined_edge_length_px", 0.0)),
        mask_overlap_penalty=float(payload.get("mask_overlap_penalty", 0.0)),
        endpoint_alignment_score=float(payload.get("endpoint_alignment_score", 0.0)),
        texture_color_similarity_score=(
            None
            if payload.get("texture_color_similarity_score") is None
            else float(payload.get("texture_color_similarity_score", 0.0))
        ),
        score_components=dict(payload.get("score_components", {})),
        confidence=float(payload.get("confidence", payload.get("match_score", 0.0))),
        status=str(payload.get("status", "weak_candidate")),
        reversed_b_edge=bool(payload.get("reversed_b_edge_order_for_alignment", False)),
        system_recommendation=str(
            payload.get("system_recommendation", payload.get("status", REVIEW_STATUS))
        ),
        expert_decision=str(payload.get("expert_decision", EXPERT_PENDING)),
        rank_for_fragment_pair=int(payload.get("pair_alignment_rank", 1)),
        is_primary_match=bool(payload.get("is_primary_match", True)),
        is_primary_candidate=bool(payload.get("is_primary_candidate", payload.get("is_primary_match", True))),
        review_flags=list(review_flags),
        competing_edge_id=payload.get("competing_edge_id"),
        competing_with_match_id=payload.get("competing_with_match_id"),
        overlay_path=overlay_path,
    )


def _edge_by_id(fragment: FragmentProfile, edge_id: str) -> EdgeCandidate | None:
    for edge in fragment.edge_candidates:
        if edge.edge_id == edge_id:
            return edge
    return None


def _log_prefilter_summary(
    selected_count: int,
    prefiltered_count: int,
    raw_count: int,
    pending_count: int,
    resumed_count: int,
    config: MatchingConfig,
) -> None:
    print(
        "[matching] prefilter "
        f"selected={selected_count} prefiltered={prefiltered_count}/{raw_count} "
        f"pending={pending_count} resumed={resumed_count} "
        f"min_score={config.min_prefilter_score:.3f} top_k={config.top_k_per_fragment} "
        f"workers={max(1, int(config.workers))}",
        file=sys.stderr,
        flush=True,
    )


def _log_match_progress(
    fragments: list[FragmentProfile],
    pair_plan: FragmentPairPlan,
    processed_count: int,
    total_count: int,
    match_count: int,
    start_time: float,
    session_start_count: int,
) -> None:
    elapsed = max(0.0, time.monotonic() - start_time)
    session_processed = max(1, processed_count - session_start_count)
    remaining = 0.0
    if processed_count > 0 and total_count > processed_count:
        remaining = (elapsed / session_processed) * (total_count - processed_count)
    print(
        "[matching] pair "
        f"{processed_count}/{total_count} {_pair_label(fragments, pair_plan)} "
        f"prefilter={pair_plan.prefilter_score:.3f} "
        f"elapsed={_format_duration(elapsed)} eta={_format_duration(remaining)} "
        f"matches={match_count}",
        file=sys.stderr,
        flush=True,
    )


def _pair_label(fragments: list[FragmentProfile], pair_plan: FragmentPairPlan) -> str:
    fragment_a = fragments[pair_plan.fragment_a_index]
    fragment_b = fragments[pair_plan.fragment_b_index]
    return f"{fragment_a.fragment_id} <-> {fragment_b.fragment_id}"


def _format_duration(seconds: float) -> str:
    seconds = max(0, int(round(seconds)))
    hours, remainder = divmod(seconds, 3600)
    minutes, seconds = divmod(remainder, 60)
    if hours:
        return f"{hours:02d}:{minutes:02d}:{seconds:02d}"
    return f"{minutes:02d}:{seconds:02d}"


def _pair_key(fragment_a: FragmentProfile, fragment_b: FragmentProfile) -> str:
    return _pair_key_by_ids(fragment_a.fragment_id, fragment_b.fragment_id)


def _pair_key_by_ids(fragment_a_id: str, fragment_b_id: str) -> str:
    first, second = sorted((str(fragment_a_id), str(fragment_b_id)))
    return f"{len(first)}:{first}|{len(second)}:{second}"


def match_fragment_pair(
    fragment_a: FragmentProfile,
    fragment_b: FragmentProfile,
    config: MatchingConfig | None = None,
    edge_pair_plans: tuple[EdgePairPlan, ...] | None = None,
) -> MatchResult | None:
    """Return the strongest edge alignment for a pair of fragments."""

    config = config or MatchingConfig()
    candidates: list[MatchResult] = []
    if edge_pair_plans is None:
        edge_pair_plans = tuple(
            EdgePairPlan(edge_a_index=edge_a_index, edge_b_index=edge_b_index, prefilter_score=1.0)
            for edge_a_index in range(len(fragment_a.edge_candidates))
            for edge_b_index in range(len(fragment_b.edge_candidates))
        )
    for edge_pair_plan in edge_pair_plans:
        if edge_pair_plan.edge_a_index >= len(fragment_a.edge_candidates):
            continue
        if edge_pair_plan.edge_b_index >= len(fragment_b.edge_candidates):
            continue
        edge_a = fragment_a.edge_candidates[edge_pair_plan.edge_a_index]
        edge_b = fragment_b.edge_candidates[edge_pair_plan.edge_b_index]
        candidates.extend(_match_edge_pair(fragment_a, fragment_b, edge_a, edge_b, config))
    if not candidates:
        return None

    candidates.sort(key=lambda item: item.match_score, reverse=True)
    for rank, candidate in enumerate(candidates, start=1):
        candidate.rank_for_fragment_pair = rank
        candidate.is_primary_match = rank == 1

    best = candidates[0]
    best.alternative_alignments = candidates[1 : config.max_alternative_alignments_per_pair + 1]
    return best


def draw_match_overlay(match: MatchResult, config: MatchingConfig | None = None) -> np.ndarray:
    """Render a clear visual explanation of a proposed join."""

    config = config or MatchingConfig()
    image_a = _fragment_image(match.fragment_a, (205, 145, 55))
    image_b = _fragment_image(match.fragment_b, (70, 140, 230))
    mask_a = match.fragment_a.mask
    mask_b = match.fragment_b.mask

    angle = match.rotation_angle_degrees
    translation = np.array(match.translation_xy, dtype=np.float32)
    height_a, width_a = mask_a.shape[:2]
    height_b, width_b = mask_b.shape[:2]
    corners_a = np.array([[0, 0], [width_a, 0], [width_a, height_a], [0, height_a]], dtype=np.float32)
    corners_b = transform_points(
        np.array([[0, 0], [width_b, 0], [width_b, height_b], [0, height_b]], dtype=np.float32),
        angle,
        translation,
    )
    edge_a_world = match.edge_a.points
    edge_b_world = transform_points(match.edge_b.points, angle, translation)
    samples_a, _samples_b, geometry = _alignment_geometry_for_match(match, config)
    all_points = np.vstack([corners_a, corners_b, edge_a_world, edge_b_world, samples_a, geometry["transformed_b"]])
    margin = 60.0
    min_xy = np.floor(all_points.min(axis=0) - margin)
    max_xy = np.ceil(all_points.max(axis=0) + margin)
    world_size = np.maximum(max_xy - min_xy, 1.0)
    caption_height = MATCH_HEADER_HEIGHT
    full_panel_max_side = max(1020, int(config.overlay_max_side * 0.62))
    scale = min(1.0, full_panel_max_side / max(float(world_size[0]), float(world_size[1]) + caption_height))
    canvas_width = max(1020, int(np.ceil(world_size[0] * scale)))
    canvas_height = int(np.ceil(world_size[1] * scale)) + caption_height
    canvas = np.full((canvas_height, canvas_width, 3), 248, dtype=np.uint8)

    matrix_a = _canvas_affine(0.0, np.array([0.0, 0.0], dtype=np.float32), min_xy, scale, caption_height)
    matrix_b = _canvas_affine(angle, translation, min_xy, scale, caption_height)
    warped_a = cv2.warpAffine(image_a, matrix_a, (canvas_width, canvas_height), flags=cv2.INTER_LINEAR)
    warped_b = cv2.warpAffine(image_b, matrix_b, (canvas_width, canvas_height), flags=cv2.INTER_LINEAR)
    warped_mask_a = cv2.warpAffine(mask_a, matrix_a, (canvas_width, canvas_height), flags=cv2.INTER_NEAREST)
    warped_mask_b = cv2.warpAffine(mask_b, matrix_b, (canvas_width, canvas_height), flags=cv2.INTER_NEAREST)

    _composite_fragment(canvas, warped_a, warped_mask_a, tint_bgr=(230, 168, 72), alpha=0.92)
    _composite_fragment(canvas, warped_b, warped_mask_b, tint_bgr=(72, 125, 230), alpha=0.78)
    mask_overlap = (warped_mask_a > 0) & (warped_mask_b > 0)
    canvas[mask_overlap] = (
        0.42 * canvas[mask_overlap].astype(np.float32) + np.array([55, 55, 235], dtype=np.float32) * 0.58
    ).astype(np.uint8)

    edge_mask_a = np.zeros(canvas.shape[:2], dtype=np.uint8)
    edge_mask_b = np.zeros(canvas.shape[:2], dtype=np.uint8)
    edge_a_canvas = _world_to_canvas(edge_a_world, min_xy, scale, caption_height)
    edge_b_canvas = _world_to_canvas(edge_b_world, min_xy, scale, caption_height)
    thickness = max(2, int(round(config.overlay_edge_dilation_px * scale)))
    cv2.polylines(edge_mask_a, [edge_a_canvas.astype(np.int32)], False, 255, thickness)
    cv2.polylines(edge_mask_b, [edge_b_canvas.astype(np.int32)], False, 255, thickness)
    kernel_size = max(3, thickness * 2 + 1)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (kernel_size, kernel_size))
    join_area = cv2.bitwise_and(
        cv2.dilate(edge_mask_a, kernel, iterations=1),
        cv2.dilate(edge_mask_b, kernel, iterations=1),
    )
    canvas[join_area > 0] = (
        0.30 * canvas[join_area > 0].astype(np.float32)
        + np.array([0, 225, 255], dtype=np.float32) * 0.70
    ).astype(np.uint8)

    cv2.polylines(canvas, [edge_a_canvas.astype(np.int32)], False, (255, 255, 0), max(2, thickness // 2))
    cv2.polylines(canvas, [edge_b_canvas.astype(np.int32)], False, (255, 0, 255), max(2, thickness // 2))
    _draw_gap_samples(canvas, samples_a, geometry, min_xy, scale, caption_height, config)
    _draw_predicted_join(canvas, samples_a, geometry, min_xy, scale, caption_height)
    _draw_keypoints(canvas, match.edge_a.keypoints, min_xy, scale, caption_height, (255, 255, 0))
    transformed_b_keypoints = [
        {
            **item,
            "x": float(transform_points(np.array([[item["x"], item["y"]]], dtype=np.float32), angle, translation)[0, 0]),
            "y": float(transform_points(np.array([[item["x"], item["y"]]], dtype=np.float32), angle, translation)[0, 1]),
        }
        for item in match.edge_b.keypoints
    ]
    _draw_keypoints(canvas, transformed_b_keypoints, min_xy, scale, caption_height, (255, 0, 255))

    _draw_header(canvas, match)
    _label_fragment(canvas, warped_mask_a, f"A: {match.fragment_a.fragment_id}", (55, 95, 30))
    _label_fragment(canvas, warped_mask_b, f"B moved: {match.fragment_b.fragment_id}", (45, 55, 150))
    return _append_zoom_panel(canvas, samples_a, geometry, min_xy, scale, caption_height, config)


def transform_points(points: np.ndarray, angle_degrees: float, translation_xy: np.ndarray | tuple[float, float]) -> np.ndarray:
    """Apply a 2D rigid transform to row-vector points."""

    points = _coerce_points(points)
    angle = np.radians(angle_degrees)
    rotation = np.array(
        [[np.cos(angle), -np.sin(angle)], [np.sin(angle), np.cos(angle)]],
        dtype=np.float32,
    )
    translation = np.asarray(translation_xy, dtype=np.float32).reshape(1, 2)
    return (points @ rotation.T) + translation


def _match_edge_pair(
    fragment_a: FragmentProfile,
    fragment_b: FragmentProfile,
    edge_a: EdgeCandidate,
    edge_b: EdgeCandidate,
    config: MatchingConfig,
) -> list[MatchResult]:
    sample_count = max(12, config.resample_points)
    descriptor_a = _edge_descriptor(fragment_a, edge_a, config)
    descriptor_b = _edge_descriptor(fragment_b, edge_b, config)
    samples_a = descriptor_a.samples
    candidates: list[MatchResult] = []

    for reversed_b in (False, True):
        samples_b = descriptor_b.reversed_samples if reversed_b else descriptor_b.samples
        base_angle, _base_translation = _estimate_rigid_transform(samples_b, samples_a)
        trial_angles = [base_angle + offset for offset in config.rotation_offsets_degrees]
        anchor_indices = sorted(
            {
                int(round(fraction * (sample_count - 1)))
                for fraction in config.anchor_fractions
                if 0.0 <= fraction <= 1.0
            }
        )

        for angle in trial_angles:
            rotated_b = _rotate_points(samples_b, angle)
            translations = [samples_a.mean(axis=0) - rotated_b.mean(axis=0)]
            translations.extend(samples_a[index] - rotated_b[index] for index in anchor_indices)
            for translation in translations:
                metrics = _evaluate_alignment(
                    fragment_a,
                    fragment_b,
                    edge_a,
                    edge_b,
                    samples_a,
                    samples_b,
                    angle,
                    translation,
                    config,
                    descriptor_a,
                    descriptor_b,
                    reversed_b,
                )
                candidate = MatchResult(
                    match_id="",
                    fragment_a=fragment_a,
                    fragment_b=fragment_b,
                    edge_a=edge_a,
                    edge_b=edge_b,
                    rotation_angle_degrees=round(float(_normalize_degrees(angle)), 4),
                    translation_xy=(round(float(translation[0]), 4), round(float(translation[1]), 4)),
                    match_score=metrics["match_score"],
                    join_ratio=metrics["join_ratio"],
                    mask_overlap_ratio=metrics["mask_overlap_ratio"],
                    contact_length_ratio=metrics["contact_length_ratio"],
                    edge_length_balance=metrics["edge_length_balance"],
                    normal_opposition_score=metrics["normal_opposition_score"],
                    curvature_similarity_score=metrics["curvature_similarity_score"],
                    edge_gap_mean_px=metrics["edge_gap_mean_px"],
                    edge_gap_p90_px=metrics["edge_gap_p90_px"],
                    edge_gap_max_px=metrics["edge_gap_max_px"],
                    edge_gap_std_px=metrics["edge_gap_std_px"],
                    joined_edge_length_px=metrics["joined_edge_length_px"],
                    mask_overlap_penalty=metrics["mask_overlap_penalty"],
                    endpoint_alignment_score=metrics["endpoint_alignment_score"],
                    texture_color_similarity_score=metrics["texture_color_similarity_score"],
                    score_components=metrics["score_components"],
                    confidence=metrics["confidence"],
                    status=metrics["status"],
                    reversed_b_edge=reversed_b,
                )
                candidates.append(candidate)
    return candidates


def _evaluate_alignment(
    fragment_a: FragmentProfile,
    fragment_b: FragmentProfile,
    edge_a: EdgeCandidate,
    edge_b: EdgeCandidate,
    samples_a: np.ndarray,
    samples_b: np.ndarray,
    angle: float,
    translation: np.ndarray,
    config: MatchingConfig,
    descriptor_a: EdgeDescriptor | None = None,
    descriptor_b: EdgeDescriptor | None = None,
    reversed_b: bool = False,
) -> dict[str, Any]:
    tolerance = max(config.distance_tolerance_px, 1.0)
    geometry = _edge_distance_geometry(samples_a, samples_b, angle, translation, tolerance)
    b_to_a = geometry["b_to_a"]
    a_to_b = geometry["a_to_b"]
    b_contact = geometry["b_contact"]
    a_contact = geometry["a_contact"]

    contact_fraction_a = float(np.mean(a_contact))
    contact_fraction_b = float(np.mean(b_contact))
    join_ratio = 0.5 * (contact_fraction_a + contact_fraction_b)
    contact_length_ratio = min(contact_fraction_a, contact_fraction_b)
    contact_length_a = edge_a.length_px * contact_fraction_a
    contact_length_b = edge_b.length_px * contact_fraction_b
    joined_edge_length = min(contact_length_a, contact_length_b)

    all_gaps = np.concatenate([b_to_a, a_to_b])
    mean_gap = float(np.mean(all_gaps))
    p90_gap = float(np.percentile(all_gaps, 90))
    max_gap = float(np.max(all_gaps))
    std_gap = float(np.std(all_gaps))

    edge_length_balance = min(edge_a.length_px, edge_b.length_px) / max(edge_a.length_px, edge_b.length_px, 1.0)
    relative_join_target = float(
        config.relative_join_length_scale
        * max(min(fragment_a.bbox_diagonal_px, fragment_b.bbox_diagonal_px), 1.0)
    )
    joined_edge_length_target = max(
        config.strong_match_min_edge_length_px,
        relative_join_target,
        1.0,
    )
    length_support_score = min(
        1.0,
        joined_edge_length / joined_edge_length_target,
    )

    gap_mean_score = float(np.exp(-mean_gap / (tolerance * 1.35)))
    gap_std_score = float(np.exp(-std_gap / (tolerance * 2.2)))
    gap_p90_score = float(np.exp(-max(0.0, p90_gap - tolerance) / (tolerance * 2.4)))
    gap_max_score = float(np.exp(-max(0.0, max_gap - tolerance * 2.0) / (tolerance * 5.0)))
    gap_quality_score = float(
        np.clip(
            0.45 * gap_mean_score
            + 0.25 * gap_std_score
            + 0.20 * gap_p90_score
            + 0.10 * gap_max_score,
            0.0,
            1.0,
        )
    )

    normal_opposition_score = _normal_opposition_score(
        fragment_a,
        fragment_b,
        samples_a,
        samples_b,
        angle,
        geometry,
        descriptor_a=descriptor_a,
        descriptor_b=descriptor_b,
        reversed_b=reversed_b,
    )
    curvature_similarity_score = _curvature_similarity_score(
        samples_a,
        samples_b,
        geometry,
        descriptor_a=descriptor_a,
        descriptor_b=descriptor_b,
        reversed_b=reversed_b,
    )
    endpoint_alignment_score = _endpoint_alignment_score(samples_a, geometry["transformed_b"], geometry, tolerance)

    geometry_score = float(
        np.clip(
            0.26 * gap_quality_score
            + 0.22 * normal_opposition_score
            + 0.18 * curvature_similarity_score
            + 0.16 * endpoint_alignment_score
            + 0.10 * edge_length_balance
            + 0.08 * join_ratio,
            0.0,
            1.0,
        )
    )
    contact_support_score = min(contact_length_ratio, length_support_score)
    support_gate = 0.10 + 0.90 * contact_support_score
    balance_gate = 0.35 + 0.65 * edge_length_balance
    preliminary_score = geometry_score * support_gate * balance_gate

    mask_overlap_ratio = 0.0
    mask_overlap_penalty = 0.0
    overlap_score = 1.0
    texture_color_similarity_score = None
    texture_gate = 1.0
    expensive_metric_threshold = max(0.08, config.min_output_score * 0.5)
    if preliminary_score >= expensive_metric_threshold and contact_length_ratio >= 0.12:
        mask_overlap_ratio = _estimate_mask_overlap_ratio(fragment_a, fragment_b, angle, translation)
        mask_overlap_penalty = _mask_overlap_penalty(mask_overlap_ratio, config)
        overlap_score = max(0.0, 1.0 - mask_overlap_penalty)
        if contact_length_ratio >= 0.18 and mean_gap <= tolerance * 3.0:
            texture_color_similarity_score = _texture_color_similarity_score(
                fragment_a=fragment_a,
                fragment_b=fragment_b,
                samples_a=samples_a,
                samples_b=samples_b,
                geometry=geometry,
                config=config,
            )
            texture_gate = (
                1.0
                if texture_color_similarity_score is None
                else 0.82 + 0.18 * texture_color_similarity_score
            )

    match_score = preliminary_score * (overlap_score**2.0) * texture_gate
    match_score = float(np.clip(match_score, 0.0, 1.0))
    status = _match_status(
        match_score=match_score,
        contact_length_ratio=contact_length_ratio,
        joined_edge_length_px=joined_edge_length,
        mask_overlap_ratio=mask_overlap_ratio,
        mask_overlap_penalty=mask_overlap_penalty,
        normal_opposition_score=normal_opposition_score,
        curvature_similarity_score=curvature_similarity_score,
        gap_mean_px=mean_gap,
        gap_max_px=max_gap,
        config=config,
    )
    score_components = {
        "geometry_score": round(geometry_score, 4),
        "gap_quality_score": round(gap_quality_score, 4),
        "length_support_score": round(float(length_support_score), 4),
        "joined_edge_length_target_px": round(float(joined_edge_length_target), 3),
        "contact_support_score": round(float(contact_support_score), 4),
        "support_gate": round(float(support_gate), 4),
        "balance_gate": round(float(balance_gate), 4),
        "overlap_score": round(float(overlap_score), 4),
        "texture_gate": round(float(texture_gate), 4),
    }
    return {
        "match_score": round(match_score, 4),
        "join_ratio": round(float(join_ratio), 4),
        "mask_overlap_ratio": round(float(mask_overlap_ratio), 4),
        "contact_length_ratio": round(float(contact_length_ratio), 4),
        "edge_length_balance": round(float(edge_length_balance), 4),
        "normal_opposition_score": round(float(normal_opposition_score), 4),
        "curvature_similarity_score": round(float(curvature_similarity_score), 4),
        "edge_gap_mean_px": round(mean_gap, 3),
        "edge_gap_p90_px": round(p90_gap, 3),
        "edge_gap_max_px": round(max_gap, 3),
        "edge_gap_std_px": round(std_gap, 3),
        "joined_edge_length_px": round(float(joined_edge_length), 3),
        "mask_overlap_penalty": round(float(mask_overlap_penalty), 4),
        "endpoint_alignment_score": round(float(endpoint_alignment_score), 4),
        "texture_color_similarity_score": (
            None if texture_color_similarity_score is None else round(float(texture_color_similarity_score), 4)
        ),
        "score_components": score_components,
        "confidence": round(match_score, 4),
        "status": status,
    }


def _edge_distance_geometry(
    samples_a: np.ndarray,
    samples_b: np.ndarray,
    angle: float,
    translation: np.ndarray,
    tolerance: float,
) -> dict[str, Any]:
    transformed_b = transform_points(samples_b, angle, translation)
    pairwise = np.linalg.norm(transformed_b[:, None, :] - samples_a[None, :, :], axis=2)
    nearest_a_for_b = np.argmin(pairwise, axis=1)
    nearest_b_for_a = np.argmin(pairwise, axis=0)
    b_to_a = pairwise[np.arange(len(samples_b)), nearest_a_for_b]
    a_to_b = pairwise[nearest_b_for_a, np.arange(len(samples_a))]
    return {
        "transformed_b": transformed_b,
        "pairwise": pairwise,
        "nearest_a_for_b": nearest_a_for_b,
        "nearest_b_for_a": nearest_b_for_a,
        "b_to_a": b_to_a,
        "a_to_b": a_to_b,
        "b_contact": b_to_a <= tolerance,
        "a_contact": a_to_b <= tolerance,
    }


def _normal_opposition_score(
    fragment_a: FragmentProfile,
    fragment_b: FragmentProfile,
    samples_a: np.ndarray,
    samples_b: np.ndarray,
    angle_degrees: float,
    geometry: dict[str, Any],
    descriptor_a: EdgeDescriptor | None = None,
    descriptor_b: EdgeDescriptor | None = None,
    reversed_b: bool = False,
) -> float:
    contact_indices = np.flatnonzero(geometry["b_contact"])
    if len(contact_indices) == 0:
        return 0.0

    normals_a = descriptor_a.normals if descriptor_a is not None else _oriented_edge_normals(fragment_a.mask, samples_a)
    if descriptor_b is not None:
        base_normals_b = descriptor_b.reversed_normals if reversed_b else descriptor_b.normals
    else:
        base_normals_b = _oriented_edge_normals(fragment_b.mask, samples_b)
    normals_b = _rotate_vectors(base_normals_b, angle_degrees)
    nearest_a = geometry["nearest_a_for_b"][contact_indices]
    dots = np.sum(normals_a[nearest_a] * normals_b[contact_indices], axis=1)
    scores = np.clip((1.0 - dots) * 0.5, 0.0, 1.0)
    return float(np.mean(scores)) if len(scores) else 0.0


def _curvature_similarity_score(
    samples_a: np.ndarray,
    samples_b: np.ndarray,
    geometry: dict[str, Any],
    descriptor_a: EdgeDescriptor | None = None,
    descriptor_b: EdgeDescriptor | None = None,
    reversed_b: bool = False,
) -> float:
    contact_indices = np.flatnonzero(geometry["b_contact"])
    if len(contact_indices) < 2:
        return 0.0

    curvature_a = descriptor_a.curvature if descriptor_a is not None else _turning_angle_profile(samples_a)
    if descriptor_b is not None:
        curvature_b = descriptor_b.reversed_curvature if reversed_b else descriptor_b.curvature
    else:
        curvature_b = _turning_angle_profile(samples_b)
    nearest_a = geometry["nearest_a_for_b"][contact_indices]
    differences = np.abs(np.abs(curvature_a[nearest_a]) - np.abs(curvature_b[contact_indices]))
    mean_difference = float(np.mean(differences))
    return float(np.clip(np.exp(-mean_difference / 0.55), 0.0, 1.0))


def _endpoint_alignment_score(
    samples_a: np.ndarray,
    transformed_b: np.ndarray,
    geometry: dict[str, Any],
    tolerance: float,
) -> float:
    a_indices = np.flatnonzero(geometry["a_contact"])
    b_indices = np.flatnonzero(geometry["b_contact"])
    if len(a_indices) < 2 or len(b_indices) < 2:
        return 0.0

    a_start = samples_a[int(a_indices[0])]
    a_end = samples_a[int(a_indices[-1])]
    b_start = transformed_b[int(b_indices[0])]
    b_end = transformed_b[int(b_indices[-1])]
    direct_gap = 0.5 * (np.linalg.norm(a_start - b_start) + np.linalg.norm(a_end - b_end))
    crossed_gap = 0.5 * (np.linalg.norm(a_start - b_end) + np.linalg.norm(a_end - b_start))
    endpoint_gap = float(min(direct_gap, crossed_gap))
    return float(np.clip(np.exp(-endpoint_gap / (tolerance * 1.8)), 0.0, 1.0))


def _mask_overlap_penalty(mask_overlap_ratio: float, config: MatchingConfig) -> float:
    if mask_overlap_ratio <= 0.0:
        return 0.0
    ratio = max(config.mask_overlap_penalty_ratio, 1e-6)
    return float(np.clip((mask_overlap_ratio / ratio) ** 1.35, 0.0, 1.0))


def _texture_color_similarity_score(
    fragment_a: FragmentProfile,
    fragment_b: FragmentProfile,
    samples_a: np.ndarray,
    samples_b: np.ndarray,
    geometry: dict[str, Any],
    config: MatchingConfig,
) -> float | None:
    if fragment_a.image_path is None or fragment_b.image_path is None:
        return None
    if not fragment_a.image_path.exists() or not fragment_b.image_path.exists():
        return None

    contact_indices = np.flatnonzero(geometry["b_contact"])
    if len(contact_indices) < 3:
        return None

    lab_a = _fragment_lab_image(fragment_a)
    lab_b = _fragment_lab_image(fragment_b)
    if lab_a is None or lab_b is None:
        return None
    selected = contact_indices[
        np.linspace(0, len(contact_indices) - 1, min(len(contact_indices), 32), dtype=np.int32)
    ]
    nearest_a = geometry["nearest_a_for_b"][selected]
    radius = max(1, int(config.texture_sample_radius_px))
    colors_a: list[np.ndarray] = []
    colors_b: list[np.ndarray] = []
    for a_index, b_index in zip(nearest_a, selected):
        color_a = _mean_lab_patch(lab_a, fragment_a.mask, samples_a[int(a_index)], radius)
        color_b = _mean_lab_patch(lab_b, fragment_b.mask, samples_b[int(b_index)], radius)
        if color_a is not None and color_b is not None:
            colors_a.append(color_a)
            colors_b.append(color_b)

    if not colors_a or not colors_b:
        return None
    mean_delta = float(np.mean(np.linalg.norm(np.vstack(colors_a) - np.vstack(colors_b), axis=1)))
    return float(np.clip(np.exp(-mean_delta / 42.0), 0.0, 1.0))


def _fragment_lab_image(fragment: FragmentProfile) -> np.ndarray | None:
    if fragment.image_path is None or not fragment.image_path.exists():
        return None
    height, width = fragment.mask.shape[:2]
    cache_key = (str(fragment.image_path.resolve()), width, height)
    cached = _LAB_IMAGE_CACHE.get(cache_key)
    if cached is not None:
        return cached

    image = read_image(fragment.image_path)
    if image.shape[:2] != fragment.mask.shape[:2]:
        image = cv2.resize(image, (width, height), interpolation=cv2.INTER_AREA)
    lab_image = cv2.cvtColor(image, cv2.COLOR_BGR2LAB)
    _LAB_IMAGE_CACHE[cache_key] = lab_image
    return lab_image


def _estimate_rigid_transform(source: np.ndarray, target: np.ndarray) -> tuple[float, np.ndarray]:
    """Estimate the least-squares rigid transform mapping source onto target."""

    source_centroid = source.mean(axis=0)
    target_centroid = target.mean(axis=0)
    source_centered = source - source_centroid
    target_centered = target - target_centroid
    covariance = source_centered.T @ target_centered
    u_matrix, _singular_values, vt_matrix = np.linalg.svd(covariance)
    rotation = vt_matrix.T @ u_matrix.T
    if np.linalg.det(rotation) < 0:
        vt_matrix[-1, :] *= -1
        rotation = vt_matrix.T @ u_matrix.T
    angle = float(np.degrees(np.arctan2(rotation[1, 0], rotation[0, 0])))
    translation = target_centroid - (source_centroid @ rotation.T)
    return angle, translation.astype(np.float32)


def _rotate_points(points: np.ndarray, angle_degrees: float) -> np.ndarray:
    return transform_points(points, angle_degrees, (0.0, 0.0))


def _rotate_vectors(vectors: np.ndarray, angle_degrees: float) -> np.ndarray:
    angle = np.radians(angle_degrees)
    rotation = np.array(
        [[np.cos(angle), -np.sin(angle)], [np.sin(angle), np.cos(angle)]],
        dtype=np.float32,
    )
    return np.asarray(vectors, dtype=np.float32) @ rotation.T


def _edge_tangents(points: np.ndarray) -> np.ndarray:
    points = np.asarray(points, dtype=np.float32).reshape(-1, 2)
    if len(points) < 2:
        return np.zeros((len(points), 2), dtype=np.float32)
    previous_points = np.vstack([points[:1], points[:-1]])
    next_points = np.vstack([points[1:], points[-1:]])
    vectors = next_points - previous_points
    norms = np.linalg.norm(vectors, axis=1, keepdims=True)
    norms[norms <= 1e-6] = 1.0
    return (vectors / norms).astype(np.float32)


def _oriented_edge_normals(mask: np.ndarray, samples: np.ndarray) -> np.ndarray:
    tangents = _edge_tangents(samples)
    candidate_normals = np.column_stack([-tangents[:, 1], tangents[:, 0]]).astype(np.float32)
    opposite_normals = -candidate_normals
    probe_distance = 4.0
    positive_inside = _mask_values_at(mask, samples + candidate_normals * probe_distance)
    negative_inside = _mask_values_at(mask, samples + opposite_normals * probe_distance)
    use_positive = positive_inside <= negative_inside
    return np.where(use_positive.reshape(-1, 1), candidate_normals, opposite_normals).astype(np.float32)


def _mask_values_at(mask: np.ndarray, points: np.ndarray) -> np.ndarray:
    rounded = np.rint(points).astype(np.int32)
    height, width = mask.shape[:2]
    valid = (
        (rounded[:, 0] >= 0)
        & (rounded[:, 0] < width)
        & (rounded[:, 1] >= 0)
        & (rounded[:, 1] < height)
    )
    values = np.zeros(len(rounded), dtype=np.float32)
    if np.any(valid):
        valid_points = rounded[valid]
        values[valid] = (mask[valid_points[:, 1], valid_points[:, 0]] > 0).astype(np.float32)
    return values


def _turning_angle_profile(points: np.ndarray) -> np.ndarray:
    points = np.asarray(points, dtype=np.float32).reshape(-1, 2)
    profile = np.zeros(len(points), dtype=np.float32)
    if len(points) < 3:
        return profile

    previous_vectors = points[1:-1] - points[:-2]
    next_vectors = points[2:] - points[1:-1]
    previous_norms = np.linalg.norm(previous_vectors, axis=1)
    next_norms = np.linalg.norm(next_vectors, axis=1)
    valid = (previous_norms > 1e-6) & (next_norms > 1e-6)
    if np.any(valid):
        previous_unit = previous_vectors[valid] / previous_norms[valid].reshape(-1, 1)
        next_unit = next_vectors[valid] / next_norms[valid].reshape(-1, 1)
        cross = previous_unit[:, 0] * next_unit[:, 1] - previous_unit[:, 1] * next_unit[:, 0]
        dot = np.sum(previous_unit * next_unit, axis=1)
        profile_indices = np.flatnonzero(valid) + 1
        profile[profile_indices] = np.arctan2(cross, dot).astype(np.float32)
    if len(profile) > 2:
        profile[0] = profile[1]
        profile[-1] = profile[-2]
    return profile


def _mean_lab_patch(
    lab_image: np.ndarray,
    mask: np.ndarray,
    point: np.ndarray,
    radius: int,
) -> np.ndarray | None:
    x, y = np.rint(point).astype(int)
    height, width = mask.shape[:2]
    x0 = max(0, x - radius)
    x1 = min(width, x + radius + 1)
    y0 = max(0, y - radius)
    y1 = min(height, y + radius + 1)
    if x0 >= x1 or y0 >= y1:
        return None
    patch = lab_image[y0:y1, x0:x1]
    patch_mask = mask[y0:y1, x0:x1] > 0
    if np.any(patch_mask):
        return patch[patch_mask].astype(np.float32).mean(axis=0)
    return patch.reshape(-1, 3).astype(np.float32).mean(axis=0)


def _inverse_transform_points(points: np.ndarray, angle_degrees: float, translation: np.ndarray) -> np.ndarray:
    shifted = _coerce_points(points) - np.asarray(translation, dtype=np.float32).reshape(1, 2)
    return _rotate_vectors(shifted, -angle_degrees)


def _estimate_mask_overlap_ratio(
    fragment_a: FragmentProfile,
    fragment_b: FragmentProfile,
    angle_degrees: float,
    translation: np.ndarray,
) -> float:
    if len(fragment_a.mask_sample_points_xy) == 0 or len(fragment_b.mask_sample_points_xy) == 0:
        return 0.0

    transformed = transform_points(fragment_b.mask_sample_points_xy, angle_degrees, translation)
    rounded = np.rint(transformed).astype(np.int32)
    height, width = fragment_a.mask.shape[:2]
    valid = (
        (rounded[:, 0] >= 0)
        & (rounded[:, 0] < width)
        & (rounded[:, 1] >= 0)
        & (rounded[:, 1] < height)
    )
    if not np.any(valid):
        b_overlap_ratio = 0.0
    else:
        valid_points = rounded[valid]
        overlap_count = np.count_nonzero(fragment_a.mask[valid_points[:, 1], valid_points[:, 0]] > 0)
        b_overlap_ratio = overlap_count / max(len(fragment_b.mask_sample_points_xy), 1)

    inverse_a = _inverse_transform_points(fragment_a.mask_sample_points_xy, angle_degrees, translation)
    rounded_inverse = np.rint(inverse_a).astype(np.int32)
    height_b, width_b = fragment_b.mask.shape[:2]
    valid_inverse = (
        (rounded_inverse[:, 0] >= 0)
        & (rounded_inverse[:, 0] < width_b)
        & (rounded_inverse[:, 1] >= 0)
        & (rounded_inverse[:, 1] < height_b)
    )
    if not np.any(valid_inverse):
        a_overlap_ratio = 0.0
    else:
        valid_points = rounded_inverse[valid_inverse]
        overlap_count = np.count_nonzero(fragment_b.mask[valid_points[:, 1], valid_points[:, 0]] > 0)
        a_overlap_ratio = overlap_count / max(len(fragment_a.mask_sample_points_xy), 1)

    return float(max(a_overlap_ratio, b_overlap_ratio))


def _match_status(
    match_score: float,
    contact_length_ratio: float,
    joined_edge_length_px: float,
    mask_overlap_ratio: float,
    mask_overlap_penalty: float,
    normal_opposition_score: float,
    curvature_similarity_score: float,
    gap_mean_px: float,
    gap_max_px: float,
    config: MatchingConfig,
) -> str:
    record = {
        "match_score": match_score,
        "contact_length_ratio": contact_length_ratio,
        "joined_edge_length_px": joined_edge_length_px,
        "mask_overlap_ratio": mask_overlap_ratio,
        "mask_overlap_penalty": mask_overlap_penalty,
        "normal_opposition_score": normal_opposition_score,
        "curvature_similarity_score": curvature_similarity_score,
        "edge_gap_mean_px": gap_mean_px,
        "edge_gap_max_px": gap_max_px,
    }
    return classify_match_record(record, config)


def _record_float(record: dict[str, Any], key: str, default: float = 0.0) -> float:
    try:
        return float(record.get(key, default))
    except (TypeError, ValueError):
        return default


def classify_match_record(record: dict[str, Any], config: MatchingConfig | None = None) -> str:
    """Classify a match candidate using final expert-review thresholds."""

    config = config or MatchingConfig()
    match_score = _record_float(record, "match_score")
    contact_length_ratio = _record_float(record, "contact_length_ratio")
    joined_edge_length_px = _record_float(record, "joined_edge_length_px")
    gap_mean_px = _record_float(record, "edge_gap_mean_px")
    gap_max_px = _record_float(record, "edge_gap_max_px")
    mask_overlap_ratio = _record_float(record, "mask_overlap_ratio")
    mask_overlap_penalty = _record_float(record, "mask_overlap_penalty")
    normal_opposition_score = _record_float(record, "normal_opposition_score")
    curvature_similarity_score = _record_float(record, "curvature_similarity_score")

    if (
        match_score >= config.strong_match_min_score
        and contact_length_ratio >= config.strong_match_min_contact_length_ratio
        and joined_edge_length_px >= config.strong_match_min_joined_edge_length_px
        and gap_mean_px <= config.strong_match_max_edge_gap_mean_px
        and gap_max_px <= config.strong_match_max_edge_gap_max_px
        and mask_overlap_penalty <= config.strong_match_max_mask_overlap_penalty
        and normal_opposition_score >= 0.55
        and curvature_similarity_score >= 0.45
    ):
        return STRONG_STATUS

    if (
        match_score >= config.probable_match_min_score
        and contact_length_ratio >= config.probable_match_min_contact_length_ratio
        and joined_edge_length_px >= config.probable_match_min_joined_edge_length_px
        and gap_mean_px <= config.probable_match_max_edge_gap_mean_px
        and gap_max_px <= config.probable_match_max_edge_gap_max_px
        and mask_overlap_penalty <= config.probable_match_max_mask_overlap_penalty
        and normal_opposition_score >= 0.45
        and curvature_similarity_score >= 0.35
    ):
        return PROBABLE_STATUS

    if (
        match_score >= config.review_match_min_score
        and contact_length_ratio >= config.min_primary_contact_length_ratio
        and mask_overlap_ratio <= 0.16
        and normal_opposition_score >= 0.32
    ):
        return REVIEW_STATUS
    return WEAK_STATUS


def system_recommendation_for_status(status: str | None) -> str:
    if status in {STRONG_STATUS, PROBABLE_STATUS, REVIEW_STATUS, COMPETING_STATUS}:
        return str(status)
    return REVIEW_STATUS


def config_from_match_payload(payload: dict[str, Any], overrides: MatchingConfig | None = None) -> MatchingConfig:
    """Build a review config from a match payload while tolerating older JSON."""

    if overrides is not None:
        return overrides

    parameters = payload.get("parameters", {})
    if not isinstance(parameters, dict):
        return MatchingConfig()

    field_names = {item.name for item in fields(MatchingConfig)}
    usable = {key: value for key, value in parameters.items() if key in field_names}
    return MatchingConfig(**usable)


def finalize_match_review_payload(
    payload: dict[str, Any],
    config: MatchingConfig | None = None,
) -> dict[str, Any]:
    """Apply current final-review labels and curation flags to JSON records."""

    review_config = config_from_match_payload(payload, config)
    matches = payload.get("matches", [])
    if isinstance(matches, list):
        finalize_match_review_records(matches, review_config)
    payload["final_review"] = {
        "status_order": list(STATUS_ORDER),
        "system_recommendation_values": [
            STRONG_STATUS,
            PROBABLE_STATUS,
            REVIEW_STATUS,
            COMPETING_STATUS,
        ],
        "expert_decision_options": list(EXPERT_DECISION_OPTIONS),
        "expert_decision_default": EXPERT_PENDING,
        "top_k_per_fragment": review_config.final_top_k_per_fragment,
        "strong_thresholds": {
            "match_score_min": review_config.strong_match_min_score,
            "contact_length_ratio_min": review_config.strong_match_min_contact_length_ratio,
            "joined_edge_length_px_min": review_config.strong_match_min_joined_edge_length_px,
            "edge_gap_mean_px_max": review_config.strong_match_max_edge_gap_mean_px,
            "edge_gap_max_px_max": review_config.strong_match_max_edge_gap_max_px,
            "mask_overlap_penalty_max": review_config.strong_match_max_mask_overlap_penalty,
        },
        "probable_thresholds": {
            "match_score_min": review_config.probable_match_min_score,
            "contact_length_ratio_min": review_config.probable_match_min_contact_length_ratio,
            "joined_edge_length_px_min": review_config.probable_match_min_joined_edge_length_px,
            "edge_gap_mean_px_max": review_config.probable_match_max_edge_gap_mean_px,
            "edge_gap_max_px_max": review_config.probable_match_max_edge_gap_max_px,
            "mask_overlap_penalty_max": review_config.probable_match_max_mask_overlap_penalty,
        },
    }
    return payload


def finalize_match_review_records(records: list[dict[str, Any]], config: MatchingConfig | None = None) -> None:
    """Mutate match dicts with final status, expert decision, conflict, and top-k flags."""

    config = config or MatchingConfig()
    for record in records:
        if not isinstance(record, dict):
            continue
        status = classify_match_record(record, config)
        record["status"] = status
        record["system_recommendation"] = system_recommendation_for_status(status)
        record["expert_decision"] = EXPERT_PENDING
        record["is_primary_candidate"] = bool(record.get("is_primary_match", True))
        record["review_flags"] = []
        record["competing_edge_id"] = None
        record["competing_with_match_id"] = None

    _mark_competing_candidate_records(records)
    _mark_top_k_primary_candidate_records(records, config)


def _record_quality_sort_key(record: dict[str, Any]) -> tuple[float, float, float, str]:
    return (
        _record_float(record, "match_score"),
        _record_float(record, "contact_length_ratio"),
        _record_float(record, "joined_edge_length_px"),
        str(record.get("match_id", "")),
    )


def _record_edge_keys(record: dict[str, Any]) -> tuple[tuple[str, str], tuple[str, str]]:
    return (
        (str(record.get("fragment_a_id", "")), str(record.get("edge_candidate_a_id", ""))),
        (str(record.get("fragment_b_id", "")), str(record.get("edge_candidate_b_id", ""))),
    )


def _record_edge_label(edge_key: tuple[str, str]) -> str:
    fragment_id, edge_id = edge_key
    return f"{fragment_id}:{edge_id}"


def _record_other_fragment_for_edge(record: dict[str, Any], edge_key: tuple[str, str]) -> str:
    edge_a, edge_b = _record_edge_keys(record)
    if edge_key == edge_a:
        return edge_b[0]
    return edge_a[0]


def _append_review_flag(record: dict[str, Any], flag: str) -> None:
    flags = record.setdefault("review_flags", [])
    if not isinstance(flags, list):
        flags = []
        record["review_flags"] = flags
    if flag not in flags:
        flags.append(flag)


def _mark_competing_candidate_records(records: list[dict[str, Any]]) -> None:
    edges_to_records: dict[tuple[str, str], list[dict[str, Any]]] = defaultdict(list)
    for record in records:
        if not isinstance(record, dict):
            continue
        if record.get("status") not in {STRONG_STATUS, PROBABLE_STATUS}:
            continue
        for edge_key in _record_edge_keys(record):
            if edge_key[0] and edge_key[1]:
                edges_to_records[edge_key].append(record)

    for edge_key, edge_records in edges_to_records.items():
        other_fragments = {
            _record_other_fragment_for_edge(record, edge_key)
            for record in edge_records
        }
        if len(edge_records) <= 1 or len(other_fragments) <= 1:
            continue
        ordered = sorted(edge_records, key=_record_quality_sort_key, reverse=True)
        winner = ordered[0]
        winner_id = str(winner.get("match_id", ""))
        for loser in ordered[1:]:
            loser["status"] = COMPETING_STATUS
            loser["system_recommendation"] = COMPETING_STATUS
            loser["expert_decision"] = EXPERT_PENDING
            loser["is_primary_candidate"] = False
            loser["competing_edge_id"] = _record_edge_label(edge_key)
            loser["competing_with_match_id"] = winner_id
            _append_review_flag(loser, "competing_edge_candidate")


def _mark_top_k_primary_candidate_records(
    records: list[dict[str, Any]],
    config: MatchingConfig,
) -> None:
    top_k = config.final_top_k_per_fragment
    if top_k is None or int(top_k) <= 0:
        return

    selected_counts: dict[str, int] = defaultdict(int)
    ordered = sorted(
        [record for record in records if isinstance(record, dict)],
        key=_record_quality_sort_key,
        reverse=True,
    )
    for record in ordered:
        if not bool(record.get("is_primary_match", True)):
            record["is_primary_candidate"] = False
            continue
        if record.get("status") == COMPETING_STATUS:
            record["is_primary_candidate"] = False
            continue

        fragment_ids = [str(record.get("fragment_a_id", "")), str(record.get("fragment_b_id", ""))]
        fragment_ids = [fragment_id for fragment_id in fragment_ids if fragment_id]
        if any(selected_counts[fragment_id] >= int(top_k) for fragment_id in fragment_ids):
            record["is_primary_candidate"] = False
            _append_review_flag(record, "outside_top_k_for_fragment")
            continue

        record["is_primary_candidate"] = True
        for fragment_id in fragment_ids:
            selected_counts[fragment_id] += 1


def _match_to_json(match: MatchResult, project_root: Path) -> dict[str, Any]:
    payload = _alignment_to_json(match, project_root, include_keypoints=True, include_outputs=True)
    payload["alternative_alignments"] = [
        _alignment_to_json(alternative, project_root, include_keypoints=False, include_outputs=False)
        for alternative in match.alternative_alignments
    ]
    return payload


def _alignment_to_json(
    match: MatchResult,
    project_root: Path,
    include_keypoints: bool,
    include_outputs: bool,
) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "pair_alignment_rank": match.rank_for_fragment_pair,
        "is_primary_match": match.is_primary_match,
        "match_id": match.match_id,
        "fragment_a_id": match.fragment_a.fragment_id,
        "fragment_b_id": match.fragment_b.fragment_id,
        "edge_candidate_a_id": match.edge_a.edge_id,
        "edge_candidate_b_id": match.edge_b.edge_id,
        "rotation_angle_degrees": match.rotation_angle_degrees,
        "translation_offset_px": {
            "x": match.translation_xy[0],
            "y": match.translation_xy[1],
        },
        "match_score": match.match_score,
        "join_ratio": match.join_ratio,
        "contact_length_ratio": match.contact_length_ratio,
        "edge_length_balance": match.edge_length_balance,
        "normal_opposition_score": match.normal_opposition_score,
        "curvature_similarity_score": match.curvature_similarity_score,
        "mask_overlap_ratio": match.mask_overlap_ratio,
        "mask_overlap_penalty": match.mask_overlap_penalty,
        "edge_gap_mean_px": match.edge_gap_mean_px,
        "edge_gap_p90_px": match.edge_gap_p90_px,
        "edge_gap_max_px": match.edge_gap_max_px,
        "edge_gap_std_px": match.edge_gap_std_px,
        "gap_statistics_px": {
            "mean": match.edge_gap_mean_px,
            "p90": match.edge_gap_p90_px,
            "max": match.edge_gap_max_px,
            "std": match.edge_gap_std_px,
        },
        "join_samples": _join_samples_to_json(match),
        "joined_edge_length_px": match.joined_edge_length_px,
        "endpoint_alignment_score": match.endpoint_alignment_score,
        "texture_color_similarity_score": match.texture_color_similarity_score,
        "score_components": match.score_components,
        "confidence": match.confidence,
        "status": match.status,
        "system_recommendation": match.system_recommendation or system_recommendation_for_status(match.status),
        "expert_decision": match.expert_decision,
        "is_primary_candidate": match.is_primary_candidate,
        "review_flags": match.review_flags,
        "competing_edge_id": match.competing_edge_id,
        "competing_with_match_id": match.competing_with_match_id,
        "reversed_b_edge_order_for_alignment": match.reversed_b_edge,
    }
    if include_keypoints:
        payload["edge_a_keypoints"] = match.edge_a.keypoints
        payload["edge_b_keypoints"] = match.edge_b.keypoints
    if include_outputs:
        payload["outputs"] = {
            "overlay": relative_or_absolute(match.overlay_path, project_root) if match.overlay_path else None,
        }
    return payload


def _join_samples_to_json(match: MatchResult, max_samples: int = 12) -> list[dict[str, Any]]:
    config = MatchingConfig()
    samples_a, _samples_b, geometry = _alignment_geometry_for_match(match, config)
    transformed_b = geometry["transformed_b"]
    nearest_a = geometry["nearest_a_for_b"]
    gaps = geometry["b_to_a"]
    contact_indices = np.flatnonzero(gaps <= max(config.distance_tolerance_px, 1.0))
    if len(contact_indices) == 0:
        contact_indices = np.argsort(gaps)[: min(len(gaps), max_samples)]
    if len(contact_indices) > max_samples:
        contact_indices = contact_indices[np.linspace(0, len(contact_indices) - 1, max_samples, dtype=np.int32)]

    records: list[dict[str, Any]] = []
    for index in contact_indices:
        source_index = int(nearest_a[index])
        source_point = samples_a[source_index]
        candidate_point = transformed_b[int(index)]
        records.append(
            {
                "source_index": source_index,
                "candidate_index": int(index),
                "source_xy": [round(float(source_point[0]), 3), round(float(source_point[1]), 3)],
                "candidate_xy": [round(float(candidate_point[0]), 3), round(float(candidate_point[1]), 3)],
                "gap_px": round(float(gaps[int(index)]), 3),
            }
        )
    return records


def _explicit_edge_candidates(
    payload: dict[str, Any],
    contour: np.ndarray,
    config: MatchingConfig,
) -> list[EdgeCandidate]:
    candidates: list[EdgeCandidate] = []
    field_names = (
        "break_edge_candidates",
        "edge_candidates",
        "break_edges",
        "candidate_edges",
        "edge_segments",
    )
    for field_name in field_names:
        raw_items = payload.get(field_name)
        if not raw_items:
            continue
        if isinstance(raw_items, dict):
            iterable = [
                {"id": key, "points": value}
                for key, value in raw_items.items()
            ]
        else:
            iterable = list(raw_items)
        for index, item in enumerate(iterable, start=1):
            if not isinstance(item, dict):
                item = {"points": item}
            points = _points_from_candidate_item(item, contour)
            points = _coerce_points(points)
            if len(points) < 2:
                continue
            length = polyline_length(points, closed=bool(item.get("closed", False)))
            if length < config.min_candidate_length_px:
                continue
            edge_id = str(
                item.get("id")
                or item.get("candidate_id")
                or item.get("edge_id")
                or f"{field_name}_{index:03d}"
            )
            candidates.append(
                EdgeCandidate(
                    edge_id=edge_id,
                    points=points,
                    source=field_name,
                    length_px=length,
                    keypoints=detect_edge_keypoints(points, config, closed=bool(item.get("closed", False))),
                )
            )
    return candidates


def _points_from_candidate_item(item: dict[str, Any], contour: np.ndarray) -> Any:
    for key in ("points", "edge_points", "contour_points", "polyline", "coordinates"):
        if key in item:
            return item[key]
    if "start_index" in item and "end_index" in item and len(contour) > 0:
        return _cyclic_segment(
            contour,
            int(item["start_index"]) % len(contour),
            int(item["end_index"]) % len(contour),
        )
    return []


def _derive_edge_candidates_from_outer_contour(
    contour: np.ndarray,
    config: MatchingConfig,
) -> list[EdgeCandidate]:
    contour = _coerce_points(contour)
    if len(contour) < 4:
        return []
    perimeter = polyline_length(contour, closed=True)
    if perimeter < config.min_candidate_length_px:
        return []

    contour_for_cv = contour.astype(np.float32).reshape(-1, 1, 2)
    approx = None
    for ratio in (0.006, 0.01, 0.016, 0.024, 0.035, 0.05, 0.075):
        current = cv2.approxPolyDP(contour_for_cv, epsilon=max(1.0, ratio * perimeter), closed=True)
        if 3 <= len(current) <= config.max_edge_candidates_per_fragment:
            approx = current
            break
        approx = current

    if approx is None or len(approx) < 3:
        return []

    if len(approx) > config.max_edge_candidates_per_fragment:
        indices = np.linspace(
            0,
            len(contour),
            config.max_edge_candidates_per_fragment,
            endpoint=False,
            dtype=int,
        ).tolist()
    else:
        indices = []
        for vertex in approx.reshape(-1, 2):
            distances = np.sum((contour - vertex) ** 2, axis=1)
            indices.append(int(np.argmin(distances)))

    indices = sorted(set(index % len(contour) for index in indices))
    if len(indices) < 3:
        return []

    candidates: list[EdgeCandidate] = []
    for order, start in enumerate(indices, start=1):
        end = indices[order % len(indices)]
        segment = _cyclic_segment(contour, start, end)
        length = polyline_length(segment)
        if length < config.min_candidate_length_px:
            continue
        candidates.append(
            EdgeCandidate(
                edge_id=f"outer_arc_{order:03d}",
                points=segment,
                source="outer_contour_curvature_split",
                length_px=length,
                keypoints=detect_edge_keypoints(segment, config, closed=False),
            )
        )
    return candidates


def _cyclic_segment(points: np.ndarray, start: int, end: int) -> np.ndarray:
    points = _coerce_points(points)
    if len(points) == 0:
        return points
    start %= len(points)
    end %= len(points)
    if end >= start:
        return points[start : end + 1]
    return np.vstack([points[start:], points[: end + 1]])


def _contour_from_mask(mask: np.ndarray) -> np.ndarray:
    contours = external_contours(mask)
    contour = select_main_contour(contours)
    if contour is None:
        return np.zeros((0, 2), dtype=np.float32)
    return _coerce_points(contour_points(contour))


def _sample_mask_points(mask: np.ndarray, max_points: int) -> np.ndarray:
    ys, xs = np.nonzero(mask > 0)
    if len(xs) == 0:
        return np.zeros((0, 2), dtype=np.float32)
    points = np.column_stack([xs, ys]).astype(np.float32)
    if len(points) <= max_points:
        return points
    indices = np.linspace(0, len(points) - 1, max_points, dtype=np.int32)
    return points[indices]


def _edge_descriptor(
    fragment: FragmentProfile,
    edge: EdgeCandidate,
    config: MatchingConfig,
) -> EdgeDescriptor:
    cached_for_fragment = fragment.edge_descriptors.get(edge.edge_id)
    if cached_for_fragment is not None:
        return cached_for_fragment

    cache_key = _edge_descriptor_cache_key(fragment, edge, config)
    cached = _EDGE_DESCRIPTOR_CACHE.get(cache_key)
    if cached is not None:
        fragment.edge_descriptors[edge.edge_id] = cached
        return cached

    sample_count = max(12, int(config.resample_points))
    samples = resample_polyline(edge.points, sample_count)
    reversed_samples = resample_polyline(edge.points[::-1], sample_count)
    normals = _oriented_edge_normals(fragment.mask, samples)
    reversed_normals = _oriented_edge_normals(fragment.mask, reversed_samples)
    curvature = _turning_angle_profile(samples)
    reversed_curvature = _turning_angle_profile(reversed_samples)
    bbox_xyxy, bbox_width, bbox_height, bbox_diagonal = _bbox_from_points(edge.points)
    chord_length = float(np.linalg.norm(edge.points[-1] - edge.points[0])) if len(edge.points) >= 2 else 0.0
    chord_ratio = chord_length / max(float(edge.length_px), 1.0)
    color_mean_lab, texture_std_lab = _edge_color_texture(fragment, edge, config)

    descriptor = EdgeDescriptor(
        fragment_id=fragment.fragment_id,
        edge_id=edge.edge_id,
        length_px=float(edge.length_px),
        samples=samples,
        reversed_samples=reversed_samples,
        normals=normals,
        reversed_normals=reversed_normals,
        curvature=curvature,
        reversed_curvature=reversed_curvature,
        bbox_xyxy=bbox_xyxy,
        bbox_width_px=bbox_width,
        bbox_height_px=bbox_height,
        bbox_diagonal_px=bbox_diagonal,
        chord_length_px=chord_length,
        chord_ratio=float(np.clip(chord_ratio, 0.0, 1.0)),
        curvature_mean_abs=float(np.mean(np.abs(curvature))) if len(curvature) else 0.0,
        color_mean_lab=color_mean_lab,
        texture_std_lab=texture_std_lab,
    )
    _EDGE_DESCRIPTOR_CACHE[cache_key] = descriptor
    fragment.edge_descriptors[edge.edge_id] = descriptor
    return descriptor


def _edge_descriptor_cache_key(
    fragment: FragmentProfile,
    edge: EdgeCandidate,
    config: MatchingConfig,
) -> tuple[Any, ...]:
    return (
        _path_stamp(fragment.contour_path),
        _path_stamp(fragment.mask_path),
        _path_stamp(fragment.image_path),
        fragment.fragment_id,
        edge.edge_id,
        len(edge.points),
        round(float(edge.length_px), 3),
        max(12, int(config.resample_points)),
        int(config.texture_sample_radius_px),
    )


def _path_stamp(path: Path | None) -> tuple[str, int, int]:
    if path is None:
        return ("", 0, 0)
    try:
        resolved = path.resolve()
        stat = resolved.stat()
        return (str(resolved), int(stat.st_mtime_ns), int(stat.st_size))
    except OSError:
        return (str(path), 0, 0)


def _fragment_color_texture(fragment: FragmentProfile) -> tuple[tuple[float, float, float] | None, tuple[float, float, float] | None]:
    lab_image = _fragment_lab_image(fragment)
    if lab_image is None:
        return None, None
    mask = fragment.mask > 0
    if not np.any(mask):
        return None, None
    pixels = lab_image[mask].astype(np.float32)
    pixels = _bounded_pixel_sample(pixels, 20000)
    return _lab_mean_std(pixels)


def _edge_color_texture(
    fragment: FragmentProfile,
    edge: EdgeCandidate,
    config: MatchingConfig,
) -> tuple[tuple[float, float, float] | None, tuple[float, float, float] | None]:
    cached_color_texture = _cached_fragment_color_texture(fragment)
    if cached_color_texture is not None:
        return cached_color_texture

    lab_image = _fragment_lab_image(fragment)
    if lab_image is None or len(edge.points) < 2:
        return None, None

    edge_mask = np.zeros(fragment.mask.shape[:2], dtype=np.uint8)
    points = np.rint(edge.points).astype(np.int32).reshape(-1, 1, 2)
    thickness = max(2, int(config.texture_sample_radius_px) * 2 + 1)
    cv2.polylines(edge_mask, [points], False, 255, thickness, cv2.LINE_AA)
    valid = (edge_mask > 0) & (fragment.mask > 0)
    if not np.any(valid):
        valid = edge_mask > 0
    if not np.any(valid):
        return None, None
    pixels = lab_image[valid].astype(np.float32)
    pixels = _bounded_pixel_sample(pixels, 8000)
    return _lab_mean_std(pixels)


def _bounded_pixel_sample(pixels: np.ndarray, max_pixels: int) -> np.ndarray:
    if len(pixels) <= max_pixels:
        return pixels
    indices = np.linspace(0, len(pixels) - 1, max_pixels, dtype=np.int32)
    return pixels[indices]


def _lab_mean_std(pixels: np.ndarray) -> tuple[tuple[float, float, float], tuple[float, float, float]]:
    mean = pixels.mean(axis=0)
    std = pixels.std(axis=0)
    return (
        (float(mean[0]), float(mean[1]), float(mean[2])),
        (float(std[0]), float(std[1]), float(std[2])),
    )


def _mask_bbox(mask: np.ndarray) -> tuple[tuple[float, float, float, float], float, float, float]:
    ys, xs = np.nonzero(mask > 0)
    if len(xs) == 0:
        return (0.0, 0.0, 0.0, 0.0), 0.0, 0.0, 0.0
    points = np.column_stack([xs, ys]).astype(np.float32)
    return _bbox_from_points(points)


def _bbox_from_points(points: np.ndarray) -> tuple[tuple[float, float, float, float], float, float, float]:
    points = _coerce_points(points)
    if len(points) == 0:
        return (0.0, 0.0, 0.0, 0.0), 0.0, 0.0, 0.0
    min_xy = points.min(axis=0)
    max_xy = points.max(axis=0)
    width = float(max_xy[0] - min_xy[0] + 1.0)
    height = float(max_xy[1] - min_xy[1] + 1.0)
    diagonal = float(np.hypot(width, height))
    return (
        (float(min_xy[0]), float(min_xy[1]), float(max_xy[0]), float(max_xy[1])),
        width,
        height,
        diagonal,
    )


def _fragment_size_score(fragment_a: FragmentProfile, fragment_b: FragmentProfile) -> float:
    area_score = _ratio_score(float(fragment_a.mask_area_px), float(fragment_b.mask_area_px))
    diagonal_score = _ratio_score(fragment_a.bbox_diagonal_px, fragment_b.bbox_diagonal_px)
    return float(np.clip(0.58 * area_score + 0.42 * diagonal_score, 0.0, 1.0))


def _fragment_bbox_score(fragment_a: FragmentProfile, fragment_b: FragmentProfile) -> float:
    return _extent_score(
        fragment_a.bbox_width_px,
        fragment_a.bbox_height_px,
        fragment_b.bbox_width_px,
        fragment_b.bbox_height_px,
    )


def _feature_vector_similarity_score(fragment_a: FragmentProfile, fragment_b: FragmentProfile) -> float | None:
    if fragment_a.feature_vector is None or fragment_b.feature_vector is None:
        return None
    vector_a = np.asarray(fragment_a.feature_vector, dtype=np.float32)
    vector_b = np.asarray(fragment_b.feature_vector, dtype=np.float32)
    if len(vector_a) == 0 or vector_a.shape != vector_b.shape:
        return None
    vector_a = np.nan_to_num(vector_a, nan=0.0, posinf=0.0, neginf=0.0)
    vector_b = np.nan_to_num(vector_b, nan=0.0, posinf=0.0, neginf=0.0)
    distance = float(np.linalg.norm(vector_a - vector_b) / np.sqrt(max(len(vector_a), 1)))
    return float(np.clip(np.exp(-distance / 0.55), 0.0, 1.0))


def _candidate_edge_count_score(candidate_edge_pair_count: int, config: MatchingConfig) -> float:
    if candidate_edge_pair_count <= 0:
        return 0.0
    target = max(1, int(config.max_candidate_edge_pairs_per_pair))
    return float(np.clip(np.sqrt(target / max(candidate_edge_pair_count, 1)), 0.0, 1.0))


def _ratio_score(value_a: float, value_b: float) -> float:
    value_a = abs(float(value_a))
    value_b = abs(float(value_b))
    larger = max(value_a, value_b)
    if larger <= 1e-6:
        return 1.0
    return float(np.clip(min(value_a, value_b) / larger, 0.0, 1.0))


def _extent_score(width_a: float, height_a: float, width_b: float, height_b: float) -> float:
    extents_a = sorted((abs(float(width_a)), abs(float(height_a))), reverse=True)
    extents_b = sorted((abs(float(width_b)), abs(float(height_b))), reverse=True)
    return float(
        np.clip(
            0.55 * _ratio_score(extents_a[0], extents_b[0])
            + 0.45 * _ratio_score(extents_a[1], extents_b[1]),
            0.0,
            1.0,
        )
    )


def _color_texture_similarity(
    mean_a: tuple[float, float, float] | None,
    mean_b: tuple[float, float, float] | None,
    std_a: tuple[float, float, float] | None,
    std_b: tuple[float, float, float] | None,
) -> float:
    if mean_a is None or mean_b is None:
        color_score = 0.72
    else:
        color_delta = float(np.linalg.norm(np.asarray(mean_a, dtype=np.float32) - np.asarray(mean_b, dtype=np.float32)))
        color_score = float(np.exp(-color_delta / 58.0))

    if std_a is None or std_b is None:
        texture_score = 0.72
    else:
        texture_delta = float(np.linalg.norm(np.asarray(std_a, dtype=np.float32) - np.asarray(std_b, dtype=np.float32)))
        texture_score = float(np.exp(-texture_delta / 34.0))

    return float(np.clip(0.72 * color_score + 0.28 * texture_score, 0.0, 1.0))


def _coerce_points(points: Any) -> np.ndarray:
    array = np.asarray(points, dtype=np.float32)
    if array.size == 0:
        return np.zeros((0, 2), dtype=np.float32)
    array = array.reshape(-1, 2)
    finite = np.isfinite(array).all(axis=1)
    array = array[finite]
    if len(array) < 2:
        return array.astype(np.float32)
    keep = np.concatenate([[True], np.linalg.norm(np.diff(array, axis=0), axis=1) > 1e-6])
    return array[keep].astype(np.float32)


def _normalize_degrees(angle: float) -> float:
    return ((angle + 180.0) % 360.0) - 180.0


def _resolve_existing_path(
    value: str | Path | None,
    project_root: Path,
    output_root: Path,
    required: bool = True,
) -> Path | None:
    if value is None:
        return None
    path = Path(value)
    if path.is_absolute():
        return path
    candidates = [
        project_root / path,
        output_root / path,
        output_root.parent / path,
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate.resolve()
    return candidates[0].resolve() if required else None


def _fragment_image(fragment: FragmentProfile, fallback_color: tuple[int, int, int]) -> np.ndarray:
    if fragment.image_path is not None and fragment.image_path.exists():
        image = read_image(fragment.image_path)
        if image.shape[:2] != fragment.mask.shape[:2]:
            image = cv2.resize(
                image,
                (fragment.mask.shape[1], fragment.mask.shape[0]),
                interpolation=cv2.INTER_AREA,
            )
        return image
    image = np.full((*fragment.mask.shape[:2], 3), 245, dtype=np.uint8)
    image[fragment.mask > 0] = fallback_color
    return image


def _canvas_affine(
    angle_degrees: float,
    translation: np.ndarray,
    min_xy: np.ndarray,
    scale: float,
    caption_height: int,
) -> np.ndarray:
    angle = np.radians(angle_degrees)
    cos_value = float(np.cos(angle))
    sin_value = float(np.sin(angle))
    return np.array(
        [
            [scale * cos_value, scale * -sin_value, scale * (translation[0] - min_xy[0])],
            [scale * sin_value, scale * cos_value, caption_height + scale * (translation[1] - min_xy[1])],
        ],
        dtype=np.float32,
    )


def _world_to_canvas(
    points: np.ndarray,
    min_xy: np.ndarray,
    scale: float,
    caption_height: int,
) -> np.ndarray:
    return ((points - min_xy.reshape(1, 2)) * scale) + np.array([0.0, caption_height], dtype=np.float32)


def _composite_fragment(
    canvas: np.ndarray,
    warped_image: np.ndarray,
    warped_mask: np.ndarray,
    tint_bgr: tuple[int, int, int],
    alpha: float,
) -> None:
    mask = warped_mask > 0
    if not np.any(mask):
        return
    tinted = warped_image.copy()
    tint = np.array(tint_bgr, dtype=np.float32)
    tinted[mask] = (0.78 * tinted[mask].astype(np.float32) + 0.22 * tint).astype(np.uint8)
    canvas[mask] = (
        (1.0 - alpha) * canvas[mask].astype(np.float32) + alpha * tinted[mask].astype(np.float32)
    ).astype(np.uint8)


def _draw_header(canvas: np.ndarray, match: MatchResult) -> None:
    cv2.rectangle(canvas, (0, 0), (canvas.shape[1], MATCH_HEADER_HEIGHT), (250, 250, 250), cv2.FILLED)
    cv2.line(canvas, (0, MATCH_HEADER_HEIGHT - 1), (canvas.shape[1], MATCH_HEADER_HEIGHT - 1), (205, 205, 205), 1)
    texture_text = (
        "n/a"
        if match.texture_color_similarity_score is None
        else f"{match.texture_color_similarity_score:.3f}"
    )
    lines = [
        f"A: {match.fragment_a.fragment_id}    B: {match.fragment_b.fragment_id}",
        (
            f"B transform: rotation={match.rotation_angle_degrees:+.2f} deg, "
            f"offset=({match.translation_xy[0]:+.1f}, {match.translation_xy[1]:+.1f}) px, "
            f"pair-rank={match.rank_for_fragment_pair}"
        ),
        (
            f"score={match.match_score:.3f}  status={match.status}  "
            f"primary={str(match.is_primary_candidate).lower()}  decision={match.expert_decision}"
        ),
        (
            f"contact={match.contact_length_ratio:.3f}  balance={match.edge_length_balance:.3f}  "
            f"joined={match.joined_edge_length_px:.1f}px  "
            f"gap mean/max/std={match.edge_gap_mean_px:.1f}/{match.edge_gap_max_px:.1f}/{match.edge_gap_std_px:.1f}px"
        ),
        (
            f"normals={match.normal_opposition_score:.3f}  curvature={match.curvature_similarity_score:.3f}  "
            f"endpoints={match.endpoint_alignment_score:.3f}  overlap-penalty={match.mask_overlap_penalty:.3f}  "
            f"texture={texture_text}"
        ),
        (
            f"edges: {match.edge_a.edge_id} vs {match.edge_b.edge_id}  "
            "cyan=A edge, magenta=moved B edge, yellow=predicted join, gray=gap samples"
        ),
    ]
    y = 25
    for line in lines:
        _put_text(canvas, line, (18, y), 0.52, (25, 25, 25), 1)
        y += 28


def _alignment_geometry_for_match(
    match: MatchResult,
    config: MatchingConfig,
) -> tuple[np.ndarray, np.ndarray, dict[str, Any]]:
    sample_count = max(12, config.resample_points)
    samples_a = resample_polyline(match.edge_a.points, sample_count)
    edge_b_points = match.edge_b.points[::-1] if match.reversed_b_edge else match.edge_b.points
    samples_b = resample_polyline(edge_b_points, sample_count)
    translation = np.array(match.translation_xy, dtype=np.float32)
    tolerance = max(config.distance_tolerance_px, 1.0)
    geometry = _edge_distance_geometry(samples_a, samples_b, match.rotation_angle_degrees, translation, tolerance)
    return samples_a, samples_b, geometry


def _draw_gap_samples(
    canvas: np.ndarray,
    samples_a: np.ndarray,
    geometry: dict[str, Any],
    min_xy: np.ndarray,
    scale: float,
    caption_height: int,
    config: MatchingConfig,
) -> None:
    transformed_b = geometry["transformed_b"]
    nearest_a = geometry["nearest_a_for_b"]
    gaps = geometry["b_to_a"]
    tolerance = max(config.distance_tolerance_px, 1.0)
    indices = np.flatnonzero(gaps <= tolerance * 2.5)
    if len(indices) == 0:
        indices = np.argsort(gaps)[: min(len(gaps), 14)]
    if len(indices) > 30:
        indices = indices[np.linspace(0, len(indices) - 1, 30, dtype=np.int32)]

    for index in indices:
        point_a = samples_a[int(nearest_a[index])]
        point_b = transformed_b[int(index)]
        canvas_points = _world_to_canvas(np.vstack([point_a, point_b]), min_xy, scale, caption_height)
        start = tuple(np.rint(canvas_points[0]).astype(int))
        end = tuple(np.rint(canvas_points[1]).astype(int))
        color = (85, 85, 85) if gaps[index] <= tolerance else (45, 135, 245)
        cv2.line(canvas, start, end, color, 1, cv2.LINE_AA)
        cv2.circle(canvas, start, 3, (255, 255, 0), cv2.FILLED, cv2.LINE_AA)
        cv2.circle(canvas, end, 3, (255, 0, 255), cv2.FILLED, cv2.LINE_AA)


def _draw_predicted_join(
    canvas: np.ndarray,
    samples_a: np.ndarray,
    geometry: dict[str, Any],
    min_xy: np.ndarray,
    scale: float,
    caption_height: int,
) -> None:
    contact_indices = np.flatnonzero(geometry["b_contact"])
    if len(contact_indices) < 2:
        return
    transformed_b = geometry["transformed_b"]
    nearest_a = geometry["nearest_a_for_b"]
    midpoints = 0.5 * (samples_a[nearest_a[contact_indices]] + transformed_b[contact_indices])
    canvas_midpoints = _world_to_canvas(midpoints, min_xy, scale, caption_height)
    points = np.rint(canvas_midpoints).astype(np.int32)
    cv2.polylines(canvas, [points], False, (0, 0, 0), 5, cv2.LINE_AA)
    cv2.polylines(canvas, [points], False, (0, 225, 255), 3, cv2.LINE_AA)
    for point in points[:: max(1, len(points) // 10)]:
        cv2.circle(canvas, tuple(point), 4, (0, 225, 255), cv2.FILLED, cv2.LINE_AA)


def _append_zoom_panel(
    canvas: np.ndarray,
    samples_a: np.ndarray,
    geometry: dict[str, Any],
    min_xy: np.ndarray,
    scale: float,
    caption_height: int,
    config: MatchingConfig,
) -> np.ndarray:
    transformed_b = geometry["transformed_b"]
    contact_indices = np.flatnonzero(geometry["b_contact"])
    if len(contact_indices) > 0:
        nearest_a = geometry["nearest_a_for_b"][contact_indices]
        focus_points = np.vstack([samples_a[nearest_a], transformed_b[contact_indices]])
    else:
        focus_points = np.vstack([samples_a, transformed_b])

    focus_canvas = _world_to_canvas(focus_points, min_xy, scale, caption_height)
    pad = max(36, int(round(55 * scale)))
    min_focus = np.floor(focus_canvas.min(axis=0)).astype(int) - pad
    max_focus = np.ceil(focus_canvas.max(axis=0)).astype(int) + pad
    x0 = int(np.clip(min_focus[0], 0, canvas.shape[1] - 1))
    x1 = int(np.clip(max_focus[0], x0 + 1, canvas.shape[1]))
    y0 = int(np.clip(min_focus[1], caption_height, canvas.shape[0] - 1))
    y1 = int(np.clip(max_focus[1], y0 + 1, canvas.shape[0]))
    crop = canvas[y0:y1, x0:x1]
    if crop.size == 0:
        return canvas

    panel_width = min(640, max(420, int(config.overlay_max_side * 0.35)))
    panel = np.full((canvas.shape[0], panel_width, 3), 248, dtype=np.uint8)
    cv2.rectangle(panel, (0, 0), (panel_width, caption_height), (250, 250, 250), cv2.FILLED)
    cv2.line(panel, (0, caption_height - 1), (panel_width, caption_height - 1), (205, 205, 205), 1)
    _put_text(panel, "Zoomed join", (18, 32), 0.62, (25, 25, 25), 1)
    _put_text(panel, "gap samples and predicted join", (18, 62), 0.48, (70, 70, 70), 1)

    body_height = max(1, panel.shape[0] - caption_height)
    max_width = panel_width - 24
    max_height = body_height - 24
    resize_scale = min(max_width / max(crop.shape[1], 1), max_height / max(crop.shape[0], 1))
    resize_scale = max(resize_scale, 0.01)
    resized_size = (
        max(1, int(round(crop.shape[1] * resize_scale))),
        max(1, int(round(crop.shape[0] * resize_scale))),
    )
    interpolation = cv2.INTER_CUBIC if resize_scale >= 1.0 else cv2.INTER_AREA
    zoom = cv2.resize(crop, resized_size, interpolation=interpolation)
    x = (panel_width - zoom.shape[1]) // 2
    y = caption_height + (body_height - zoom.shape[0]) // 2
    panel[y : y + zoom.shape[0], x : x + zoom.shape[1]] = zoom
    cv2.rectangle(panel, (x, y), (x + zoom.shape[1] - 1, y + zoom.shape[0] - 1), (95, 95, 95), 1)

    separator = np.full((canvas.shape[0], 12, 3), 235, dtype=np.uint8)
    return np.hstack([canvas, separator, panel])


def _draw_keypoints(
    canvas: np.ndarray,
    keypoints: list[dict[str, Any]],
    min_xy: np.ndarray,
    scale: float,
    caption_height: int,
    color: tuple[int, int, int],
) -> None:
    for keypoint in keypoints:
        point = np.array([[keypoint["x"], keypoint["y"]]], dtype=np.float32)
        canvas_point = _world_to_canvas(point, min_xy, scale, caption_height)[0]
        cv2.circle(canvas, tuple(np.rint(canvas_point).astype(int)), 4, (0, 0, 0), cv2.FILLED)
        cv2.circle(canvas, tuple(np.rint(canvas_point).astype(int)), 3, color, cv2.FILLED)


def _label_fragment(
    canvas: np.ndarray,
    mask: np.ndarray,
    label: str,
    color: tuple[int, int, int],
) -> None:
    ys, xs = np.nonzero(mask > 0)
    if len(xs) == 0:
        return
    point = (int(np.mean(xs)), int(np.mean(ys)))
    _put_text(canvas, label[:48], point, 0.72, color, 2)


def _put_text(
    image: np.ndarray,
    text: str,
    origin: tuple[int, int],
    font_scale: float,
    color: tuple[int, int, int],
    thickness: int,
) -> None:
    cv2.putText(
        image,
        text,
        origin,
        cv2.FONT_HERSHEY_SIMPLEX,
        font_scale,
        (255, 255, 255),
        thickness + 3,
        cv2.LINE_AA,
    )
    cv2.putText(
        image,
        text,
        origin,
        cv2.FONT_HERSHEY_SIMPLEX,
        font_scale,
        color,
        thickness,
        cv2.LINE_AA,
    )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Match segmented ceramic fragment break edges and write JSON/overlay outputs."
    )
    parser.add_argument(
        "--outputs",
        type=Path,
        default=Path("outputs"),
        help="Existing segmentation output root with masks, contours, and optional metadata.",
    )
    parser.add_argument(
        "--matches-output",
        type=Path,
        default=None,
        help="Folder for match JSON and overlays. Defaults to <outputs>/matches.",
    )
    parser.add_argument(
        "--max-fragments",
        type=int,
        default=None,
        help="Load only the first N fragments for a quick run.",
    )
    parser.add_argument(
        "--max-pairs",
        type=int,
        default=None,
        help="Run full alignment for only the first N prefiltered fragment pairs.",
    )
    parser.add_argument(
        "--top-k-per-fragment",
        type=int,
        default=MatchingConfig.top_k_per_fragment,
        help="Keep only each fragment's top-K prefiltered partner pairs. Use 0 to disable.",
    )
    parser.add_argument(
        "--min-prefilter-score",
        type=float,
        default=MatchingConfig.min_prefilter_score,
        help="Minimum cheap prefilter score required before full edge alignment.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=MatchingConfig.workers,
        help="Number of worker threads used for expensive pair alignment.",
    )
    parser.add_argument(
        "--resume",
        action="store_true",
        help="Resume from <matches-output>/fragment_matches.partial.json when present.",
    )
    parser.add_argument(
        "--features-cache",
        type=Path,
        default=None,
        help="Optional path to outputs/features/fragment_features.json for cached fragment vectors.",
    )
    parser.add_argument(
        "--top-matches",
        type=int,
        default=MatchingConfig.top_matches,
        help="Number of best matches to keep in JSON.",
    )
    parser.add_argument(
        "--min-score",
        type=float,
        default=MatchingConfig.min_output_score,
        help="Minimum match score written to outputs.",
    )
    parser.add_argument(
        "--distance-tolerance",
        type=float,
        default=MatchingConfig.distance_tolerance_px,
        help="Pixel distance considered an edge contact during scoring.",
    )
    parser.add_argument(
        "--strong-min-score",
        type=float,
        default=MatchingConfig.strong_match_min_score,
        help="Minimum final-review score for a strong candidate.",
    )
    parser.add_argument(
        "--strong-min-contact-ratio",
        type=float,
        default=MatchingConfig.strong_match_min_contact_length_ratio,
        help="Minimum final-review contact length ratio for a strong candidate.",
    )
    parser.add_argument(
        "--strong-min-joined-edge-length",
        type=float,
        default=MatchingConfig.strong_match_min_joined_edge_length_px,
        help="Minimum joined edge length in pixels for a strong candidate.",
    )
    parser.add_argument(
        "--strong-max-gap-mean",
        type=float,
        default=MatchingConfig.strong_match_max_edge_gap_mean_px,
        help="Maximum mean edge gap in pixels for a strong candidate.",
    )
    parser.add_argument(
        "--strong-max-gap-max",
        type=float,
        default=MatchingConfig.strong_match_max_edge_gap_max_px,
        help="Maximum single edge gap in pixels for a strong candidate.",
    )
    parser.add_argument(
        "--strong-max-overlap-penalty",
        type=float,
        default=MatchingConfig.strong_match_max_mask_overlap_penalty,
        help="Maximum mask-overlap penalty for a strong candidate.",
    )
    parser.add_argument(
        "--final-top-k-per-fragment",
        type=int,
        default=MatchingConfig.final_top_k_per_fragment,
        help="Primary final-review matches kept per fragment. Use 0 to disable.",
    )
    parser.add_argument(
        "--max-edge-candidates",
        type=int,
        default=MatchingConfig.max_edge_candidates_per_fragment,
        help="Maximum break-edge candidates considered per fragment.",
    )
    parser.add_argument(
        "--no-overlays",
        action="store_true",
        help="Write JSON only and skip visual overlay images.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    project_root = Path(__file__).resolve().parents[2]
    output_root = args.outputs.resolve()
    if not output_root.exists():
        print(f"Segmentation output root does not exist: {output_root}", file=sys.stderr)
        return 2

    config = MatchingConfig(
        max_edge_candidates_per_fragment=args.max_edge_candidates,
        distance_tolerance_px=args.distance_tolerance,
        top_k_per_fragment=None if args.top_k_per_fragment <= 0 else args.top_k_per_fragment,
        min_prefilter_score=args.min_prefilter_score,
        workers=max(1, args.workers),
        min_output_score=args.min_score,
        top_matches=args.top_matches,
        top_overlays=args.top_matches,
        strong_match_min_score=args.strong_min_score,
        strong_match_min_contact_length_ratio=args.strong_min_contact_ratio,
        strong_match_min_joined_edge_length_px=args.strong_min_joined_edge_length,
        strong_match_max_edge_gap_mean_px=args.strong_max_gap_mean,
        strong_match_max_edge_gap_max_px=args.strong_max_gap_max,
        strong_match_max_mask_overlap_penalty=args.strong_max_overlap_penalty,
        final_top_k_per_fragment=(
            None if args.final_top_k_per_fragment <= 0 else args.final_top_k_per_fragment
        ),
        save_overlays=not args.no_overlays,
    )
    matches_output = args.matches_output.resolve() if args.matches_output else output_root / "matches"
    json_path, payload = match_output_root(
        output_root=output_root,
        matches_output_dir=matches_output,
        config=config,
        project_root=project_root,
        limit=args.max_fragments,
        max_pairs=args.max_pairs,
        resume=args.resume,
        features_path=args.features_cache.resolve() if args.features_cache else None,
    )

    print(f"Input outputs:  {output_root}")
    print(f"Match JSON:     {json_path}")
    print(f"Fragments:      {payload['fragment_count']}")
    print(f"Pairs checked:  {payload['pair_count']}")
    print(f"Matches kept:   {payload['match_count']}")
    if payload["matches"]:
        best = payload["matches"][0]
        print(
            "Best match:     "
            f"{best['fragment_a_id']} <-> {best['fragment_b_id']} "
            f"score={best['match_score']:.3f} status={best['status']}"
        )
    return 0 if payload["match_count"] > 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
