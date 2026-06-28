"""Fragment-level diagnostic analysis for RePAIR 2D benchmark outputs.

This is an offline thesis-analysis helper. It does not affect the live
application. The analysis treats GT adjacency as the only correctness signal and
uses texture/color similarity only as a diagnostic ranking for visual evidence.
"""

from __future__ import annotations

import argparse
import csv
from datetime import datetime, timezone
import json
from pathlib import Path
import statistics
import sys
from typing import Any

import cv2
import numpy as np

PROJECT_ROOT = Path(__file__).resolve().parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from run_repair_2d_probe import (  # noqa: E402
    cross_validated_calibration_scores,
    format_float,
    load_calibration_items,
    pair_key,
)
from archaeofix_segmentation.io_utils import read_image, read_mask, write_image  # noqa: E402


DEFAULT_BENCHMARK_ROOT = PROJECT_ROOT / "outputs" / "repair_2d_benchmark" / "full"
DEFAULT_EXAMPLES_ROOT = PROJECT_ROOT / "outputs" / "thesis_fragment_examples"
TOP_KS = [1, 5, 10, 20]
VISUAL_MISLEADING_THRESHOLD = 0.80


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Create RePAIR 2D fragment-level GT/ranking/visual diagnostic tables."
    )
    parser.add_argument(
        "--benchmark-root",
        type=Path,
        default=DEFAULT_BENCHMARK_ROOT,
        help="Existing RePAIR benchmark output root.",
    )
    parser.add_argument(
        "--examples-root",
        type=Path,
        default=DEFAULT_EXAMPLES_ROOT,
        help="Output folder for thesis fragment example images.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    benchmark_root = args.benchmark_root.resolve()
    examples_root = args.examples_root.resolve()
    if not benchmark_root.exists():
        print(f"Benchmark root not found: {benchmark_root}", file=sys.stderr)
        return 2
    examples_root.mkdir(parents=True, exist_ok=True)

    items = load_calibration_items(benchmark_root)
    if not items:
        print(f"No calibration items found under: {benchmark_root}", file=sys.stderr)
        return 2
    calibrated_items = cross_validated_calibration_scores(items)
    match_lookup = load_match_lookup(benchmark_root)
    puzzle_fragments = load_puzzle_fragments(benchmark_root)
    gt_neighbors = load_gt_neighbors(benchmark_root, puzzle_fragments)
    candidate_rows = build_candidate_rows(calibrated_items, match_lookup, gt_neighbors)

    fragment_rows = build_fragment_gt_rows(puzzle_fragments, gt_neighbors)
    ranking_rows, ranking_by_fragment = build_top_rows(candidate_rows, "calibrated_score", "ranking")
    visual_rows, visual_by_fragment = build_top_rows(candidate_rows, "visual_similarity_score", "visual")
    summary_rows = build_summary_rows(puzzle_fragments, gt_neighbors, ranking_by_fragment, visual_by_fragment)
    example_rows = write_examples(
        benchmark_root=benchmark_root,
        examples_root=examples_root,
        ranking_by_fragment=ranking_by_fragment,
        visual_by_fragment=visual_by_fragment,
    )
    edge_pattern_rows = write_edge_pattern_examples(
        benchmark_root=benchmark_root,
        examples_root=examples_root / "edge_pattern_matches",
        ranking_by_fragment=ranking_by_fragment,
    )

    write_csv(benchmark_root / "repair_per_fragment_gt_neighbors.csv", fragment_rows)
    write_csv(benchmark_root / "repair_per_fragment_top10_ranking.csv", ranking_rows)
    write_csv(benchmark_root / "repair_per_fragment_visual_similarity.csv", visual_rows)
    write_csv(benchmark_root / "repair_fragment_level_summary.csv", summary_rows)
    write_csv(benchmark_root / "repair_fragment_edge_pattern_examples.csv", edge_pattern_rows)
    report_path = benchmark_root / "repair_fragment_visual_examples_report.md"
    write_report(report_path, benchmark_root, examples_root, summary_rows, example_rows, edge_pattern_rows)
    write_json(
        benchmark_root / "repair_fragment_level_summary.json",
        {
            "schema_version": "1.0",
            "task": "repair_fragment_level_diagnostic_analysis",
            "created_at_utc": datetime.now(timezone.utc).isoformat(),
            "benchmark_root": str(benchmark_root),
            "examples_root": str(examples_root),
            "summary": summary_rows,
            "examples": example_rows,
            "edge_pattern_examples": edge_pattern_rows,
            "note": (
                "Texture/color similarity is used only as an offline diagnostic signal. "
                "GT adjacency remains the correctness criterion."
            ),
        },
    )

    print(f"GT neighbors: {benchmark_root / 'repair_per_fragment_gt_neighbors.csv'}")
    print(f"Ranking top10: {benchmark_root / 'repair_per_fragment_top10_ranking.csv'}")
    print(f"Visual top10: {benchmark_root / 'repair_per_fragment_visual_similarity.csv'}")
    print(f"Summary: {benchmark_root / 'repair_fragment_level_summary.csv'}")
    print(f"Edge+pattern examples: {benchmark_root / 'repair_fragment_edge_pattern_examples.csv'}")
    print(f"Report: {report_path}")
    print(f"Examples: {examples_root}")
    return 0


def load_puzzle_fragments(benchmark_root: Path) -> dict[str, list[str]]:
    puzzle_fragments: dict[str, list[str]] = {}
    for puzzle_dir in iter_puzzle_dirs(benchmark_root):
        fragments = sorted(path.stem for path in (puzzle_dir / "images").glob("*.png"))
        if not fragments:
            fragments = sorted(
                path.name.replace("_metadata.json", "")
                for path in (puzzle_dir / "metadata").glob("*_metadata.json")
            )
        puzzle_fragments[puzzle_dir.name] = fragments
    return puzzle_fragments


def load_gt_neighbors(
    benchmark_root: Path,
    puzzle_fragments: dict[str, list[str]],
) -> dict[tuple[str, str], set[str]]:
    neighbors: dict[tuple[str, str], set[str]] = {
        (puzzle, fragment): set()
        for puzzle, fragments in puzzle_fragments.items()
        for fragment in fragments
    }
    for puzzle_dir in iter_puzzle_dirs(benchmark_root):
        path = puzzle_dir / "repair_2d_gt_adjacency.csv"
        if not path.exists():
            continue
        with path.open("r", newline="", encoding="utf-8") as handle:
            for row in csv.DictReader(handle):
                fragment_a = str(row.get("fragment_a_id", ""))
                fragment_b = str(row.get("fragment_b_id", ""))
                if not fragment_a or not fragment_b:
                    continue
                neighbors.setdefault((puzzle_dir.name, fragment_a), set()).add(fragment_b)
                neighbors.setdefault((puzzle_dir.name, fragment_b), set()).add(fragment_a)
    return neighbors


def load_match_lookup(benchmark_root: Path) -> dict[tuple[str, str], dict[str, Any]]:
    lookup: dict[tuple[str, str], dict[str, Any]] = {}
    for puzzle_dir in iter_puzzle_dirs(benchmark_root):
        matches_path = puzzle_dir / "matches" / "fragment_matches.json"
        if not matches_path.exists():
            continue
        payload = json.loads(matches_path.read_text(encoding="utf-8"))
        for match in payload.get("matches", []):
            key = pair_key(str(match.get("fragment_a_id")), str(match.get("fragment_b_id")))
            lookup[(puzzle_dir.name, key)] = match
    return lookup


def build_candidate_rows(
    calibrated_items: list[dict[str, Any]],
    match_lookup: dict[tuple[str, str], dict[str, Any]],
    gt_neighbors: dict[tuple[str, str], set[str]],
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for item in calibrated_items:
        puzzle = str(item["puzzle"])
        key = str(item["pair_key"])
        match = match_lookup.get((puzzle, key), {})
        fragment_a = str(item["fragment_a_id"])
        fragment_b = str(item["fragment_b_id"])
        for fragment, candidate in ((fragment_a, fragment_b), (fragment_b, fragment_a)):
            components = match.get("score_components", {}) or {}
            rows.append(
                {
                    "puzzle_id": puzzle,
                    "fragment_id": fragment,
                    "candidate_id": candidate,
                    "pair_key": key,
                    "match_id": str(match.get("match_id", "")),
                    "calibrated_score": float(item.get("calibrated_score", 0.0) or 0.0),
                    "match_score": float(match.get("match_score", item.get("base_score", 0.0)) or 0.0),
                    "texture_color_similarity_score": float(
                        match.get("texture_color_similarity_score", 0.0) or 0.0
                    ),
                    "visual_similarity_score": float(match.get("texture_color_similarity_score", 0.0) or 0.0),
                    "geometry_score": float(components.get("geometry_score", 0.0) or 0.0),
                    "contact_length_ratio": float(match.get("contact_length_ratio", 0.0) or 0.0),
                    "join_ratio": float(match.get("join_ratio", 0.0) or 0.0),
                    "edge_length_balance": float(match.get("edge_length_balance", 0.0) or 0.0),
                    "normal_opposition_score": float(match.get("normal_opposition_score", 0.0) or 0.0),
                    "curvature_similarity_score": float(match.get("curvature_similarity_score", 0.0) or 0.0),
                    "edge_gap_mean_px": float(match.get("edge_gap_mean_px", 0.0) or 0.0),
                    "mask_overlap_penalty": float(match.get("mask_overlap_penalty", 0.0) or 0.0),
                    "is_gt_adjacent": candidate in gt_neighbors.get((puzzle, fragment), set()),
                }
            )
    return rows


def build_fragment_gt_rows(
    puzzle_fragments: dict[str, list[str]],
    gt_neighbors: dict[tuple[str, str], set[str]],
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for puzzle in sorted(puzzle_fragments):
        for fragment in puzzle_fragments[puzzle]:
            neighbors = sorted(gt_neighbors.get((puzzle, fragment), set()))
            rows.append(
                {
                    "puzzle_id": puzzle,
                    "fragment_id": fragment,
                    "gt_neighbor_ids": ";".join(neighbors),
                    "gt_neighbor_count": len(neighbors),
                    "has_gt_neighbor": len(neighbors) > 0,
                }
            )
    return rows


def build_top_rows(
    candidate_rows: list[dict[str, Any]],
    score_key: str,
    mode: str,
) -> tuple[list[dict[str, Any]], dict[tuple[str, str], list[dict[str, Any]]]]:
    grouped: dict[tuple[str, str], list[dict[str, Any]]] = {}
    for row in candidate_rows:
        grouped.setdefault((row["puzzle_id"], row["fragment_id"]), []).append(row)
    output_rows: list[dict[str, Any]] = []
    ranked_by_fragment: dict[tuple[str, str], list[dict[str, Any]]] = {}
    for fragment_key, rows in grouped.items():
        ranked = sorted(
            rows,
            key=lambda row: (-float(row.get(score_key, 0.0) or 0.0), str(row["candidate_id"])),
        )
        ranked_by_fragment[fragment_key] = ranked
        for rank, row in enumerate(ranked[:10], start=1):
            output = {
                "puzzle_id": row["puzzle_id"],
                "fragment_id": row["fragment_id"],
                "candidate_id": row["candidate_id"],
                "rank": rank,
                "is_gt_adjacent": bool(row["is_gt_adjacent"]),
                "calibrated_score": round(float(row["calibrated_score"]), 6),
                "match_score": round(float(row["match_score"]), 6),
                "texture_color_similarity_score": round(float(row["texture_color_similarity_score"]), 6),
                "geometry_score": round(float(row["geometry_score"]), 6),
                "contact_length_ratio": round(float(row["contact_length_ratio"]), 6),
                "join_ratio": round(float(row["join_ratio"]), 6),
                "edge_gap_mean_px": round(float(row["edge_gap_mean_px"]), 6),
                "mask_overlap_penalty": round(float(row["mask_overlap_penalty"]), 6),
                "pair_key": row["pair_key"],
                "match_id": row["match_id"],
            }
            if mode == "visual":
                output["visual_similarity_score"] = round(float(row["visual_similarity_score"]), 6)
            output_rows.append(output)
    output_rows.sort(key=lambda row: (row["puzzle_id"], row["fragment_id"], int(row["rank"])))
    return output_rows, ranked_by_fragment


def build_summary_rows(
    puzzle_fragments: dict[str, list[str]],
    gt_neighbors: dict[tuple[str, str], set[str]],
    ranking_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
    visual_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
) -> list[dict[str, Any]]:
    rows = [
        method_summary_row(
            method="calibrated_ranking",
            puzzle_fragments=puzzle_fragments,
            gt_neighbors=gt_neighbors,
            ranked_by_fragment=ranking_by_fragment,
        ),
        method_summary_row(
            method="visual_similarity_only",
            puzzle_fragments=puzzle_fragments,
            gt_neighbors=gt_neighbors,
            ranked_by_fragment=visual_by_fragment,
        ),
    ]
    visual_top10_non_gt = 0
    high_visual_non_gt = 0
    visual_top1_non_gt_fragments = 0
    for ranked in visual_by_fragment.values():
        if ranked and not bool(ranked[0]["is_gt_adjacent"]):
            visual_top1_non_gt_fragments += 1
        for row in ranked[:10]:
            if not bool(row["is_gt_adjacent"]):
                visual_top10_non_gt += 1
                if float(row.get("visual_similarity_score", 0.0) or 0.0) >= VISUAL_MISLEADING_THRESHOLD:
                    high_visual_non_gt += 1
    for row in rows:
        row["visual_top10_non_gt_candidate_count"] = visual_top10_non_gt
        row["visual_top10_high_similarity_non_gt_count"] = high_visual_non_gt
        row["visual_top1_non_gt_fragment_count"] = visual_top1_non_gt_fragments
        row["visual_high_similarity_threshold"] = VISUAL_MISLEADING_THRESHOLD
    return rows


def method_summary_row(
    method: str,
    puzzle_fragments: dict[str, list[str]],
    gt_neighbors: dict[tuple[str, str], set[str]],
    ranked_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
) -> dict[str, Any]:
    fragment_keys = [
        (puzzle, fragment)
        for puzzle, fragments in puzzle_fragments.items()
        for fragment in fragments
    ]
    gt_fragment_keys = [
        key for key in fragment_keys if len(gt_neighbors.get(key, set())) > 0
    ]
    first_ranks: list[int] = []
    missing_any = 0
    missing_top10 = 0
    hit_by_k = {k: 0 for k in TOP_KS}
    recall_by_k = {k: [] for k in TOP_KS}
    for key in gt_fragment_keys:
        neighbors = gt_neighbors.get(key, set())
        ranked = ranked_by_fragment.get(key, [])
        first_rank = next(
            (rank for rank, row in enumerate(ranked, start=1) if row["candidate_id"] in neighbors),
            None,
        )
        if first_rank is None:
            missing_any += 1
            missing_top10 += 1
        else:
            first_ranks.append(first_rank)
            if first_rank > 10:
                missing_top10 += 1
        for top_k in TOP_KS:
            top_candidates = {row["candidate_id"] for row in ranked[:top_k]}
            found = len(neighbors & top_candidates)
            if found > 0:
                hit_by_k[top_k] += 1
            recall_by_k[top_k].append(found / max(1, len(neighbors)))
    row: dict[str, Any] = {
        "method": method,
        "fragment_count": len(fragment_keys),
        "fragments_with_gt_neighbor": len(gt_fragment_keys),
        "fragments_without_gt_neighbor": len(fragment_keys) - len(gt_fragment_keys),
        "gt_neighbor_not_found_in_any_candidate_count": missing_any,
        "gt_neighbor_not_found_in_top10_fragment_count": missing_top10,
        "first_gt_rank_mean_found_only": round(float(statistics.mean(first_ranks)), 6) if first_ranks else "",
        "first_gt_rank_median_found_only": round(float(statistics.median(first_ranks)), 6) if first_ranks else "",
    }
    for top_k in TOP_KS:
        row[f"gt_neighbor_hit_rate_at_{top_k}"] = round(
            hit_by_k[top_k] / max(1, len(gt_fragment_keys)),
            6,
        )
        row[f"mean_gt_neighbor_recall_at_{top_k}"] = round(
            float(statistics.mean(recall_by_k[top_k])) if recall_by_k[top_k] else 0.0,
            6,
        )
    return row


def write_examples(
    benchmark_root: Path,
    examples_root: Path,
    ranking_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
    visual_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
) -> list[dict[str, Any]]:
    examples: list[dict[str, Any]] = []
    examples.extend(select_success_examples(ranking_by_fragment, limit=2))
    examples.extend(select_failure_examples(ranking_by_fragment, limit=2))
    examples.extend(select_misleading_visual_examples(visual_by_fragment, limit=2))
    written: list[dict[str, Any]] = []
    for index, example in enumerate(examples, start=1):
        puzzle = str(example["puzzle_id"])
        pair_key_value = str(example["pair_key"])
        match = load_match_for_pair(benchmark_root / puzzle, pair_key_value)
        if match is None:
            continue
        filename = safe_filename(
            f"{index:02d}_{example['case_type']}_{puzzle}_{example['fragment_id']}__{example['candidate_id']}.png"
        )
        image_path = examples_root / filename
        write_pair_evidence_panel(
            path=image_path,
            puzzle_dir=benchmark_root / puzzle,
            match=match,
            title=str(example["title"]),
            subtitle=str(example["subtitle"]),
            is_gt_adjacent=bool(example["is_gt_adjacent"]),
        )
        record = dict(example)
        record["image_path"] = str(image_path)
        written.append(record)
    write_csv(examples_root / "repair_fragment_examples_index.csv", written)
    return written


def write_edge_pattern_examples(
    benchmark_root: Path,
    examples_root: Path,
    ranking_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
) -> list[dict[str, Any]]:
    examples_root.mkdir(parents=True, exist_ok=True)
    merge_root = examples_root.parent / "edge_pattern_merge_continuity"
    merge_root.mkdir(parents=True, exist_ok=True)
    gt_merge_root = examples_root.parent / "edge_pattern_gt_reference_merge"
    gt_merge_root.mkdir(parents=True, exist_ok=True)
    selected = select_strong_edge_pattern_examples(ranking_by_fragment, limit=6)
    written: list[dict[str, Any]] = []
    for index, example in enumerate(selected, start=1):
        puzzle = str(example["puzzle_id"])
        puzzle_dir = benchmark_root / puzzle
        match = load_match_for_pair(puzzle_dir, str(example["pair_key"]))
        if match is None:
            continue
        validation = load_validation_for_pair(puzzle_dir, str(example["pair_key"]))
        filename = safe_filename(
            f"{index:02d}_edge_pattern_gt_{puzzle}_{example['fragment_id']}__{example['candidate_id']}.png"
        )
        image_path = examples_root / filename
        write_pair_evidence_panel(
            path=image_path,
            puzzle_dir=puzzle_dir,
            match=match,
            title="GT neighbor with matching edge and strong visual pattern",
            subtitle=(
                f"rank={example['rank']} texture={example['texture_color_similarity_score']:.3f} "
                f"contact={example['contact_length_ratio']:.3f} geometry={example['geometry_score']:.3f}"
            ),
            is_gt_adjacent=True,
        )
        merge_path = merge_root / filename.replace("edge_pattern_gt_", "merged_pattern_continuity_")
        write_pair_merge_continuity_panel(
            path=merge_path,
            puzzle_dir=puzzle_dir,
            match=match,
            title="Local merge: predicted pose",
            subtitle=(
                f"GT adjacent=True rank={example['rank']} "
                f"texture={example['texture_color_similarity_score']:.3f} "
                f"contact={example['contact_length_ratio']:.3f}"
            ),
            pose_source="predicted",
        )
        gt_merge_path = ""
        if validation is not None:
            gt_path = gt_merge_root / filename.replace("edge_pattern_gt_", "gt_reference_pattern_continuity_")
            write_pair_merge_continuity_panel(
                path=gt_path,
                puzzle_dir=puzzle_dir,
                match=match,
                title="GT reference merge: pattern continuity",
                subtitle=(
                    f"system rank={example['rank']} texture={example['texture_color_similarity_score']:.3f} "
                    "oracle placement for visualization"
                ),
                validation=validation,
                pose_source="ground_truth",
            )
            gt_merge_path = str(gt_path)
        record = dict(example)
        record["case_type"] = "strong_edge_pattern_gt_adjacent"
        record["image_path"] = str(image_path)
        record["merged_image_path"] = str(merge_path)
        record["gt_reference_merge_image_path"] = gt_merge_path
        written.append(record)
    write_csv(examples_root / "repair_edge_pattern_examples_index.csv", written)
    write_csv(merge_root / "repair_edge_pattern_merge_continuity_index.csv", written)
    write_csv(gt_merge_root / "repair_edge_pattern_gt_reference_merge_index.csv", written)
    return written


def select_strong_edge_pattern_examples(
    ranking_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
    limit: int,
) -> list[dict[str, Any]]:
    seen_pair_keys: set[str] = set()
    candidates: list[dict[str, Any]] = []
    for (puzzle, fragment), ranked in ranking_by_fragment.items():
        for rank, row in enumerate(ranked[:10], start=1):
            if not row["is_gt_adjacent"]:
                continue
            pair_key_value = str(row["pair_key"])
            if pair_key_value in seen_pair_keys:
                continue
            seen_pair_keys.add(pair_key_value)
            texture = float(row.get("texture_color_similarity_score", 0.0) or 0.0)
            contact = float(row.get("contact_length_ratio", 0.0) or 0.0)
            geometry = float(row.get("geometry_score", 0.0) or 0.0)
            if texture < 0.80 or contact < 0.85 or geometry < 0.78:
                continue
            combined = texture * 0.35 + geometry * 0.35 + contact * 0.30
            payload = example_payload(
                row=row,
                puzzle=puzzle,
                fragment=fragment,
                case_type="strong_edge_pattern_gt_adjacent",
                rank=rank,
                title="GT neighbor with matching edge and strong visual pattern",
                subtitle=(
                    f"rank={rank} texture={texture:.3f} contact={contact:.3f} "
                    f"geometry={geometry:.3f}"
                ),
            )
            payload["edge_pattern_combined_score"] = round(combined, 6)
            candidates.append(payload)
    candidates.sort(
        key=lambda item: (
            -float(item["edge_pattern_combined_score"]),
            int(item["rank"]),
            str(item["puzzle_id"]),
        )
    )
    return candidates[:limit]


def select_success_examples(
    ranking_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
    limit: int,
) -> list[dict[str, Any]]:
    candidates: list[dict[str, Any]] = []
    for (puzzle, fragment), ranked in ranking_by_fragment.items():
        for rank, row in enumerate(ranked[:10], start=1):
            if row["is_gt_adjacent"]:
                candidates.append(
                    example_payload(
                        row=row,
                        puzzle=puzzle,
                        fragment=fragment,
                        case_type="success_gt_neighbor_in_top10",
                        rank=rank,
                        title="Success: GT neighbor appears in calibrated top-10",
                        subtitle=(
                            f"calibrated rank={rank} texture={row['texture_color_similarity_score']:.3f} "
                            f"match={row['match_score']:.3f}"
                        ),
                    )
                )
                break
    candidates.sort(
        key=lambda item: (
            int(item["rank"]),
            -float(item["texture_color_similarity_score"]),
            str(item["puzzle_id"]),
        )
    )
    return candidates[:limit]


def select_failure_examples(
    ranking_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
    limit: int,
) -> list[dict[str, Any]]:
    candidates: list[dict[str, Any]] = []
    for (puzzle, fragment), ranked in ranking_by_fragment.items():
        first_gt_rank = next(
            (rank for rank, row in enumerate(ranked, start=1) if row["is_gt_adjacent"]),
            None,
        )
        if first_gt_rank is None or first_gt_rank <= 10:
            continue
        row = ranked[first_gt_rank - 1]
        candidates.append(
            example_payload(
                row=row,
                puzzle=puzzle,
                fragment=fragment,
                case_type="failure_gt_neighbor_outside_top10",
                rank=first_gt_rank,
                title="Failure: GT neighbor is outside calibrated top-10",
                subtitle=(
                    f"first GT rank={first_gt_rank} texture={row['texture_color_similarity_score']:.3f} "
                    f"match={row['match_score']:.3f}"
                ),
            )
        )
    candidates.sort(
        key=lambda item: (
            -int(item["rank"]),
            str(item["puzzle_id"]),
            str(item["fragment_id"]),
        )
    )
    return candidates[:limit]


def select_misleading_visual_examples(
    visual_by_fragment: dict[tuple[str, str], list[dict[str, Any]]],
    limit: int,
) -> list[dict[str, Any]]:
    candidates: list[dict[str, Any]] = []
    seen_pair_keys: set[str] = set()
    for (puzzle, fragment), ranked in visual_by_fragment.items():
        for rank, row in enumerate(ranked[:10], start=1):
            if str(row["pair_key"]) in seen_pair_keys:
                continue
            if not row["is_gt_adjacent"]:
                seen_pair_keys.add(str(row["pair_key"]))
                candidates.append(
                    example_payload(
                        row=row,
                        puzzle=puzzle,
                        fragment=fragment,
                        case_type="misleading_visual_similarity_non_gt",
                        rank=rank,
                        title="Misleading visual similarity: not a GT neighbor",
                        subtitle=(
                            f"visual rank={rank} texture={row['texture_color_similarity_score']:.3f} "
                            f"GT adjacent=False"
                        ),
                    )
                )
                break
    candidates.sort(
        key=lambda item: (
            -float(item["texture_color_similarity_score"]),
            int(item["rank"]),
            str(item["puzzle_id"]),
        )
    )
    return candidates[:limit]


def example_payload(
    row: dict[str, Any],
    puzzle: str,
    fragment: str,
    case_type: str,
    rank: int,
    title: str,
    subtitle: str,
) -> dict[str, Any]:
    return {
        "case_type": case_type,
        "puzzle_id": puzzle,
        "fragment_id": fragment,
        "candidate_id": row["candidate_id"],
        "pair_key": row["pair_key"],
        "rank": rank,
        "is_gt_adjacent": bool(row["is_gt_adjacent"]),
        "calibrated_score": round(float(row["calibrated_score"]), 6),
        "match_score": round(float(row["match_score"]), 6),
        "texture_color_similarity_score": round(float(row["texture_color_similarity_score"]), 6),
        "geometry_score": round(float(row["geometry_score"]), 6),
        "contact_length_ratio": round(float(row["contact_length_ratio"]), 6),
        "title": title,
        "subtitle": subtitle,
    }


def load_match_for_pair(puzzle_dir: Path, pair_key_value: str) -> dict[str, Any] | None:
    path = puzzle_dir / "matches" / "fragment_matches.json"
    if not path.exists():
        return None
    payload = json.loads(path.read_text(encoding="utf-8"))
    for match in payload.get("matches", []):
        key = pair_key(str(match.get("fragment_a_id")), str(match.get("fragment_b_id")))
        if key == pair_key_value:
            return match
    return None


def load_validation_for_pair(puzzle_dir: Path, pair_key_value: str) -> dict[str, Any] | None:
    path = puzzle_dir / "repair_2d_match_validation.csv"
    if not path.exists():
        return None
    with path.open("r", newline="", encoding="utf-8") as handle:
        for row in csv.DictReader(handle):
            key = pair_key(str(row.get("fragment_a_id")), str(row.get("fragment_b_id")))
            if key == pair_key_value:
                return row
    return None


def write_pair_evidence_panel(
    path: Path,
    puzzle_dir: Path,
    match: dict[str, Any],
    title: str,
    subtitle: str,
    is_gt_adjacent: bool,
) -> None:
    fragment_a_id = str(match.get("fragment_a_id"))
    fragment_b_id = str(match.get("fragment_b_id"))
    panel_a = fragment_panel(puzzle_dir, fragment_a_id, "A")
    panel_b = fragment_panel(puzzle_dir, fragment_b_id, "B")
    caption_height = 124
    gap = 34
    margin = 28
    content_height = max(panel_a.shape[0], panel_b.shape[0])
    content_width = panel_a.shape[1] + gap + panel_b.shape[1]
    canvas_width = max(920, content_width + margin * 2)
    canvas_height = caption_height + content_height + margin * 2
    canvas = np.full((canvas_height, canvas_width, 3), 248, dtype=np.uint8)
    draw_caption(
        canvas,
        [
            title,
            subtitle,
            (
                f"{fragment_a_id} <-> {fragment_b_id}  "
                f"GT adjacent={is_gt_adjacent}  "
                f"calibrated diagnostic only"
            ),
        ],
    )
    start_x = (canvas_width - content_width) // 2
    start_y = caption_height + margin
    paste_panel(canvas, panel_a, start_x, start_y)
    paste_panel(canvas, panel_b, start_x + panel_a.shape[1] + gap, start_y)
    write_image(path, canvas)


def write_pair_merge_continuity_panel(
    path: Path,
    puzzle_dir: Path,
    match: dict[str, Any],
    title: str,
    subtitle: str,
    validation: dict[str, Any] | None = None,
    pose_source: str = "predicted",
) -> None:
    fragment_a_id = str(match.get("fragment_a_id"))
    fragment_b_id = str(match.get("fragment_b_id"))
    image_a = read_image(puzzle_dir / "images" / f"{fragment_a_id}.png")
    image_b = read_image(puzzle_dir / "images" / f"{fragment_b_id}.png")
    mask_a = read_mask(puzzle_dir / "masks" / f"{fragment_a_id}_mask.png")
    mask_b = read_mask(puzzle_dir / "masks" / f"{fragment_b_id}_mask.png")
    if image_a.ndim == 2:
        image_a = cv2.cvtColor(image_a, cv2.COLOR_GRAY2BGR)
    if image_b.ndim == 2:
        image_b = cv2.cvtColor(image_b, cv2.COLOR_GRAY2BGR)
    if image_a.shape[2] == 4:
        image_a = cv2.cvtColor(image_a, cv2.COLOR_BGRA2BGR)
    if image_b.shape[2] == 4:
        image_b = cv2.cvtColor(image_b, cv2.COLOR_BGRA2BGR)

    if pose_source == "ground_truth" and validation is not None:
        angle = float(validation.get("gt_rotation_degrees", 0.0) or 0.0)
        translation = np.asarray(
            [
                float(validation.get("gt_translation_x_px", 0.0) or 0.0),
                float(validation.get("gt_translation_y_px", 0.0) or 0.0),
            ],
            dtype=np.float64,
        )
        pose_note = "GT reference placement; not runtime pose"
    else:
        angle = float(match.get("rotation_angle_degrees", 0.0) or 0.0)
        translation_payload = match.get("translation_offset_px", {}) or {}
        translation = np.asarray(
            [
                float(translation_payload.get("x", 0.0) or 0.0),
                float(translation_payload.get("y", 0.0) or 0.0),
            ],
            dtype=np.float64,
        )
        pose_note = "predicted local alignment; not global reconstruction"
    radians = np.deg2rad(angle)
    rotation = np.asarray(
        [
            [np.cos(radians), -np.sin(radians)],
            [np.sin(radians), np.cos(radians)],
        ],
        dtype=np.float64,
    )

    corners_a = bbox_corners(mask_bbox(mask_a, pad=18))
    corners_b = bbox_corners(mask_bbox(mask_b, pad=18)) @ rotation.T + translation.reshape(1, 2)
    all_corners = np.vstack([corners_a, corners_b])
    min_xy = all_corners.min(axis=0) - 28.0
    max_xy = all_corners.max(axis=0) + 28.0
    world_size = np.maximum(max_xy - min_xy, 1.0)

    caption_height = 126
    max_width = 980
    max_content_height = 760
    scale = min(max_width / world_size[0], max_content_height / world_size[1], 2.5)
    scale = max(scale, 0.08)
    canvas_width = int(max(620, np.ceil(world_size[0] * scale)))
    canvas_height = int(max(420, np.ceil(world_size[1] * scale) + caption_height))
    canvas = np.full((canvas_height, canvas_width, 3), 248, dtype=np.uint8)

    matrix_a = np.asarray(
        [[scale, 0.0, scale * (-min_xy[0])], [0.0, scale, caption_height + scale * (-min_xy[1])]],
        dtype=np.float64,
    )
    matrix_b = np.asarray(
        [
            [scale * rotation[0, 0], scale * rotation[0, 1], scale * (translation[0] - min_xy[0])],
            [scale * rotation[1, 0], scale * rotation[1, 1], caption_height + scale * (translation[1] - min_xy[1])],
        ],
        dtype=np.float64,
    )
    warped_a = cv2.warpAffine(image_a, matrix_a, (canvas_width, canvas_height), flags=cv2.INTER_LINEAR)
    warped_b = cv2.warpAffine(image_b, matrix_b, (canvas_width, canvas_height), flags=cv2.INTER_LINEAR)
    warped_mask_a = cv2.warpAffine(mask_a, matrix_a, (canvas_width, canvas_height), flags=cv2.INTER_NEAREST)
    warped_mask_b = cv2.warpAffine(mask_b, matrix_b, (canvas_width, canvas_height), flags=cv2.INTER_NEAREST)

    composite_actual(canvas, warped_a, warped_mask_a, tint_bgr=(210, 130, 55))
    composite_actual(canvas, warped_b, warped_mask_b, tint_bgr=(70, 130, 220))
    draw_contours(canvas, warped_mask_a, (55, 125, 230))
    draw_contours(canvas, warped_mask_b, (230, 110, 55))
    overlap = ((warped_mask_a > 0) & (warped_mask_b > 0)).astype(np.uint8) * 255
    if np.any(overlap):
        canvas[overlap > 0] = (
            0.65 * canvas[overlap > 0].astype(np.float32)
            + 0.35 * np.asarray((60, 60, 210), dtype=np.float32)
        ).astype(np.uint8)
    draw_caption(
        canvas,
        [
            title,
            subtitle,
            f"{fragment_a_id} <-> {fragment_b_id}",
            pose_note,
        ],
    )
    write_image(path, canvas)


def mask_bbox(mask: np.ndarray, pad: int = 0) -> tuple[int, int, int, int]:
    ys, xs = np.where(mask > 0)
    if len(xs) == 0 or len(ys) == 0:
        return (0, 0, mask.shape[1], mask.shape[0])
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(mask.shape[1], int(xs.max()) + pad + 1)
    y1 = min(mask.shape[0], int(ys.max()) + pad + 1)
    return (x0, y0, x1, y1)


def bbox_corners(bbox: tuple[int, int, int, int]) -> np.ndarray:
    x0, y0, x1, y1 = bbox
    return np.asarray([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], dtype=np.float64)


def composite_actual(canvas: np.ndarray, image: np.ndarray, mask: np.ndarray, tint_bgr: tuple[int, int, int]) -> None:
    valid = mask > 0
    if not np.any(valid):
        return
    tint = np.full_like(image[:, :, :3], tint_bgr, dtype=np.uint8)
    colored = cv2.addWeighted(image[:, :, :3], 0.88, tint, 0.12, 0)
    canvas[valid] = colored[valid]


def draw_contours(canvas: np.ndarray, mask: np.ndarray, color: tuple[int, int, int]) -> None:
    contours, _hierarchy = cv2.findContours((mask > 0).astype(np.uint8) * 255, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    if contours:
        cv2.drawContours(canvas, contours, -1, color, 2, lineType=cv2.LINE_AA)


def fragment_panel(puzzle_dir: Path, fragment_id: str, label: str) -> np.ndarray:
    image = read_image(puzzle_dir / "images" / f"{fragment_id}.png")
    mask = read_mask(puzzle_dir / "masks" / f"{fragment_id}_mask.png")
    crop_image, crop_mask = crop_to_mask(image, mask)
    if crop_image.ndim == 2:
        crop_image = cv2.cvtColor(crop_image, cv2.COLOR_GRAY2BGR)
    if crop_image.shape[2] == 4:
        crop_image = cv2.cvtColor(crop_image, cv2.COLOR_BGRA2BGR)
    panel = np.full_like(crop_image[:, :, :3], 248)
    panel[crop_mask > 0] = crop_image[:, :, :3][crop_mask > 0]
    panel = resize_to_box(panel, max_width=410, max_height=500)
    framed = np.full((panel.shape[0] + 64, panel.shape[1] + 24, 3), 255, dtype=np.uint8)
    framed[48 : 48 + panel.shape[0], 12 : 12 + panel.shape[1]] = panel
    cv2.rectangle(framed, (0, 0), (framed.shape[1] - 1, framed.shape[0] - 1), (210, 210, 210), 1)
    cv2.putText(
        framed,
        f"{label}: {fragment_id}"[:48],
        (12, 31),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.56,
        (35, 35, 35),
        1,
        cv2.LINE_AA,
    )
    return framed


def crop_to_mask(image: np.ndarray, mask: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    ys, xs = np.where(mask > 0)
    if len(xs) == 0 or len(ys) == 0:
        return image, mask
    pad = 24
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(mask.shape[1], int(xs.max()) + pad + 1)
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(mask.shape[0], int(ys.max()) + pad + 1)
    return image[y0:y1, x0:x1], mask[y0:y1, x0:x1]


def resize_to_box(image: np.ndarray, max_width: int, max_height: int) -> np.ndarray:
    height, width = image.shape[:2]
    if width <= 0 or height <= 0:
        return image
    scale = min(max_width / width, max_height / height, 1.0)
    new_size = (max(1, int(round(width * scale))), max(1, int(round(height * scale))))
    return cv2.resize(image, new_size, interpolation=cv2.INTER_AREA)


def paste_panel(canvas: np.ndarray, panel: np.ndarray, x: int, y: int) -> None:
    canvas[y : y + panel.shape[0], x : x + panel.shape[1]] = panel


def draw_caption(canvas: np.ndarray, lines: list[str]) -> None:
    cv2.rectangle(canvas, (0, 0), (canvas.shape[1], 124), (250, 250, 250), thickness=-1)
    y = 30
    for index, line in enumerate(lines[:3]):
        scale = 0.7 if index == 0 else 0.5
        thickness = 2 if index == 0 else 1
        cv2.putText(
            canvas,
            line[:150],
            (18, y),
            cv2.FONT_HERSHEY_SIMPLEX,
            scale,
            (34, 34, 34),
            thickness,
            cv2.LINE_AA,
        )
        y += 32


def write_report(
    path: Path,
    benchmark_root: Path,
    examples_root: Path,
    summary_rows: list[dict[str, Any]],
    example_rows: list[dict[str, Any]],
    edge_pattern_rows: list[dict[str, Any]],
) -> None:
    ranking = next(row for row in summary_rows if row["method"] == "calibrated_ranking")
    visual = next(row for row in summary_rows if row["method"] == "visual_similarity_only")
    lines = [
        "# RePAIR Fragment-Level Visual/Ranking Diagnostic",
        "",
        f"Generated UTC: {datetime.now(timezone.utc).isoformat()}",
        "",
        "## Purpose",
        "",
        (
            "This offline analysis checks whether each fragment's GT neighbors are surfaced in the "
            "candidate lists and whether texture/color similarity is helpful or misleading. "
            "Ground-truth adjacency is the correctness signal; visual similarity is not physical "
            "join evidence by itself."
        ),
        "",
        "## Inputs",
        "",
        f"- Benchmark root: `{benchmark_root}`",
        f"- Example images: `{examples_root}`",
        "",
        "## Fragment-Level Calibrated Ranking",
        "",
        "| Metric | Value |",
        "| --- | ---: |",
        f"| Fragments | {ranking['fragment_count']} |",
        f"| Fragments with GT neighbor | {ranking['fragments_with_gt_neighbor']} |",
        f"| GT-neighbor hit rate @1 | {format_float(ranking['gt_neighbor_hit_rate_at_1'])} |",
        f"| GT-neighbor hit rate @5 | {format_float(ranking['gt_neighbor_hit_rate_at_5'])} |",
        f"| GT-neighbor hit rate @10 | {format_float(ranking['gt_neighbor_hit_rate_at_10'])} |",
        f"| GT-neighbor hit rate @20 | {format_float(ranking['gt_neighbor_hit_rate_at_20'])} |",
        f"| Mean GT-neighbor recall @10 | {format_float(ranking['mean_gt_neighbor_recall_at_10'])} |",
        f"| Mean first GT rank | {format_float(ranking['first_gt_rank_mean_found_only'])} |",
        f"| Median first GT rank | {format_float(ranking['first_gt_rank_median_found_only'])} |",
        f"| GT neighbor missing from top-10 fragments | {ranking['gt_neighbor_not_found_in_top10_fragment_count']} |",
        "",
        "## Visual/Texture Similarity Diagnostic",
        "",
        "| Metric | Value |",
        "| --- | ---: |",
        f"| Visual-only GT-neighbor hit rate @10 | {format_float(visual['gt_neighbor_hit_rate_at_10'])} |",
        f"| Visual-only mean GT-neighbor recall @10 | {format_float(visual['mean_gt_neighbor_recall_at_10'])} |",
        f"| Visual top-10 non-GT candidate rows | {visual['visual_top10_non_gt_candidate_count']} |",
        (
            f"| High visual similarity non-GT rows (>= {VISUAL_MISLEADING_THRESHOLD:.2f}) | "
            f"{visual['visual_top10_high_similarity_non_gt_count']} |"
        ),
        f"| Visual top-1 non-GT fragment count | {visual['visual_top1_non_gt_fragment_count']} |",
        "",
        "## Interpretation",
        "",
        (
            "The calibrated ranking result is suitable for expert-review candidate retrieval: it can be "
            "reported as the system surfacing likely GT neighbors in top-k lists. Texture/color similarity "
            "can support the explanation when it agrees with GT-adjacent candidates, but it also produces "
            "misleading high-similarity non-neighbors; therefore it should be framed as auxiliary visual "
            "evidence, not as proof of physical joining. GT-reference merge figures use oracle placement "
            "only to visualize pattern continuity for already known GT-adjacent pairs; they are not "
            "reported as runtime pose estimation success."
        ),
        "",
        "## Strong Edge + Pattern GT Examples",
        "",
        (
            "The following examples are GT-adjacent pairs with high texture/color similarity and "
            "strong edge/contact scores. They are appropriate thesis examples for showing that "
            "visual pattern and edge compatibility can align with true GT neighborhood."
        ),
        "",
    ]
    for row in edge_pattern_rows:
        lines.append(
            "- "
            f"{row['puzzle_id']} {row['fragment_id']} -> {row['candidate_id']} "
            f"rank={row['rank']} texture={format_float(row['texture_color_similarity_score'])} "
            f"contact={format_float(row['contact_length_ratio'])} "
            f"geometry={format_float(row['geometry_score'])} "
            f"side-by-side `{row['image_path']}` "
            f"predicted-merge `{row.get('merged_image_path', '')}` "
            f"gt-reference-merge `{row.get('gt_reference_merge_image_path', '')}`"
        )
    lines.extend(
        [
            "",
        "## Example Figures",
        "",
        ]
    )
    for row in example_rows:
        lines.append(
            "- "
            f"{row['case_type']}: {row['puzzle_id']} {row['fragment_id']} -> {row['candidate_id']} "
            f"rank={row['rank']} texture={format_float(row['texture_color_similarity_score'])} "
            f"`{row['image_path']}`"
        )
    lines.append("")
    path.write_text("\n".join(lines), encoding="utf-8")


def iter_puzzle_dirs(benchmark_root: Path) -> list[Path]:
    return sorted(
        path
        for path in benchmark_root.iterdir()
        if path.is_dir() and (path / "matches" / "fragment_matches.json").exists()
    )


def write_csv(path: Path, rows: list[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fieldnames: list[str] = []
    for row in rows:
        for key in row:
            if key not in fieldnames:
                fieldnames.append(key)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames)
        writer.writeheader()
        for row in rows:
            writer.writerow({key: csv_value(row.get(key)) for key in fieldnames})


def write_json(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")


def csv_value(value: Any) -> Any:
    if value is None:
        return ""
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, float):
        return round(value, 6)
    return value


def safe_filename(value: str) -> str:
    safe = []
    for char in value:
        if char.isalnum() or char in {"-", "_", "."}:
            safe.append(char)
        else:
            safe.append("_")
    return "".join(safe)[:190]


if __name__ == "__main__":
    raise SystemExit(main())
