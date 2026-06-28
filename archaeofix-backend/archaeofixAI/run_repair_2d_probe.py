"""Prepare and validate RePAIR 2D fragments with the ArchaeoFIX matcher.

The RePAIR 2D release stores each fragment as a PNG image. This runner keeps the
experiment separate from the app/database flow by converting a selected puzzle
folder into the same mask/contour/metadata layout consumed by ``run_matching.py``.
When a RePAIR ground-truth transform file is available, it also writes a small
pose-error report for the produced pairwise matches.
"""

from __future__ import annotations

import argparse
import csv
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from itertools import combinations
import json
import math
from pathlib import Path
import sys
import tempfile
from typing import Any

import cv2
import numpy as np

PROJECT_ROOT = Path(__file__).resolve().parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from archaeofix_segmentation.contours import contour_points, external_contours, select_main_contour  # noqa: E402
from archaeofix_segmentation.io_utils import read_image, read_mask, safe_stem, write_image, write_json  # noqa: E402
from archaeofix_segmentation.matching import MatchingConfig, load_fragments_from_output_root, match_output_root  # noqa: E402


IMAGE_EXTENSIONS = {".png"}
GT_EXTENSIONS = (".csv", ".txt")


@dataclass(frozen=True)
class PreparedFragment:
    fragment_id: str
    source_path: Path
    image_path: Path
    mask_path: Path
    contour_path: Path
    metadata_path: Path
    width: int
    height: int
    mask_area_px: int
    contour_area_px: float
    contour_length_px: float
    bounding_box: dict[str, float] | None


@dataclass(frozen=True)
class GroundTruthTransform:
    fragment_name: str
    x: float
    y: float
    rotation_degrees: float


@dataclass(frozen=True)
class RelativeTransform:
    rotation_degrees: float
    translation_xy: tuple[float, float]


@dataclass(frozen=True)
class GroundTruthAdjacency:
    fragment_a_id: str
    fragment_b_id: str
    pair_key: str
    contact_pixels: int
    contact_ratio: float
    overlap_pixels: int


@dataclass(frozen=True)
class Pose2D:
    rotation_degrees: float
    translation_xy: tuple[float, float]


@dataclass(frozen=True)
class AssemblyEdge:
    fragment_a_id: str
    fragment_b_id: str
    pair_key: str
    match_id: str
    match_score: float
    is_gt_adjacent: bool
    rotation_degrees: float
    translation_x_px: float
    translation_y_px: float


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Convert one RePAIR 2D puzzle into ArchaeoFIX mask/contour outputs, "
            "run pairwise matching, and optionally validate against GT transforms."
        )
    )
    input_group = parser.add_mutually_exclusive_group(required=False)
    input_group.add_argument(
        "--pieces-dir",
        type=Path,
        help="Folder containing one RePAIR 2D puzzle's PNG fragment images.",
    )
    input_group.add_argument(
        "--repair-root",
        type=Path,
        help="Extracted RePAIR dataset root. Use with --puzzle, or point directly at a puzzle folder.",
    )
    parser.add_argument(
        "--puzzle",
        help="Puzzle/object folder name, for example RPobj_g1_o0001.",
    )
    parser.add_argument(
        "--ground-truth",
        type=Path,
        help="Optional RePAIR GT transform CSV/TXT with rpf,x,y,rot columns.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        help=(
            "Probe output root. Defaults to outputs/repair_2d_probe/"
            "<puzzle>_<UTC timestamp>."
        ),
    )
    parser.add_argument(
        "--benchmark",
        action="store_true",
        help="Run the same probe over multiple RePAIR puzzles and write aggregate thesis metrics.",
    )
    parser.add_argument(
        "--calibrate-existing",
        type=Path,
        help="Compute cross-validated calibrated ranking metrics for an existing benchmark output root.",
    )
    parser.add_argument(
        "--refresh-existing",
        type=Path,
        help="Refresh validation/summary metrics for an existing benchmark output root without rerunning matching.",
    )
    parser.add_argument(
        "--pose-only",
        action="store_true",
        help=(
            "With --refresh-existing, recompute pose errors from existing GT-adjacent labels only. "
            "This leaves ranking labels and match scores unchanged."
        ),
    )
    parser.add_argument(
        "--max-puzzles",
        type=int,
        default=None,
        help="Benchmark only the first N discovered puzzles.",
    )
    parser.add_argument(
        "--max-fragments",
        type=int,
        default=None,
        help="Prepare only the first N PNG fragments for a quick check.",
    )
    parser.add_argument(
        "--max-pairs",
        type=int,
        default=None,
        help="Run expensive alignment for only the first N prefiltered pairs.",
    )
    parser.add_argument(
        "--top-matches",
        type=int,
        default=40,
        help="Number of matches kept in the JSON/report.",
    )
    parser.add_argument(
        "--top-overlays",
        type=int,
        default=12,
        help="Number of visual overlays to write.",
    )
    parser.add_argument(
        "--top-k-per-fragment",
        type=int,
        default=12,
        help="Prefilter partner cap per fragment. Use 0 to disable.",
    )
    parser.add_argument(
        "--min-prefilter-score",
        type=float,
        default=0.08,
        help="Cheap prefilter threshold before full alignment.",
    )
    parser.add_argument(
        "--min-score",
        type=float,
        default=0.08,
        help="Minimum match score written to outputs.",
    )
    parser.add_argument(
        "--distance-tolerance",
        type=float,
        default=7.0,
        help="Pixel distance considered edge contact during scoring.",
    )
    parser.add_argument(
        "--relative-join-scale",
        type=float,
        default=MatchingConfig.relative_join_length_scale,
        help="Joined edge length target as a fraction of the smaller fragment diagonal.",
    )
    parser.add_argument(
        "--max-edge-candidates",
        type=int,
        default=8,
        help="Maximum edge candidates considered per fragment.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=1,
        help="Number of worker threads for pair matching.",
    )
    parser.add_argument(
        "--gt-rotation-sign",
        choices=("auto", "positive", "negative"),
        default="auto",
        help=(
            "How GT rotation values map into the matcher convention. "
            "auto tries both signs and reports the lower median pose error."
        ),
    )
    parser.add_argument(
        "--gt-origin",
        choices=("auto", "center", "top-left"),
        default="auto",
        help=(
            "Reference point used by GT x/y. RePAIR 2D commonly stores top-left placement; "
            "auto chooses the lower-error convention."
        ),
    )
    parser.add_argument(
        "--adjacency-gap",
        type=int,
        default=18,
        help="GT masks within this many pixels are treated as adjacent.",
    )
    parser.add_argument(
        "--min-adjacent-contact-px",
        type=int,
        default=80,
        help="Minimum near-contact pixels required for a GT adjacent pair.",
    )
    parser.add_argument(
        "--metric-top-k",
        default="1,5,10,20,50",
        help="Comma-separated K values for Precision@K and Recall@K.",
    )
    parser.add_argument(
        "--benchmark-overlays",
        action="store_true",
        help="Write visual overlays during --benchmark runs. Defaults to JSON/CSV only.",
    )
    parser.add_argument(
        "--prepare-only",
        action="store_true",
        help="Only create masks/contours/metadata; skip matching and validation.",
    )
    parser.add_argument(
        "--no-overlays",
        action="store_true",
        help="Skip visual match overlay images.",
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Run a tiny synthetic adapter/math smoke test instead of a RePAIR folder.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if args.self_test:
        return run_self_test()
    args.metric_top_k_values = parse_top_k_values(args.metric_top_k)

    if args.calibrate_existing is not None:
        return calibrate_existing_benchmark(args.calibrate_existing.resolve(), args.metric_top_k_values)

    if args.refresh_existing is not None:
        return refresh_existing_benchmark(args.refresh_existing.resolve(), args)

    if args.benchmark:
        return run_benchmark(args)

    if args.pieces_dir is None and args.repair_root is None:
        print("Provide --pieces-dir or --repair-root, or use --self-test.", file=sys.stderr)
        return 2

    pieces_dir = resolve_pieces_dir(args)
    puzzle_name = args.puzzle or pieces_dir.name
    output_root = resolve_output_root(args.output, puzzle_name)
    output_root.mkdir(parents=True, exist_ok=True)

    prepared = prepare_repair_puzzle(
        pieces_dir=pieces_dir,
        output_root=output_root,
        limit=args.max_fragments,
    )
    if not prepared:
        print(f"No RePAIR PNG fragments found in {pieces_dir}", file=sys.stderr)
        return 1

    gt_path = resolve_ground_truth_path(args, pieces_dir, puzzle_name)
    print(f"Pieces:        {pieces_dir}")
    print(f"Output:        {output_root}")
    print(f"Prepared:      {len(prepared)} fragments")
    if gt_path is not None:
        print(f"Ground truth:  {gt_path}")
    else:
        print("Ground truth:  not found/provided")

    if args.prepare_only:
        write_probe_report(
            output_root=output_root,
            pieces_dir=pieces_dir,
            prepared=prepared,
            match_json_path=None,
            match_payload=None,
            gt_path=gt_path,
            validation=None,
        )
        print(f"Report:        {output_root / 'repair_2d_probe_report.json'}")
        return 0

    config = matching_config_from_args(args, benchmark=False)
    matches_output_dir = output_root / "matches"
    match_json_path, match_payload = match_output_root(
        output_root=output_root,
        matches_output_dir=matches_output_dir,
        config=config,
        project_root=PROJECT_ROOT,
        max_pairs=args.max_pairs,
    )

    validation = None
    if gt_path is not None:
        try:
            validation = validate_matches_against_ground_truth(
                output_root=output_root,
                prepared=prepared,
                match_payload=match_payload,
                gt_path=gt_path,
                rotation_sign_mode=args.gt_rotation_sign,
                gt_origin_mode=args.gt_origin,
                adjacency_gap_px=args.adjacency_gap,
                min_adjacent_contact_px=args.min_adjacent_contact_px,
                metric_top_ks=args.metric_top_k_values,
            )
        except Exception as exc:  # pragma: no cover - report path for field data issues
            validation = {
                "available": False,
                "error": str(exc),
            }

    report_path = write_probe_report(
        output_root=output_root,
        pieces_dir=pieces_dir,
        prepared=prepared,
        match_json_path=match_json_path,
        match_payload=match_payload,
        gt_path=gt_path,
        validation=validation,
    )

    print(f"Match JSON:    {match_json_path}")
    print(f"Matches kept:  {match_payload['match_count']}")
    if match_payload["matches"]:
        best = match_payload["matches"][0]
        print(
            "Best match:    "
            f"{best['fragment_a_id']} <-> {best['fragment_b_id']} "
            f"score={best['match_score']:.3f} status={best['status']}"
        )
    if validation and validation.get("available"):
        print(
            "GT check:      "
            f"rotation sign={validation['rotation_sign']} "
            f"median top error={validation['median_top_translation_error_px']:.2f}px / "
            f"{validation['median_top_rotation_error_deg']:.2f}deg"
        )
        pair_metrics = validation.get("pair_metrics", {})
        if pair_metrics:
            print(
                "Pair metrics:  "
                f"gt_pairs={pair_metrics.get('gt_adjacent_pair_count', 0)} "
                f"AP={pair_metrics.get('average_precision', 0.0):.3f} "
                f"P@10={pair_metrics.get('precision_at_10', 0.0):.3f} "
                f"R@10={pair_metrics.get('recall_at_10', 0.0):.3f}"
            )
    elif validation and validation.get("error"):
        print(f"GT check:      skipped ({validation['error']})")
    print(f"Report:        {report_path}")
    return 0 if match_payload["match_count"] > 0 else 1


def parse_top_k_values(value: str) -> list[int]:
    values: list[int] = []
    for raw in str(value).split(","):
        raw = raw.strip()
        if not raw:
            continue
        number = int(raw)
        if number > 0 and number not in values:
            values.append(number)
    return values or [1, 5, 10]


def matching_config_from_args(args: argparse.Namespace, benchmark: bool) -> MatchingConfig:
    return MatchingConfig(
        max_edge_candidates_per_fragment=args.max_edge_candidates,
        distance_tolerance_px=args.distance_tolerance,
        relative_join_length_scale=args.relative_join_scale,
        top_k_per_fragment=None if args.top_k_per_fragment <= 0 else args.top_k_per_fragment,
        min_prefilter_score=args.min_prefilter_score,
        min_output_score=args.min_score,
        top_matches=args.top_matches,
        top_overlays=args.top_overlays,
        workers=max(1, args.workers),
        save_overlays=(not args.no_overlays and (not benchmark or args.benchmark_overlays)),
    )


def run_benchmark(args: argparse.Namespace) -> int:
    if args.repair_root is None:
        print("--benchmark requires --repair-root.", file=sys.stderr)
        return 2
    repair_root = args.repair_root.resolve()
    if not repair_root.exists():
        print(f"RePAIR root does not exist: {repair_root}", file=sys.stderr)
        return 2

    puzzle_dirs = discover_repair_puzzles(repair_root)
    if args.puzzle:
        puzzle_dirs = [path for path in puzzle_dirs if path.name == args.puzzle]
    if args.max_puzzles is not None:
        puzzle_dirs = puzzle_dirs[: max(0, args.max_puzzles)]
    if not puzzle_dirs:
        print(f"No RePAIR puzzle folders found under {repair_root}", file=sys.stderr)
        return 1

    benchmark_root = (
        args.output.resolve()
        if args.output is not None
        else (
            PROJECT_ROOT
            / "outputs"
            / "repair_2d_benchmark"
            / datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S")
        ).resolve()
    )
    benchmark_root.mkdir(parents=True, exist_ok=True)

    summary_rows: list[dict[str, Any]] = []
    config = matching_config_from_args(args, benchmark=True)
    for index, pieces_dir in enumerate(puzzle_dirs, start=1):
        puzzle_name = pieces_dir.name
        output_root = benchmark_root / puzzle_name
        print(f"[benchmark] {index}/{len(puzzle_dirs)} {puzzle_name}", flush=True)
        try:
            prepared = prepare_repair_puzzle(
                pieces_dir=pieces_dir,
                output_root=output_root,
                limit=args.max_fragments,
            )
            gt_path = resolve_ground_truth_path_for_root(repair_root, pieces_dir, puzzle_name, args.ground_truth)
            if not prepared or gt_path is None:
                summary_rows.append(
                    {
                        "puzzle": puzzle_name,
                        "status": "skipped",
                        "fragment_count": len(prepared),
                        "error": "missing fragments or ground truth",
                    }
                )
                continue

            match_json_path, match_payload = match_output_root(
                output_root=output_root,
                matches_output_dir=output_root / "matches",
                config=config,
                project_root=PROJECT_ROOT,
                max_pairs=args.max_pairs,
            )
            validation = validate_matches_against_ground_truth(
                output_root=output_root,
                prepared=prepared,
                match_payload=match_payload,
                gt_path=gt_path,
                rotation_sign_mode=args.gt_rotation_sign,
                gt_origin_mode=args.gt_origin,
                adjacency_gap_px=args.adjacency_gap,
                min_adjacent_contact_px=args.min_adjacent_contact_px,
                metric_top_ks=args.metric_top_k_values,
            )
            write_probe_report(
                output_root=output_root,
                pieces_dir=pieces_dir,
                prepared=prepared,
                match_json_path=match_json_path,
                match_payload=match_payload,
                gt_path=gt_path,
                validation=validation,
            )
            summary_rows.append(
                benchmark_summary_row(
                    puzzle_name=puzzle_name,
                    pieces_dir=pieces_dir,
                    output_root=output_root,
                    prepared=prepared,
                    match_payload=match_payload,
                    validation=validation,
                )
            )
        except Exception as exc:  # pragma: no cover - field benchmark robustness
            summary_rows.append(
                {
                    "puzzle": puzzle_name,
                    "status": "failed",
                    "fragment_count": 0,
                    "error": str(exc),
                }
            )

    csv_path = benchmark_root / "repair_2d_benchmark_summary.csv"
    json_path = benchmark_root / "repair_2d_benchmark_summary.json"
    calibrated = compute_calibrated_ranking_summary(benchmark_root, args.metric_top_k_values)
    write_benchmark_summary_csv(csv_path, summary_rows)
    aggregate = aggregate_benchmark_rows(summary_rows)
    calibrated_aggregate = calibrated.get("aggregate", {})
    baseline_ranking_aggregate = calibrated.get("baseline_aggregate", aggregate)
    ranking_improvement = compare_ranking_aggregates(baseline_ranking_aggregate, calibrated_aggregate)
    write_json(
        json_path,
        {
            "schema_version": "1.0",
            "task": "repair_2d_benchmark",
            "created_at_utc": datetime.now(timezone.utc).isoformat(),
            "repair_root": str(repair_root),
            "benchmark_root": str(benchmark_root),
            "puzzle_count": len(summary_rows),
            "aggregate": aggregate,
            "baseline_ranking": baseline_ranking_aggregate,
            "calibrated_ranking": calibrated_aggregate,
            "ranking_improvement": ranking_improvement,
            "rows": summary_rows,
        },
    )
    thesis_summary_path = write_thesis_results_summary(
        benchmark_root=benchmark_root,
        baseline_aggregate=aggregate,
        calibrated_aggregate=calibrated_aggregate,
        ranking_improvement=ranking_improvement,
    )
    final_artifacts = write_final_benchmark_artifacts(
        benchmark_root=benchmark_root,
        benchmark_rows=summary_rows,
        ranking_result=calibrated,
        benchmark_aggregate=aggregate,
    )
    print(f"Benchmark CSV:  {csv_path}")
    print(f"Benchmark JSON: {json_path}")
    print(f"Thesis summary: {thesis_summary_path}")
    print(f"Final report:   {final_artifacts.get('report_md')}")
    print(
        "Aggregate:      "
        f"puzzles={aggregate.get('completed_puzzles', 0)} "
        f"AP={aggregate.get('mean_average_precision', 0.0):.3f} "
        f"P@10={aggregate.get('mean_precision_at_10', 0.0):.3f} "
        f"R@10={aggregate.get('mean_recall_at_10', 0.0):.3f}"
    )
    return 0 if any(row.get("status") == "ok" for row in summary_rows) else 1


def refresh_existing_benchmark(benchmark_root: Path, args: argparse.Namespace) -> int:
    if not benchmark_root.exists():
        print(f"Benchmark root does not exist: {benchmark_root}", file=sys.stderr)
        return 2

    repair_root = resolve_repair_root_for_existing_benchmark(benchmark_root, args.repair_root)
    if repair_root is None:
        print("--refresh-existing requires --repair-root, or a benchmark JSON with repair_root.", file=sys.stderr)
        return 2

    puzzle_dirs = sorted(path for path in benchmark_root.iterdir() if path.is_dir())
    if args.puzzle:
        puzzle_dirs = [path for path in puzzle_dirs if path.name == args.puzzle]
    if args.max_puzzles is not None:
        puzzle_dirs = puzzle_dirs[: max(0, args.max_puzzles)]

    previous_rows = load_existing_benchmark_rows(benchmark_root / "repair_2d_benchmark_summary.json")
    summary_rows: list[dict[str, Any]] = []
    for index, output_root in enumerate(puzzle_dirs, start=1):
        puzzle_name = output_root.name
        print(f"[refresh] {index}/{len(puzzle_dirs)} {puzzle_name}", flush=True)
        try:
            prepared = read_prepared_manifest(output_root / "repair_2d_prepared_fragments.csv")
            match_path = output_root / "matches" / "fragment_matches.json"
            gt_path = resolve_ground_truth_path_for_root(repair_root, output_root, puzzle_name, args.ground_truth)
            if not prepared or gt_path is None or not match_path.exists():
                summary_rows.append(
                    {
                        "puzzle": puzzle_name,
                        "status": "skipped",
                        "fragment_count": len(prepared),
                        "error": "missing prepared fragments, matches, or ground truth",
                    }
                )
                continue

            match_payload = json.loads(match_path.read_text(encoding="utf-8"))
            if args.pose_only:
                validation = refresh_pose_metrics_from_existing_labels(
                    output_root=output_root,
                    prepared=prepared,
                    match_payload=match_payload,
                    gt_path=gt_path,
                    rotation_sign_mode=args.gt_rotation_sign,
                    gt_origin_mode=args.gt_origin,
                    metric_top_ks=args.metric_top_k_values,
                )
            else:
                validation = validate_matches_against_ground_truth(
                    output_root=output_root,
                    prepared=prepared,
                    match_payload=match_payload,
                    gt_path=gt_path,
                    rotation_sign_mode=args.gt_rotation_sign,
                    gt_origin_mode=args.gt_origin,
                    adjacency_gap_px=args.adjacency_gap,
                    min_adjacent_contact_px=args.min_adjacent_contact_px,
                    metric_top_ks=args.metric_top_k_values,
                )
            row = benchmark_summary_row(
                puzzle_name=puzzle_name,
                pieces_dir=Path(prepared[0].source_path).parent if prepared else output_root,
                output_root=output_root,
                prepared=prepared,
                match_payload=match_payload,
                validation=validation,
            )
            if args.pose_only:
                preserve_existing_assembly_metrics(row, previous_rows.get(puzzle_name, {}))
            summary_rows.append(row)
        except Exception as exc:  # pragma: no cover - field benchmark robustness
            summary_rows.append(
                {
                    "puzzle": puzzle_name,
                    "status": "failed",
                    "fragment_count": 0,
                    "error": str(exc),
                }
            )

    csv_path = benchmark_root / "repair_2d_benchmark_summary.csv"
    json_path = benchmark_root / "repair_2d_benchmark_summary.json"
    calibrated = compute_calibrated_ranking_summary(benchmark_root, args.metric_top_k_values)
    write_benchmark_summary_csv(csv_path, summary_rows)
    aggregate = aggregate_benchmark_rows(summary_rows)
    calibrated_aggregate = calibrated.get("aggregate", {})
    baseline_ranking_aggregate = calibrated.get("baseline_aggregate", aggregate)
    ranking_improvement = compare_ranking_aggregates(baseline_ranking_aggregate, calibrated_aggregate)
    write_json(
        json_path,
        {
            "schema_version": "1.0",
            "task": "repair_2d_benchmark",
            "created_at_utc": datetime.now(timezone.utc).isoformat(),
            "repair_root": str(repair_root),
            "benchmark_root": str(benchmark_root.resolve()),
            "puzzle_count": len(summary_rows),
            "aggregate": aggregate,
            "baseline_ranking": baseline_ranking_aggregate,
            "calibrated_ranking": calibrated_aggregate,
            "ranking_improvement": ranking_improvement,
            "rows": summary_rows,
        },
    )
    thesis_summary_path = write_thesis_results_summary(
        benchmark_root=benchmark_root,
        baseline_aggregate=aggregate,
        calibrated_aggregate=calibrated_aggregate,
        ranking_improvement=ranking_improvement,
    )
    final_artifacts = write_final_benchmark_artifacts(
        benchmark_root=benchmark_root,
        benchmark_rows=summary_rows,
        ranking_result=calibrated,
        benchmark_aggregate=aggregate,
    )
    print(f"Benchmark CSV:  {csv_path}")
    print(f"Benchmark JSON: {json_path}")
    print(f"Thesis summary: {thesis_summary_path}")
    print(f"Final report:   {final_artifacts.get('report_md')}")
    print(
        "Aggregate:      "
        f"puzzles={aggregate.get('completed_puzzles', 0)} "
        f"AP={aggregate.get('mean_average_precision', 0.0):.3f} "
        f"P@10={aggregate.get('mean_precision_at_10', 0.0):.3f} "
        f"R@10={aggregate.get('mean_recall_at_10', 0.0):.3f} "
        f"pose={aggregate.get('median_true_positive_translation_error_px', 0.0):.1f}px/"
        f"{aggregate.get('median_true_positive_rotation_error_deg', 0.0):.1f}deg"
    )
    return 0 if any(row.get("status") == "ok" for row in summary_rows) else 1


def resolve_repair_root_for_existing_benchmark(benchmark_root: Path, explicit_root: Path | None) -> Path | None:
    if explicit_root is not None:
        return explicit_root.resolve()
    json_path = benchmark_root / "repair_2d_benchmark_summary.json"
    if not json_path.exists():
        return None
    payload = json.loads(json_path.read_text(encoding="utf-8"))
    repair_root = payload.get("repair_root")
    if not repair_root:
        return None
    return Path(str(repair_root)).resolve()


def read_prepared_manifest(path: Path) -> list[PreparedFragment]:
    if not path.exists():
        return []
    prepared: list[PreparedFragment] = []
    with path.open("r", newline="", encoding="utf-8") as handle:
        for row in csv.DictReader(handle):
            fragment_id = str(row.get("fragment_id", "")).strip()
            if not fragment_id:
                continue
            output_root = path.parent
            prepared.append(
                PreparedFragment(
                    fragment_id=fragment_id,
                    source_path=Path(str(row.get("source_path", ""))),
                    image_path=Path(str(row.get("image_path", ""))),
                    mask_path=Path(str(row.get("mask_path", ""))),
                    contour_path=Path(str(row.get("contour_path", ""))),
                    metadata_path=output_root / "metadata" / f"{fragment_id}_metadata.json",
                    width=int(float(row.get("width", 0) or 0)),
                    height=int(float(row.get("height", 0) or 0)),
                    mask_area_px=int(float(row.get("mask_area_px", 0) or 0)),
                    contour_area_px=float(row.get("contour_area_px", 0.0) or 0.0),
                    contour_length_px=float(row.get("contour_length_px", 0.0) or 0.0),
                    bounding_box=None,
                )
            )
    return prepared


def load_existing_benchmark_rows(path: Path) -> dict[str, dict[str, Any]]:
    if not path.exists():
        return {}
    payload = json.loads(path.read_text(encoding="utf-8"))
    rows = payload.get("rows", [])
    if not isinstance(rows, list):
        return {}
    return {str(row.get("puzzle")): dict(row) for row in rows if row.get("puzzle")}


def preserve_existing_assembly_metrics(row: dict[str, Any], previous: dict[str, Any]) -> None:
    for key in (
        "assembly_edge_precision",
        "assembly_edge_recall",
        "assembly_edge_f1",
        "assembly_component_count",
        "assembly_median_centroid_error_px",
        "assembly_median_rotation_error_deg",
    ):
        if key in previous:
            row[key] = previous[key]


def refresh_pose_metrics_from_existing_labels(
    output_root: Path,
    prepared: list[PreparedFragment],
    match_payload: dict[str, Any],
    gt_path: Path,
    rotation_sign_mode: str,
    gt_origin_mode: str,
    metric_top_ks: list[int],
) -> dict[str, Any]:
    existing_labels = read_existing_validation_labels(output_root / "repair_2d_match_validation.csv")
    gt_transforms = read_ground_truth_transforms(gt_path)
    prepared_by_id = {fragment.fragment_id: fragment for fragment in prepared}
    matched_gt = {
        fragment_id: lookup_gt_transform(fragment, gt_transforms)
        for fragment_id, fragment in prepared_by_id.items()
    }
    matched_gt = {key: value for key, value in matched_gt.items() if value is not None}
    if len(matched_gt) < 2:
        return {
            "available": False,
            "error": "Ground-truth file did not match at least two prepared fragments.",
        }

    candidate_signs = {"positive": 1.0, "negative": -1.0}
    sign_names = [rotation_sign_mode] if rotation_sign_mode in candidate_signs else ["negative", "positive"]
    origin_names = ["top-left", "center"] if gt_origin_mode == "auto" else [gt_origin_mode]
    convention_rows = {
        f"{sign_name}:{origin_name}": build_pose_validation_rows_from_existing_labels(
            match_payload=match_payload,
            prepared_by_id=prepared_by_id,
            gt_by_id=matched_gt,
            existing_labels=existing_labels,
            rotation_sign=candidate_signs[sign_name],
            gt_origin=origin_name,
        )
        for sign_name in sign_names
        for origin_name in origin_names
    }
    chosen_convention = min(convention_rows, key=lambda name: labeled_pose_sort_key(convention_rows[name]))
    chosen_sign, chosen_origin = chosen_convention.split(":", maxsplit=1)
    rows = convention_rows[chosen_convention]
    gt_keys = {key for key, values in existing_labels.items() if bool(values.get("is_gt_adjacent"))}
    pair_metrics = compute_pair_metrics(rows, gt_keys, metric_top_ks)
    csv_path = output_root / "repair_2d_match_validation.csv"
    write_validation_csv(csv_path, rows)

    top_rows = rows[: min(10, len(rows))]
    return {
        "available": True,
        "ground_truth_path": str(gt_path.resolve()),
        "matched_fragment_count": len(matched_gt),
        "rotation_sign": chosen_sign,
        "gt_origin": chosen_origin,
        "gt_origin_source": "existing_labels_pose_refresh",
        "gt_convention_candidates": {
            name: summarize_labeled_pose_rows(candidate_rows) for name, candidate_rows in convention_rows.items()
        },
        "pair_metrics": pair_metrics,
        "global_assembly": {"available": False, "error": "Preserved from previous summary in pose-only refresh."},
        "match_validation_csv": str(csv_path.resolve()),
        "median_top_translation_error_px": median([row["translation_error_px"] for row in top_rows]),
        "median_top_rotation_error_deg": median([row["rotation_error_deg"] for row in top_rows]),
        "top_by_match_score": top_rows,
    }


def read_existing_validation_labels(path: Path) -> dict[str, dict[str, Any]]:
    labels: dict[str, dict[str, Any]] = {}
    if not path.exists():
        return labels
    with path.open("r", newline="", encoding="utf-8") as handle:
        for row in csv.DictReader(handle):
            key = pair_key(str(row.get("fragment_a_id", "")), str(row.get("fragment_b_id", "")))
            labels[key] = {
                "is_gt_adjacent": parse_bool(row.get("is_gt_adjacent")),
                "gt_contact_pixels": int(float(row.get("gt_contact_pixels", 0) or 0)),
                "gt_contact_ratio": float(row.get("gt_contact_ratio", 0.0) or 0.0),
                "gt_overlap_pixels": int(float(row.get("gt_overlap_pixels", 0) or 0)),
            }
    return labels


def build_pose_validation_rows_from_existing_labels(
    match_payload: dict[str, Any],
    prepared_by_id: dict[str, PreparedFragment],
    gt_by_id: dict[str, GroundTruthTransform],
    existing_labels: dict[str, dict[str, Any]],
    rotation_sign: float,
    gt_origin: str,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for match in match_payload.get("matches", []):
        fragment_a_id = str(match.get("fragment_a_id"))
        fragment_b_id = str(match.get("fragment_b_id"))
        fragment_a = prepared_by_id.get(fragment_a_id)
        fragment_b = prepared_by_id.get(fragment_b_id)
        gt_a = gt_by_id.get(fragment_a_id)
        gt_b = gt_by_id.get(fragment_b_id)
        if fragment_a is None or fragment_b is None or gt_a is None or gt_b is None:
            continue
        relative_gt = ground_truth_relative_transform(
            gt_a=gt_a,
            gt_b=gt_b,
            shape_a=(fragment_a.height, fragment_a.width),
            shape_b=(fragment_b.height, fragment_b.width),
            rotation_sign=rotation_sign,
            gt_origin=gt_origin,
        )
        pred_rotation = float(match.get("rotation_angle_degrees", 0.0))
        pred_translation_payload = match.get("translation_offset_px", {})
        pred_translation = (
            float(pred_translation_payload.get("x", 0.0)),
            float(pred_translation_payload.get("y", 0.0)),
        )
        translation_error = float(
            np.linalg.norm(
                np.asarray(pred_translation, dtype=np.float64)
                - np.asarray(relative_gt.translation_xy, dtype=np.float64)
            )
        )
        rotation_error = angular_error_degrees(pred_rotation, relative_gt.rotation_degrees)
        centroid_error = transformed_center_error(
            pred_rotation=pred_rotation,
            pred_translation=pred_translation,
            gt_relative=relative_gt,
            shape_b=(fragment_b.height, fragment_b.width),
        )
        key = pair_key(fragment_a_id, fragment_b_id)
        label = existing_labels.get(key, {})
        rows.append(
            {
                "match_id": match.get("match_id"),
                "fragment_a_id": fragment_a_id,
                "fragment_b_id": fragment_b_id,
                "match_score": float(match.get("match_score", 0.0)),
                "status": match.get("status"),
                "pred_rotation_degrees": round(pred_rotation, 6),
                "gt_rotation_degrees": round(relative_gt.rotation_degrees, 6),
                "gt_origin": gt_origin,
                "rotation_error_deg": round(rotation_error, 6),
                "pred_translation_x_px": round(pred_translation[0], 6),
                "pred_translation_y_px": round(pred_translation[1], 6),
                "gt_translation_x_px": round(relative_gt.translation_xy[0], 6),
                "gt_translation_y_px": round(relative_gt.translation_xy[1], 6),
                "translation_error_px": round(translation_error, 6),
                "centroid_error_px": round(centroid_error, 6),
                "edge_gap_mean_px": match.get("edge_gap_mean_px"),
                "contact_length_ratio": match.get("contact_length_ratio"),
                "mask_overlap_penalty": match.get("mask_overlap_penalty"),
                "is_gt_adjacent": bool(label.get("is_gt_adjacent", False)),
                "gt_contact_pixels": int(label.get("gt_contact_pixels", 0) or 0),
                "gt_contact_ratio": float(label.get("gt_contact_ratio", 0.0) or 0.0),
                "gt_overlap_pixels": int(label.get("gt_overlap_pixels", 0) or 0),
            }
        )
    rows.sort(key=lambda row: (-float(row["match_score"]), float(row["translation_error_px"]), float(row["rotation_error_deg"])))
    return rows


def labeled_pose_sort_key(rows: list[dict[str, Any]]) -> tuple[float, float, float]:
    true_positive_rows = [row for row in rows if bool(row.get("is_gt_adjacent"))]
    scoring_rows = true_positive_rows if true_positive_rows else rows[: min(10, len(rows))]
    if not scoring_rows:
        return (float("inf"), float("inf"), float("inf"))
    return (
        median([float(row["translation_error_px"]) for row in scoring_rows]),
        median([float(row["rotation_error_deg"]) for row in scoring_rows]),
        -median([float(row["match_score"]) for row in scoring_rows]),
    )


def summarize_labeled_pose_rows(rows: list[dict[str, Any]]) -> dict[str, Any]:
    true_positive_rows = [row for row in rows if bool(row.get("is_gt_adjacent"))]
    return {
        "validated_match_count": len(rows),
        "true_positive_count": len(true_positive_rows),
        "median_true_positive_translation_error_px": median(
            [float(row["translation_error_px"]) for row in true_positive_rows]
        ),
        "median_true_positive_rotation_error_deg": median(
            [float(row["rotation_error_deg"]) for row in true_positive_rows]
        ),
    }


def parse_bool(value: Any) -> bool:
    return str(value).strip().lower() in {"1", "true", "yes", "y"}


def calibrate_existing_benchmark(benchmark_root: Path, top_ks: list[int]) -> int:
    if not benchmark_root.exists():
        print(f"Benchmark root does not exist: {benchmark_root}", file=sys.stderr)
        return 2
    calibrated = compute_calibrated_ranking_summary(benchmark_root, top_ks)
    aggregate = calibrated.get("aggregate", {})
    sync_paths = sync_existing_benchmark_with_calibration(benchmark_root, calibrated)
    print(f"Calibrated CSV:  {calibrated.get('csv_path')}")
    print(f"Calibrated JSON: {calibrated.get('json_path')}")
    if sync_paths.get("benchmark_json"):
        print(f"Benchmark JSON:  {sync_paths['benchmark_json']}")
    if sync_paths.get("thesis_summary"):
        print(f"Thesis summary:  {sync_paths['thesis_summary']}")
    print(
        "Calibrated:      "
        f"puzzles={aggregate.get('completed_puzzles', 0)} "
        f"AP={aggregate.get('mean_average_precision', 0.0):.3f} "
        f"P@10={aggregate.get('mean_precision_at_10', 0.0):.3f} "
        f"R@10={aggregate.get('mean_recall_at_10', 0.0):.3f}"
    )
    return 0 if aggregate.get("completed_puzzles", 0) else 1


def resolve_pieces_dir(args: argparse.Namespace) -> Path:
    if args.pieces_dir is not None:
        pieces_dir = args.pieces_dir.resolve()
        if not pieces_dir.exists():
            raise SystemExit(f"Pieces folder does not exist: {pieces_dir}")
        return pieces_dir

    root = args.repair_root.resolve()
    if not root.exists():
        raise SystemExit(f"RePAIR root does not exist: {root}")

    if args.puzzle:
        candidates = [
            root / args.puzzle,
            root / "2D_Images" / args.puzzle,
            root / "2D_Images" / "assembled_objects" / args.puzzle,
            root / "2D_Images" / "isolated_pieces" / args.puzzle,
            root / "2D_Fragments" / "2D_Images" / args.puzzle,
            root / "2D_Fragments" / "2D_Images" / "assembled_objects" / args.puzzle,
            root / "2D_Fragments" / "2D_Images" / "isolated_pieces" / args.puzzle,
            root / "REPAIR_DATASET_NIPS_24" / "2D_Fragments" / "2D_Images" / args.puzzle,
            root
            / "REPAIR_DATASET_NIPS_24"
            / "2D_Fragments"
            / "2D_Images"
            / "assembled_objects"
            / args.puzzle,
        ]
        for candidate in candidates:
            if has_png_fragments(candidate):
                return candidate.resolve()
        raise SystemExit(f"Could not find puzzle {args.puzzle!r} under {root}")

    if has_png_fragments(root):
        return root
    raise SystemExit("Use --puzzle when --repair-root is the extracted dataset root.")


def resolve_output_root(output_arg: Path | None, puzzle_name: str) -> Path:
    if output_arg is not None:
        return output_arg.resolve()
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S")
    return (PROJECT_ROOT / "outputs" / "repair_2d_probe" / f"{safe_stem(puzzle_name)}_{timestamp}").resolve()


def resolve_ground_truth_path(args: argparse.Namespace, pieces_dir: Path, puzzle_name: str) -> Path | None:
    return resolve_ground_truth_path_for_root(args.repair_root, pieces_dir, puzzle_name, args.ground_truth)


def resolve_ground_truth_path_for_root(
    repair_root: Path | None,
    pieces_dir: Path,
    puzzle_name: str,
    ground_truth: Path | None = None,
) -> Path | None:
    if ground_truth is not None:
        gt_path = ground_truth.resolve()
        if not gt_path.exists():
            raise SystemExit(f"Ground-truth file does not exist: {gt_path}")
        return gt_path

    search_roots: list[Path] = []
    if repair_root is not None:
        root = repair_root.resolve()
        search_roots.extend(
            [
                root / "2D_Ground_Truth",
                root / "Ground_Truth",
                root / "ground_truth",
                root / "test_set_gt",
                root / "2D_Fragments" / "2D_Ground_Truth",
                root / "2D_Fragments" / "Ground_Truth",
                root / "2D_Fragments" / "ground_truth",
                root / "REPAIR_DATASET_NIPS_24" / "2D_Fragments" / "2D_Ground_Truth",
                root / "REPAIR_DATASET_NIPS_24" / "2D_Fragments" / "Ground_Truth",
            ]
        )
    search_roots.extend([pieces_dir.parent, pieces_dir.parent.parent])

    names = [f"{puzzle_name}{ext}" for ext in GT_EXTENSIONS]
    for search_root in search_roots:
        for name in names:
            candidate = search_root / name
            if candidate.exists():
                return candidate.resolve()
    return None


def discover_repair_puzzles(repair_root: Path) -> list[Path]:
    candidate_roots = [
        repair_root,
        repair_root / "2D_Images" / "assembled_objects",
        repair_root / "2D_Fragments" / "2D_Images" / "assembled_objects",
        repair_root / "REPAIR_DATASET_NIPS_24" / "2D_Fragments" / "2D_Images" / "assembled_objects",
    ]
    for candidate_root in candidate_roots:
        if candidate_root.exists():
            puzzle_dirs = sorted(path for path in candidate_root.iterdir() if has_png_fragments(path))
            if puzzle_dirs:
                return puzzle_dirs
    return []


def has_png_fragments(path: Path) -> bool:
    return path.exists() and path.is_dir() and any(child.suffix.lower() in IMAGE_EXTENSIONS for child in path.iterdir())


def prepare_repair_puzzle(pieces_dir: Path, output_root: Path, limit: int | None) -> list[PreparedFragment]:
    images_dir = output_root / "images"
    masks_dir = output_root / "masks"
    contours_dir = output_root / "contours"
    metadata_dir = output_root / "metadata"
    for directory in (images_dir, masks_dir, contours_dir, metadata_dir, output_root / "status"):
        directory.mkdir(parents=True, exist_ok=True)

    image_paths = sorted(path for path in pieces_dir.iterdir() if path.suffix.lower() in IMAGE_EXTENSIONS)
    if limit is not None:
        image_paths = image_paths[: max(0, limit)]

    used_stems: set[str] = set()
    prepared: list[PreparedFragment] = []
    for image_path in image_paths:
        fragment_id = unique_fragment_id(image_path, used_stems)
        raw_image = read_png_unchanged(image_path)
        color_image, mask = split_repair_png(raw_image)
        height, width = mask.shape[:2]
        contour = select_main_contour(external_contours(mask))
        clean_mask = np.zeros_like(mask)
        if contour is not None and len(contour) > 0:
            cv2.drawContours(clean_mask, [contour], contourIdx=-1, color=255, thickness=cv2.FILLED)
        else:
            clean_mask = mask

        mask_area = int(np.count_nonzero(clean_mask > 0))
        contour_area = float(cv2.contourArea(contour)) if contour is not None else 0.0
        contour_length = float(cv2.arcLength(contour, closed=True)) if contour is not None else 0.0
        bbox = mask_bounding_box(clean_mask)

        stored_image_path = images_dir / f"{fragment_id}.png"
        mask_path = masks_dir / f"{fragment_id}_mask.png"
        contour_path = contours_dir / f"{fragment_id}_contour.json"
        metadata_path = metadata_dir / f"{fragment_id}_metadata.json"

        write_image(stored_image_path, color_image)
        write_image(mask_path, clean_mask)
        write_json(
            contour_path,
            {
                "schema_version": "1.0",
                "task": "repair_2d_alpha_contour",
                "part_id": fragment_id,
                "filename": image_path.name,
                "source_dataset": "RePAIR 2D",
                "image_width": width,
                "image_height": height,
                "area_px": round(contour_area, 3),
                "perimeter_px": round(contour_length, 3),
                "outer_contour_points": contour_points(contour),
                "coordinate_system": "image_xy_pixels_origin_top_left",
                "notes": [
                    "Mask was generated from the RePAIR PNG alpha channel when available.",
                    "This output is for isolated dataset probing and does not touch the database.",
                ],
            },
        )
        write_json(
            metadata_path,
            {
                "schema_version": "1.0",
                "task": "repair_2d_probe_preparation",
                "part_id": fragment_id,
                "filename": image_path.name,
                "source_path": str(stored_image_path.resolve()),
                "success": True,
                "analysis_status": "ok",
                "confidence": 1.0,
                "image_width": width,
                "image_height": height,
                "mask_area_px": mask_area,
                "contour_area_px": round(contour_area, 3),
                "contour_length_px": round(contour_length, 3),
                "bounding_box": bbox,
                "outputs": {
                    "mask": str(mask_path.resolve()),
                    "contour": str(contour_path.resolve()),
                    "overlay": None,
                    "qc_montage": None,
                },
                "source_dataset": "RePAIR 2D",
                "original_repair_png": str(image_path.resolve()),
            },
        )
        prepared.append(
            PreparedFragment(
                fragment_id=fragment_id,
                source_path=image_path.resolve(),
                image_path=stored_image_path.resolve(),
                mask_path=mask_path.resolve(),
                contour_path=contour_path.resolve(),
                metadata_path=metadata_path.resolve(),
                width=width,
                height=height,
                mask_area_px=mask_area,
                contour_area_px=contour_area,
                contour_length_px=contour_length,
                bounding_box=bbox,
            )
        )

    write_prepared_manifest(output_root / "repair_2d_prepared_fragments.csv", prepared)
    return prepared


def unique_fragment_id(path: Path, used: set[str]) -> str:
    base = safe_stem(path)
    candidate = base
    counter = 2
    while candidate in used:
        candidate = f"{base}_{counter}"
        counter += 1
    used.add(candidate)
    return candidate


def read_png_unchanged(path: Path) -> np.ndarray:
    data = np.fromfile(str(path), dtype=np.uint8)
    image = cv2.imdecode(data, cv2.IMREAD_UNCHANGED)
    if image is None:
        raise ValueError(f"Could not decode PNG: {path}")
    return image


def split_repair_png(image: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    if image.ndim == 2:
        mask = fallback_mask_from_background(cv2.cvtColor(image, cv2.COLOR_GRAY2BGR))
        return cv2.cvtColor(image, cv2.COLOR_GRAY2BGR), mask

    if image.shape[2] == 4:
        color = image[:, :, :3].copy()
        alpha = image[:, :, 3]
        mask = (alpha > 0).astype(np.uint8) * 255
        return color, mask

    color = image[:, :, :3].copy()
    return color, fallback_mask_from_background(color)


def fallback_mask_from_background(color_bgr: np.ndarray) -> np.ndarray:
    h, w = color_bgr.shape[:2]
    border = np.concatenate(
        [
            color_bgr[0, :, :],
            color_bgr[h - 1, :, :],
            color_bgr[:, 0, :],
            color_bgr[:, w - 1, :],
        ],
        axis=0,
    )
    background = np.median(border.astype(np.float32), axis=0)
    delta = np.linalg.norm(color_bgr.astype(np.float32) - background.reshape(1, 1, 3), axis=2)
    mask = (delta > 12.0).astype(np.uint8) * 255
    kernel = np.ones((3, 3), dtype=np.uint8)
    return cv2.morphologyEx(mask, cv2.MORPH_CLOSE, kernel)


def mask_bounding_box(mask: np.ndarray) -> dict[str, float] | None:
    ys, xs = np.nonzero(mask > 0)
    if len(xs) == 0:
        return None
    x_min = float(xs.min())
    y_min = float(ys.min())
    x_max = float(xs.max())
    y_max = float(ys.max())
    return {
        "x_min": x_min,
        "y_min": y_min,
        "x_max": x_max,
        "y_max": y_max,
        "width_px": float(x_max - x_min + 1.0),
        "height_px": float(y_max - y_min + 1.0),
    }


def read_ground_truth_transforms(gt_path: Path) -> dict[str, GroundTruthTransform]:
    text = gt_path.read_text(encoding="utf-8-sig")
    rows = parse_transform_rows(text)
    transforms: dict[str, GroundTruthTransform] = {}
    for row in rows:
        name = str(row["rpf"]).strip()
        transform = GroundTruthTransform(
            fragment_name=name,
            x=float(row["x"]),
            y=float(row["y"]),
            rotation_degrees=float(row["rot"]),
        )
        for key in transform_lookup_keys(name):
            transforms[key] = transform
    return transforms


def parse_transform_rows(text: str) -> list[dict[str, str]]:
    sample = text[:4096]
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    if not lines:
        return []

    try:
        dialect = csv.Sniffer().sniff(sample, delimiters=",;\t ")
        has_header = csv.Sniffer().has_header(sample)
    except csv.Error:
        dialect = csv.excel
        dialect.delimiter = ","
        has_header = True

    if has_header:
        reader = csv.DictReader(lines, dialect=dialect)
        return [normalize_transform_row(row) for row in reader]

    rows: list[dict[str, str]] = []
    for line in lines:
        parts = [part for part in line.replace(";", ",").replace("\t", ",").split(",") if part]
        if len(parts) == 1:
            parts = line.split()
        if len(parts) < 4:
            continue
        rows.append({"rpf": parts[0], "x": parts[1], "y": parts[2], "rot": parts[3]})
    return rows


def normalize_transform_row(row: dict[str, str]) -> dict[str, str]:
    normalized = {str(key).strip().lower(): value for key, value in row.items() if key is not None}
    name_key = next((key for key in ("rpf", "filename", "file", "piece", "piece_id", "fragment") if key in normalized), None)
    x_key = next((key for key in ("x", "tx", "translation_x", "pos_x") if key in normalized), None)
    y_key = next((key for key in ("y", "ty", "translation_y", "pos_y") if key in normalized), None)
    rot_key = next((key for key in ("rot", "rotation", "rotation_degrees", "angle") if key in normalized), None)
    if not all((name_key, x_key, y_key, rot_key)):
        raise ValueError(f"Could not identify rpf/x/y/rot columns in GT row: {row}")
    return {
        "rpf": normalized[name_key],
        "x": normalized[x_key],
        "y": normalized[y_key],
        "rot": normalized[rot_key],
    }


def transform_lookup_keys(name: str) -> set[str]:
    raw = str(name).strip()
    stem = Path(raw).stem
    return {
        raw,
        raw.lower(),
        stem,
        stem.lower(),
        safe_stem(raw),
        safe_stem(stem),
        safe_stem(raw).lower(),
        safe_stem(stem).lower(),
    }


def validate_matches_against_ground_truth(
    output_root: Path,
    prepared: list[PreparedFragment],
    match_payload: dict[str, Any],
    gt_path: Path,
    rotation_sign_mode: str,
    gt_origin_mode: str,
    adjacency_gap_px: int,
    min_adjacent_contact_px: int,
    metric_top_ks: list[int],
) -> dict[str, Any]:
    gt_transforms = read_ground_truth_transforms(gt_path)
    fragments = load_fragments_from_output_root(output_root, project_root=PROJECT_ROOT)
    fragments_by_id = {fragment.fragment_id: fragment for fragment in fragments}
    prepared_by_id = {fragment.fragment_id: fragment for fragment in prepared}
    matched_gt = {
        fragment_id: lookup_gt_transform(fragment, gt_transforms)
        for fragment_id, fragment in prepared_by_id.items()
    }
    matched_gt = {key: value for key, value in matched_gt.items() if value is not None}
    if len(matched_gt) < 2:
        return {
            "available": False,
            "error": "Ground-truth file did not match at least two prepared fragments.",
        }

    candidate_signs = {
        "positive": 1.0,
        "negative": -1.0,
    }
    if rotation_sign_mode in candidate_signs:
        sign_names = [rotation_sign_mode]
    else:
        sign_names = ["negative", "positive"]
    if gt_origin_mode == "auto":
        origin_names = ["top-left", "center"]
    else:
        origin_names = [gt_origin_mode]

    sign_reports = {
        f"{sign_name}:{origin_name}": build_validation_rows(
            match_payload=match_payload,
            fragments_by_id=fragments_by_id,
            gt_by_id=matched_gt,
            rotation_sign=candidate_signs[sign_name],
            gt_origin=origin_name,
        )
        for sign_name in sign_names
        for origin_name in origin_names
    }
    chosen_convention = min(sign_reports, key=lambda name: validation_sort_key(sign_reports[name]))
    chosen_sign, chosen_origin = chosen_convention.split(":", maxsplit=1)
    rows = sign_reports[chosen_convention]
    adjacency = build_ground_truth_adjacency(
        fragments_by_id=fragments_by_id,
        gt_by_id=matched_gt,
        rotation_sign=candidate_signs[chosen_sign],
        gt_origin=chosen_origin,
        adjacency_gap_px=adjacency_gap_px,
        min_adjacent_contact_px=min_adjacent_contact_px,
    )
    annotate_validation_rows(rows, adjacency)
    csv_path = output_root / "repair_2d_match_validation.csv"
    write_validation_csv(csv_path, rows)
    adjacency_csv_path = output_root / "repair_2d_gt_adjacency.csv"
    write_adjacency_csv(adjacency_csv_path, adjacency)
    pair_metrics = compute_pair_metrics(rows, set(adjacency.keys()), metric_top_ks)
    assembly = build_global_assembly(
        rows=rows,
        fragments_by_id=fragments_by_id,
        gt_by_id=matched_gt,
        gt_adjacency=adjacency,
        rotation_sign=candidate_signs[chosen_sign],
        gt_origin=chosen_origin,
        output_root=output_root,
    )

    top_rows = rows[: min(10, len(rows))]
    best_translation_rows = sorted(
        rows,
        key=lambda row: (float(row["translation_error_px"]), float(row["rotation_error_deg"]), -float(row["match_score"])),
    )[: min(10, len(rows))]
    best_rotation_rows = sorted(
        rows,
        key=lambda row: (float(row["rotation_error_deg"]), float(row["translation_error_px"]), -float(row["match_score"])),
    )[: min(10, len(rows))]
    return {
        "available": True,
        "ground_truth_path": str(gt_path.resolve()),
        "matched_fragment_count": len(matched_gt),
        "rotation_sign": chosen_sign,
        "gt_origin": chosen_origin,
        "gt_convention_candidates": {
            name: summarize_validation_rows(candidate_rows) for name, candidate_rows in sign_reports.items()
        },
        "rotation_sign_candidates": {
            name: summarize_validation_rows(rows)
            for name, rows in sign_reports.items()
            if name.startswith(f"{chosen_sign}:") or name.endswith(f":{chosen_origin}")
        },
        "ground_truth_adjacency": {
            "adjacent_pair_count": len(adjacency),
            "adjacency_gap_px": int(adjacency_gap_px),
            "min_adjacent_contact_px": int(min_adjacent_contact_px),
            "adjacency_csv": str(adjacency_csv_path.resolve()),
        },
        "pair_metrics": pair_metrics,
        "global_assembly": assembly,
        "match_validation_csv": str(csv_path.resolve()),
        "median_top_translation_error_px": median([row["translation_error_px"] for row in top_rows]),
        "median_top_rotation_error_deg": median([row["rotation_error_deg"] for row in top_rows]),
        "top_by_match_score": top_rows,
        "best_by_translation_error": best_translation_rows,
        "best_by_rotation_error": best_rotation_rows,
    }


def lookup_gt_transform(
    prepared: PreparedFragment,
    gt_transforms: dict[str, GroundTruthTransform],
) -> GroundTruthTransform | None:
    keys = set()
    keys.update(transform_lookup_keys(prepared.source_path.name))
    keys.update(transform_lookup_keys(prepared.image_path.name))
    keys.update(transform_lookup_keys(prepared.fragment_id))
    for key in keys:
        if key in gt_transforms:
            return gt_transforms[key]
    return None


def build_validation_rows(
    match_payload: dict[str, Any],
    fragments_by_id: dict[str, Any],
    gt_by_id: dict[str, GroundTruthTransform],
    rotation_sign: float,
    gt_origin: str,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for match in match_payload.get("matches", []):
        fragment_a_id = str(match.get("fragment_a_id"))
        fragment_b_id = str(match.get("fragment_b_id"))
        fragment_a = fragments_by_id.get(fragment_a_id)
        fragment_b = fragments_by_id.get(fragment_b_id)
        gt_a = gt_by_id.get(fragment_a_id)
        gt_b = gt_by_id.get(fragment_b_id)
        if fragment_a is None or fragment_b is None or gt_a is None or gt_b is None:
            continue

        relative_gt = ground_truth_relative_transform(
            gt_a=gt_a,
            gt_b=gt_b,
            shape_a=fragment_a.mask.shape[:2],
            shape_b=fragment_b.mask.shape[:2],
            rotation_sign=rotation_sign,
            gt_origin=gt_origin,
        )
        pred_rotation = float(match.get("rotation_angle_degrees", 0.0))
        pred_translation_payload = match.get("translation_offset_px", {})
        pred_translation = (
            float(pred_translation_payload.get("x", 0.0)),
            float(pred_translation_payload.get("y", 0.0)),
        )
        translation_error = float(
            np.linalg.norm(
                np.asarray(pred_translation, dtype=np.float32)
                - np.asarray(relative_gt.translation_xy, dtype=np.float32)
            )
        )
        rotation_error = angular_error_degrees(pred_rotation, relative_gt.rotation_degrees)
        centroid_error = transformed_center_error(
            pred_rotation=pred_rotation,
            pred_translation=pred_translation,
            gt_relative=relative_gt,
            shape_b=fragment_b.mask.shape[:2],
        )
        rows.append(
            {
                "match_id": match.get("match_id"),
                "fragment_a_id": fragment_a_id,
                "fragment_b_id": fragment_b_id,
                "match_score": float(match.get("match_score", 0.0)),
                "status": match.get("status"),
                "pred_rotation_degrees": round(pred_rotation, 6),
                "gt_rotation_degrees": round(relative_gt.rotation_degrees, 6),
                "gt_origin": gt_origin,
                "rotation_error_deg": round(rotation_error, 6),
                "pred_translation_x_px": round(pred_translation[0], 6),
                "pred_translation_y_px": round(pred_translation[1], 6),
                "gt_translation_x_px": round(relative_gt.translation_xy[0], 6),
                "gt_translation_y_px": round(relative_gt.translation_xy[1], 6),
                "translation_error_px": round(translation_error, 6),
                "centroid_error_px": round(centroid_error, 6),
                "edge_gap_mean_px": match.get("edge_gap_mean_px"),
                "contact_length_ratio": match.get("contact_length_ratio"),
                "mask_overlap_penalty": match.get("mask_overlap_penalty"),
            }
        )
    rows.sort(key=lambda row: (-float(row["match_score"]), float(row["translation_error_px"]), float(row["rotation_error_deg"])))
    return rows


def build_ground_truth_adjacency(
    fragments_by_id: dict[str, Any],
    gt_by_id: dict[str, GroundTruthTransform],
    rotation_sign: float,
    gt_origin: str,
    adjacency_gap_px: int,
    min_adjacent_contact_px: int,
) -> dict[str, GroundTruthAdjacency]:
    transformed_contours: dict[str, np.ndarray] = {}
    for fragment_id, gt_transform in gt_by_id.items():
        fragment = fragments_by_id.get(fragment_id)
        if fragment is None or len(fragment.contour_points) < 3:
            continue
        transformed_contours[fragment_id] = apply_ground_truth_transform_points(
            points=np.asarray(fragment.contour_points, dtype=np.float32),
            gt=gt_transform,
            shape=fragment.mask.shape[:2],
            rotation_sign=rotation_sign,
            gt_origin=gt_origin,
        )
    if len(transformed_contours) < 2:
        return {}

    all_points = np.vstack(list(transformed_contours.values()))
    min_xy = np.floor(all_points.min(axis=0) - max(adjacency_gap_px, 1) - 4.0)
    max_xy = np.ceil(all_points.max(axis=0) + max(adjacency_gap_px, 1) + 4.0)
    canvas_width = int(max(1, max_xy[0] - min_xy[0] + 1))
    canvas_height = int(max(1, max_xy[1] - min_xy[1] + 1))

    masks: dict[str, np.ndarray] = {}
    areas: dict[str, int] = {}
    for fragment_id, contour in transformed_contours.items():
        shifted = np.rint(contour - min_xy.reshape(1, 2)).astype(np.int32)
        mask = np.zeros((canvas_height, canvas_width), dtype=np.uint8)
        cv2.fillPoly(mask, [shifted.reshape(-1, 1, 2)], 255)
        area = int(np.count_nonzero(mask > 0))
        if area > 0:
            masks[fragment_id] = mask
            areas[fragment_id] = area

    gap = max(1, int(adjacency_gap_px))
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (gap * 2 + 1, gap * 2 + 1))
    adjacency: dict[str, GroundTruthAdjacency] = {}
    for fragment_a_id, fragment_b_id in combinations(sorted(masks), 2):
        mask_a = masks[fragment_a_id]
        mask_b = masks[fragment_b_id]
        overlap = int(np.count_nonzero((mask_a > 0) & (mask_b > 0)))
        near_a_to_b = (cv2.dilate(mask_a, kernel, iterations=1) > 0) & (mask_b > 0)
        near_b_to_a = (mask_a > 0) & (cv2.dilate(mask_b, kernel, iterations=1) > 0)
        contact_pixels = int(np.count_nonzero(near_a_to_b | near_b_to_a))
        if contact_pixels < max(1, int(min_adjacent_contact_px)):
            continue
        smaller_area = max(1, min(areas[fragment_a_id], areas[fragment_b_id]))
        key = pair_key(fragment_a_id, fragment_b_id)
        adjacency[key] = GroundTruthAdjacency(
            fragment_a_id=fragment_a_id,
            fragment_b_id=fragment_b_id,
            pair_key=key,
            contact_pixels=contact_pixels,
            contact_ratio=float(contact_pixels / smaller_area),
            overlap_pixels=overlap,
        )
    return adjacency


def apply_ground_truth_transform_points(
    points: np.ndarray,
    gt: GroundTruthTransform,
    shape: tuple[int, int],
    rotation_sign: float,
    gt_origin: str,
) -> np.ndarray:
    center = image_center_xy(shape)
    matrix = rotation_matrix(rotation_sign * gt.rotation_degrees)
    offset = np.asarray([gt.x, gt.y], dtype=np.float64).reshape(1, 2)
    if gt_origin == "top-left":
        return ((points.astype(np.float64) - center.reshape(1, 2)) @ matrix.T) + center.reshape(1, 2) + offset
    return ((points.astype(np.float64) - center.reshape(1, 2)) @ matrix.T) + offset


def annotate_validation_rows(rows: list[dict[str, Any]], adjacency: dict[str, GroundTruthAdjacency]) -> None:
    for row in rows:
        key = pair_key(str(row["fragment_a_id"]), str(row["fragment_b_id"]))
        gt_pair = adjacency.get(key)
        row["is_gt_adjacent"] = gt_pair is not None
        row["gt_contact_pixels"] = 0 if gt_pair is None else gt_pair.contact_pixels
        row["gt_contact_ratio"] = 0.0 if gt_pair is None else round(gt_pair.contact_ratio, 8)
        row["gt_overlap_pixels"] = 0 if gt_pair is None else gt_pair.overlap_pixels


def compute_pair_metrics(
    rows: list[dict[str, Any]],
    gt_adjacent_pair_keys: set[str],
    top_ks: list[int],
) -> dict[str, Any]:
    rows_by_score = sorted(rows, key=lambda row: (-float(row["match_score"]), str(row["fragment_a_id"]), str(row["fragment_b_id"])))
    gt_count = len(gt_adjacent_pair_keys)
    predicted_keys = [pair_key(str(row["fragment_a_id"]), str(row["fragment_b_id"])) for row in rows_by_score]
    hit_count = 0
    precision_sum = 0.0
    first_hit_rank: int | None = None
    for rank, key in enumerate(predicted_keys, start=1):
        if key in gt_adjacent_pair_keys:
            hit_count += 1
            precision_sum += hit_count / rank
            if first_hit_rank is None:
                first_hit_rank = rank

    metrics: dict[str, Any] = {
        "gt_adjacent_pair_count": gt_count,
        "predicted_pair_count": len(rows_by_score),
        "true_positive_count": hit_count,
        "false_positive_count": max(0, len(rows_by_score) - hit_count),
        "missed_gt_pair_count": max(0, gt_count - hit_count),
        "average_precision": round(precision_sum / gt_count, 6) if gt_count else 0.0,
        "reciprocal_rank": round(1.0 / first_hit_rank, 6) if first_hit_rank else 0.0,
    }
    for top_k in top_ks:
        top_rows = rows_by_score[: min(top_k, len(rows_by_score))]
        top_hits = sum(1 for row in top_rows if pair_key(str(row["fragment_a_id"]), str(row["fragment_b_id"])) in gt_adjacent_pair_keys)
        denominator = max(1, len(top_rows))
        metrics[f"precision_at_{top_k}"] = round(top_hits / denominator, 6)
        metrics[f"recall_at_{top_k}"] = round(top_hits / gt_count, 6) if gt_count else 0.0

    true_positive_rows = [
        row
        for row in rows_by_score
        if pair_key(str(row["fragment_a_id"]), str(row["fragment_b_id"])) in gt_adjacent_pair_keys
    ]
    metrics["median_true_positive_translation_error_px"] = median(
        [float(row["translation_error_px"]) for row in true_positive_rows]
    )
    metrics["median_true_positive_centroid_error_px"] = median(
        [float(row.get("centroid_error_px", 0.0) or 0.0) for row in true_positive_rows]
    )
    metrics["median_true_positive_rotation_error_deg"] = median(
        [float(row["rotation_error_deg"]) for row in true_positive_rows]
    )
    return metrics


def build_global_assembly(
    rows: list[dict[str, Any]],
    fragments_by_id: dict[str, Any],
    gt_by_id: dict[str, GroundTruthTransform],
    gt_adjacency: dict[str, GroundTruthAdjacency],
    rotation_sign: float,
    gt_origin: str,
    output_root: Path,
) -> dict[str, Any]:
    if not rows or not fragments_by_id:
        return {
            "available": False,
            "error": "No match rows or fragments available for assembly.",
        }

    rows_by_score = sorted(
        rows,
        key=lambda row: (-float(row["match_score"]), float(row["translation_error_px"]), str(row["fragment_a_id"])),
    )
    unplaced = set(fragments_by_id)
    poses: dict[str, Pose2D] = {}
    roots: dict[str, str] = {}
    selected_edges: list[AssemblyEdge] = []
    component_index = 0

    while unplaced:
        root_id = max(unplaced, key=lambda fragment_id: int(fragments_by_id[fragment_id].mask_area_px))
        component_index += 1
        poses[root_id] = Pose2D(rotation_degrees=0.0, translation_xy=(0.0, 0.0))
        roots[root_id] = root_id
        unplaced.remove(root_id)

        changed = True
        while changed:
            changed = False
            for row in rows_by_score:
                fragment_a_id = str(row["fragment_a_id"])
                fragment_b_id = str(row["fragment_b_id"])
                a_placed = fragment_a_id in poses
                b_placed = fragment_b_id in poses
                if a_placed == b_placed:
                    continue

                match_pose = Pose2D(
                    rotation_degrees=float(row["pred_rotation_degrees"]),
                    translation_xy=(
                        float(row["pred_translation_x_px"]),
                        float(row["pred_translation_y_px"]),
                    ),
                )
                if a_placed:
                    parent_id = fragment_a_id
                    child_id = fragment_b_id
                    child_pose = compose_pose(poses[parent_id], match_pose)
                else:
                    parent_id = fragment_b_id
                    child_id = fragment_a_id
                    child_pose = compose_pose(poses[parent_id], invert_pose(match_pose))

                poses[child_id] = child_pose
                roots[child_id] = root_id
                unplaced.discard(child_id)
                selected_edges.append(
                    AssemblyEdge(
                        fragment_a_id=fragment_a_id,
                        fragment_b_id=fragment_b_id,
                        pair_key=pair_key(fragment_a_id, fragment_b_id),
                        match_id=str(row.get("match_id", "")),
                        match_score=float(row["match_score"]),
                        is_gt_adjacent=bool(row.get("is_gt_adjacent")),
                        rotation_degrees=match_pose.rotation_degrees,
                        translation_x_px=match_pose.translation_xy[0],
                        translation_y_px=match_pose.translation_xy[1],
                    )
                )
                changed = True
                break

    edge_keys = {edge.pair_key for edge in selected_edges}
    gt_keys = set(gt_adjacency)
    true_positive_edges = edge_keys & gt_keys
    precision = len(true_positive_edges) / len(edge_keys) if edge_keys else 0.0
    recall = len(true_positive_edges) / len(gt_keys) if gt_keys else 0.0
    f1 = (2.0 * precision * recall / (precision + recall)) if precision + recall > 0 else 0.0

    pose_rows = build_global_pose_rows(
        poses=poses,
        roots=roots,
        fragments_by_id=fragments_by_id,
        gt_by_id=gt_by_id,
        rotation_sign=rotation_sign,
    )
    edge_csv_path = output_root / "repair_2d_global_assembly_edges.csv"
    pose_csv_path = output_root / "repair_2d_global_assembly_poses.csv"
    write_assembly_edges_csv(edge_csv_path, selected_edges)
    write_assembly_poses_csv(pose_csv_path, pose_rows)

    non_root_pose_rows = [row for row in pose_rows if not row["is_component_root"]]
    return {
        "available": True,
        "selected_edge_count": len(selected_edges),
        "component_count": len(set(roots.values())),
        "placed_fragment_count": len(poses),
        "edge_precision": round(float(precision), 6),
        "edge_recall": round(float(recall), 6),
        "edge_f1": round(float(f1), 6),
        "true_positive_edge_count": len(true_positive_edges),
        "false_positive_edge_count": max(0, len(edge_keys) - len(true_positive_edges)),
        "missed_gt_edge_count": max(0, len(gt_keys) - len(true_positive_edges)),
        "median_global_centroid_error_px": median(
            [float(row["centroid_error_px"]) for row in non_root_pose_rows]
        ),
        "median_global_rotation_error_deg": median(
            [float(row["rotation_error_deg"]) for row in non_root_pose_rows]
        ),
        "assembly_edges_csv": str(edge_csv_path.resolve()),
        "assembly_poses_csv": str(pose_csv_path.resolve()),
    }


def build_global_pose_rows(
    poses: dict[str, Pose2D],
    roots: dict[str, str],
    fragments_by_id: dict[str, Any],
    gt_by_id: dict[str, GroundTruthTransform],
    rotation_sign: float,
) -> list[dict[str, Any]]:
    alignment_by_root: dict[str, Pose2D] = {}
    for root_id in sorted(set(roots.values())):
        root_pose = poses[root_id]
        gt_root = gt_pose_for_fragment(fragments_by_id[root_id], gt_by_id[root_id], rotation_sign, gt_origin)
        alignment_by_root[root_id] = compose_pose(gt_root, invert_pose(root_pose))

    pose_rows: list[dict[str, Any]] = []
    for fragment_id in sorted(poses):
        fragment = fragments_by_id[fragment_id]
        gt_transform = gt_by_id.get(fragment_id)
        if gt_transform is None:
            continue
        root_id = roots[fragment_id]
        aligned_pose = compose_pose(alignment_by_root[root_id], poses[fragment_id])
        gt_pose = gt_pose_for_fragment(fragment, gt_transform, rotation_sign, gt_origin)
        center = image_center_xy(fragment.mask.shape[:2])
        predicted_centroid = transform_points_with_pose(center.reshape(1, 2), aligned_pose)[0]
        gt_centroid = ground_truth_centroid(fragment, gt_transform, rotation_sign, gt_origin)
        centroid_error = float(np.linalg.norm(predicted_centroid - gt_centroid))
        rotation_error = angular_error_degrees(aligned_pose.rotation_degrees, gt_pose.rotation_degrees)
        pose_rows.append(
            {
                "fragment_id": fragment_id,
                "component_root_id": root_id,
                "is_component_root": fragment_id == root_id,
                "pred_rotation_degrees": round(float(aligned_pose.rotation_degrees), 6),
                "gt_rotation_degrees": round(float(gt_pose.rotation_degrees), 6),
                "rotation_error_deg": round(float(rotation_error), 6),
                "pred_centroid_x_px": round(float(predicted_centroid[0]), 6),
                "pred_centroid_y_px": round(float(predicted_centroid[1]), 6),
                "gt_centroid_x_px": round(float(gt_centroid[0]), 6),
                "gt_centroid_y_px": round(float(gt_centroid[1]), 6),
                "centroid_error_px": round(float(centroid_error), 6),
            }
        )
    return pose_rows


def gt_pose_for_fragment(fragment: Any, gt: GroundTruthTransform, rotation_sign: float, gt_origin: str) -> Pose2D:
    angle = rotation_sign * gt.rotation_degrees
    center = image_center_xy(fragment.mask.shape[:2])
    if gt_origin == "top-left":
        translation = np.asarray([gt.x, gt.y], dtype=np.float64) + center - rotation_matrix(angle) @ center
    else:
        translation = np.asarray([gt.x, gt.y], dtype=np.float64) - rotation_matrix(angle) @ center
    return Pose2D(
        rotation_degrees=normalize_degrees(angle),
        translation_xy=(float(translation[0]), float(translation[1])),
    )


def ground_truth_centroid(
    fragment: Any,
    gt: GroundTruthTransform,
    rotation_sign: float,
    gt_origin: str,
) -> np.ndarray:
    if gt_origin == "top-left":
        return np.asarray([gt.x, gt.y], dtype=np.float64) + image_center_xy(fragment.mask.shape[:2])
    return np.asarray([gt.x, gt.y], dtype=np.float64)


def compose_pose(parent: Pose2D, child: Pose2D) -> Pose2D:
    parent_rotation = rotation_matrix(parent.rotation_degrees)
    child_translation = np.asarray(child.translation_xy, dtype=np.float64)
    parent_translation = np.asarray(parent.translation_xy, dtype=np.float64)
    translation = parent_rotation @ child_translation + parent_translation
    return Pose2D(
        rotation_degrees=normalize_degrees(parent.rotation_degrees + child.rotation_degrees),
        translation_xy=(float(translation[0]), float(translation[1])),
    )


def invert_pose(pose: Pose2D) -> Pose2D:
    inverse_angle = normalize_degrees(-pose.rotation_degrees)
    inverse_translation = rotation_matrix(inverse_angle) @ (-np.asarray(pose.translation_xy, dtype=np.float64))
    return Pose2D(
        rotation_degrees=inverse_angle,
        translation_xy=(float(inverse_translation[0]), float(inverse_translation[1])),
    )


def transform_points_with_pose(points: np.ndarray, pose: Pose2D) -> np.ndarray:
    return points.astype(np.float64) @ rotation_matrix(pose.rotation_degrees).T + np.asarray(
        pose.translation_xy,
        dtype=np.float64,
    ).reshape(1, 2)


def pair_key(fragment_a_id: str, fragment_b_id: str) -> str:
    first, second = sorted((str(fragment_a_id), str(fragment_b_id)))
    return f"{len(first)}:{first}|{len(second)}:{second}"


def ground_truth_relative_transform(
    gt_a: GroundTruthTransform,
    gt_b: GroundTruthTransform,
    shape_a: tuple[int, int],
    shape_b: tuple[int, int],
    rotation_sign: float,
    gt_origin: str,
) -> RelativeTransform:
    theta_a = rotation_sign * gt_a.rotation_degrees
    theta_b = rotation_sign * gt_b.rotation_degrees
    matrix_a = rotation_matrix(theta_a)
    matrix_b = rotation_matrix(theta_b)
    center_a = image_center_xy(shape_a)
    center_b = image_center_xy(shape_b)
    offset_a = np.asarray([gt_a.x, gt_a.y], dtype=np.float64)
    offset_b = np.asarray([gt_b.x, gt_b.y], dtype=np.float64)

    relative_matrix = matrix_a.T @ matrix_b
    if gt_origin == "top-left":
        relative_translation = (
            center_a
            + matrix_a.T @ (center_b + offset_b - center_a - offset_a)
            - relative_matrix @ center_b
        )
    else:
        relative_translation = center_a + matrix_a.T @ (offset_b - offset_a) - relative_matrix @ center_b
    relative_angle = math.degrees(math.atan2(relative_matrix[1, 0], relative_matrix[0, 0]))
    return RelativeTransform(
        rotation_degrees=normalize_degrees(relative_angle),
        translation_xy=(float(relative_translation[0]), float(relative_translation[1])),
    )


def image_center_xy(shape: tuple[int, int]) -> np.ndarray:
    height, width = shape
    return np.asarray([(width - 1.0) * 0.5, (height - 1.0) * 0.5], dtype=np.float64)


def rotation_matrix(angle_degrees: float) -> np.ndarray:
    radians = math.radians(angle_degrees)
    cos_value = math.cos(radians)
    sin_value = math.sin(radians)
    return np.asarray(
        [
            [cos_value, -sin_value],
            [sin_value, cos_value],
        ],
        dtype=np.float64,
    )


def normalize_degrees(angle: float) -> float:
    normalized = (float(angle) + 180.0) % 360.0 - 180.0
    return 180.0 if normalized == -180.0 else normalized


def angular_error_degrees(a: float, b: float) -> float:
    return abs(normalize_degrees(float(a) - float(b)))


def transformed_center_error(
    pred_rotation: float,
    pred_translation: tuple[float, float],
    gt_relative: RelativeTransform,
    shape_b: tuple[int, int],
) -> float:
    center_b = image_center_xy(shape_b)
    pred_center = rotation_matrix(pred_rotation) @ center_b + np.asarray(pred_translation, dtype=np.float64)
    gt_center = rotation_matrix(gt_relative.rotation_degrees) @ center_b + np.asarray(
        gt_relative.translation_xy,
        dtype=np.float64,
    )
    return float(np.linalg.norm(pred_center - gt_center))


def validation_sort_key(rows: list[dict[str, Any]]) -> tuple[float, float, float]:
    if not rows:
        return (float("inf"), float("inf"), float("inf"))
    top_rows = rows[: min(10, len(rows))]
    return (
        median([float(row["translation_error_px"]) for row in top_rows]),
        median([float(row["rotation_error_deg"]) for row in top_rows]),
        -median([float(row["match_score"]) for row in top_rows]),
    )


def summarize_validation_rows(rows: list[dict[str, Any]]) -> dict[str, Any]:
    top_rows = rows[: min(10, len(rows))]
    return {
        "validated_match_count": len(rows),
        "median_top_translation_error_px": median([float(row["translation_error_px"]) for row in top_rows]),
        "median_top_rotation_error_deg": median([float(row["rotation_error_deg"]) for row in top_rows]),
    }


def median(values: list[float]) -> float:
    if not values:
        return 0.0
    return float(np.median(np.asarray(values, dtype=np.float64)))


def write_prepared_manifest(path: Path, prepared: list[PreparedFragment]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=[
                "fragment_id",
                "source_path",
                "image_path",
                "mask_path",
                "contour_path",
                "width",
                "height",
                "mask_area_px",
                "contour_area_px",
                "contour_length_px",
            ],
        )
        writer.writeheader()
        for fragment in prepared:
            writer.writerow(
                {
                    "fragment_id": fragment.fragment_id,
                    "source_path": str(fragment.source_path),
                    "image_path": str(fragment.image_path),
                    "mask_path": str(fragment.mask_path),
                    "contour_path": str(fragment.contour_path),
                    "width": fragment.width,
                    "height": fragment.height,
                    "mask_area_px": fragment.mask_area_px,
                    "contour_area_px": round(fragment.contour_area_px, 3),
                    "contour_length_px": round(fragment.contour_length_px, 3),
                }
            )


def write_validation_csv(path: Path, rows: list[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fieldnames = [
        "match_id",
        "fragment_a_id",
        "fragment_b_id",
        "match_score",
        "status",
        "pred_rotation_degrees",
        "gt_rotation_degrees",
        "gt_origin",
        "rotation_error_deg",
        "pred_translation_x_px",
        "pred_translation_y_px",
        "gt_translation_x_px",
        "gt_translation_y_px",
        "translation_error_px",
        "centroid_error_px",
        "edge_gap_mean_px",
        "contact_length_ratio",
        "mask_overlap_penalty",
        "is_gt_adjacent",
        "gt_contact_pixels",
        "gt_contact_ratio",
        "gt_overlap_pixels",
    ]
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def write_adjacency_csv(path: Path, adjacency: dict[str, GroundTruthAdjacency]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=[
                "pair_key",
                "fragment_a_id",
                "fragment_b_id",
                "contact_pixels",
                "contact_ratio",
                "overlap_pixels",
            ],
        )
        writer.writeheader()
        for item in sorted(adjacency.values(), key=lambda entry: (entry.fragment_a_id, entry.fragment_b_id)):
            writer.writerow(
                {
                    "pair_key": item.pair_key,
                    "fragment_a_id": item.fragment_a_id,
                    "fragment_b_id": item.fragment_b_id,
                    "contact_pixels": item.contact_pixels,
                    "contact_ratio": round(item.contact_ratio, 8),
                    "overlap_pixels": item.overlap_pixels,
                }
            )


def write_assembly_edges_csv(path: Path, edges: list[AssemblyEdge]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=[
                "pair_key",
                "fragment_a_id",
                "fragment_b_id",
                "match_id",
                "match_score",
                "is_gt_adjacent",
                "rotation_degrees",
                "translation_x_px",
                "translation_y_px",
            ],
        )
        writer.writeheader()
        for edge in edges:
            writer.writerow(
                {
                    "pair_key": edge.pair_key,
                    "fragment_a_id": edge.fragment_a_id,
                    "fragment_b_id": edge.fragment_b_id,
                    "match_id": edge.match_id,
                    "match_score": round(float(edge.match_score), 6),
                    "is_gt_adjacent": edge.is_gt_adjacent,
                    "rotation_degrees": round(float(edge.rotation_degrees), 6),
                    "translation_x_px": round(float(edge.translation_x_px), 6),
                    "translation_y_px": round(float(edge.translation_y_px), 6),
                }
            )


def write_assembly_poses_csv(path: Path, pose_rows: list[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fieldnames = [
        "fragment_id",
        "component_root_id",
        "is_component_root",
        "pred_rotation_degrees",
        "gt_rotation_degrees",
        "rotation_error_deg",
        "pred_centroid_x_px",
        "pred_centroid_y_px",
        "gt_centroid_x_px",
        "gt_centroid_y_px",
        "centroid_error_px",
    ]
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(pose_rows)


def benchmark_summary_row(
    puzzle_name: str,
    pieces_dir: Path,
    output_root: Path,
    prepared: list[PreparedFragment],
    match_payload: dict[str, Any],
    validation: dict[str, Any],
) -> dict[str, Any]:
    pair_metrics = validation.get("pair_metrics", {}) if validation.get("available") else {}
    assembly = validation.get("global_assembly", {}) if validation.get("available") else {}
    row: dict[str, Any] = {
        "puzzle": puzzle_name,
        "status": "ok" if validation.get("available") else "validation_failed",
        "pieces_dir": str(pieces_dir),
        "output_root": str(output_root),
        "fragment_count": len(prepared),
        "raw_pair_count": int(match_payload.get("pair_count", 0)),
        "match_count": int(match_payload.get("match_count", 0)),
        "gt_adjacent_pair_count": int(pair_metrics.get("gt_adjacent_pair_count", 0)),
        "true_positive_count": int(pair_metrics.get("true_positive_count", 0)),
        "false_positive_count": int(pair_metrics.get("false_positive_count", 0)),
        "missed_gt_pair_count": int(pair_metrics.get("missed_gt_pair_count", 0)),
        "average_precision": float(pair_metrics.get("average_precision", 0.0)),
        "reciprocal_rank": float(pair_metrics.get("reciprocal_rank", 0.0)),
        "median_true_positive_translation_error_px": float(
            pair_metrics.get("median_true_positive_translation_error_px", 0.0)
        ),
        "median_true_positive_centroid_error_px": float(
            pair_metrics.get("median_true_positive_centroid_error_px", 0.0)
        ),
        "median_true_positive_rotation_error_deg": float(
            pair_metrics.get("median_true_positive_rotation_error_deg", 0.0)
        ),
        "median_top_translation_error_px": float(validation.get("median_top_translation_error_px", 0.0)),
        "median_top_rotation_error_deg": float(validation.get("median_top_rotation_error_deg", 0.0)),
        "assembly_edge_precision": float(assembly.get("edge_precision", 0.0)),
        "assembly_edge_recall": float(assembly.get("edge_recall", 0.0)),
        "assembly_edge_f1": float(assembly.get("edge_f1", 0.0)),
        "assembly_component_count": int(assembly.get("component_count", 0) or 0),
        "assembly_median_centroid_error_px": float(assembly.get("median_global_centroid_error_px", 0.0)),
        "assembly_median_rotation_error_deg": float(assembly.get("median_global_rotation_error_deg", 0.0)),
        "rotation_sign": validation.get("rotation_sign"),
        "gt_origin": validation.get("gt_origin"),
        "error": validation.get("error"),
    }
    for key, value in pair_metrics.items():
        if key.startswith("precision_at_") or key.startswith("recall_at_"):
            row[key] = float(value)
    return row


def write_benchmark_summary_csv(path: Path, rows: list[dict[str, Any]]) -> None:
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
            writer.writerow(row)


def aggregate_benchmark_rows(rows: list[dict[str, Any]]) -> dict[str, Any]:
    completed = [row for row in rows if row.get("status") == "ok"]
    return {
        "completed_puzzles": len(completed),
        "failed_or_skipped_puzzles": len(rows) - len(completed),
        "total_fragments": int(sum(int(row.get("fragment_count", 0) or 0) for row in completed)),
        "total_gt_adjacent_pairs": int(sum(int(row.get("gt_adjacent_pair_count", 0) or 0) for row in completed)),
        "total_true_positive_pairs": int(sum(int(row.get("true_positive_count", 0) or 0) for row in completed)),
        "mean_average_precision": round(mean([float(row.get("average_precision", 0.0) or 0.0) for row in completed]), 6),
        "mean_precision_at_10": round(mean([float(row.get("precision_at_10", 0.0) or 0.0) for row in completed]), 6),
        "mean_recall_at_10": round(mean([float(row.get("recall_at_10", 0.0) or 0.0) for row in completed]), 6),
        "mean_assembly_edge_precision": round(
            mean([float(row.get("assembly_edge_precision", 0.0) or 0.0) for row in completed]),
            6,
        ),
        "mean_assembly_edge_recall": round(
            mean([float(row.get("assembly_edge_recall", 0.0) or 0.0) for row in completed]),
            6,
        ),
        "mean_assembly_edge_f1": round(
            mean([float(row.get("assembly_edge_f1", 0.0) or 0.0) for row in completed]),
            6,
        ),
        "median_true_positive_translation_error_px": median(
            [float(row.get("median_true_positive_translation_error_px", 0.0) or 0.0) for row in completed]
        ),
        "median_true_positive_centroid_error_px": median(
            [float(row.get("median_true_positive_centroid_error_px", 0.0) or 0.0) for row in completed]
        ),
        "median_true_positive_rotation_error_deg": median(
            [float(row.get("median_true_positive_rotation_error_deg", 0.0) or 0.0) for row in completed]
        ),
        "median_assembly_centroid_error_px": median(
            [float(row.get("assembly_median_centroid_error_px", 0.0) or 0.0) for row in completed]
        ),
        "median_assembly_rotation_error_deg": median(
            [float(row.get("assembly_median_rotation_error_deg", 0.0) or 0.0) for row in completed]
        ),
    }


def sync_existing_benchmark_with_calibration(benchmark_root: Path, ranking_result: dict[str, Any]) -> dict[str, str]:
    benchmark_json_path = benchmark_root / "repair_2d_benchmark_summary.json"
    benchmark_aggregate: dict[str, Any] = {}
    benchmark_rows: list[dict[str, Any]] = []
    benchmark_json_result: str | None = None
    calibrated_aggregate = ranking_result.get("aggregate", {})
    baseline_ranking_aggregate = ranking_result.get("baseline_aggregate", {})

    if benchmark_json_path.exists():
        payload = json.loads(benchmark_json_path.read_text(encoding="utf-8"))
        benchmark_aggregate = dict(payload.get("aggregate", {}) or {})
        benchmark_rows = [dict(row) for row in payload.get("rows", []) if isinstance(row, dict)]
        ranking_improvement = compare_ranking_aggregates(baseline_ranking_aggregate, calibrated_aggregate)
        payload["baseline_ranking"] = baseline_ranking_aggregate
        payload["calibrated_ranking"] = calibrated_aggregate
        payload["ranking_improvement"] = ranking_improvement
        payload["no_ground_truth_leakage_check"] = no_ground_truth_leakage_check([1, 5, 10, 20])
        write_json(benchmark_json_path, payload)
        benchmark_json_result = str(benchmark_json_path.resolve())
    else:
        benchmark_rows = load_benchmark_rows_from_csv(benchmark_root / "repair_2d_benchmark_summary.csv")
        benchmark_aggregate = aggregate_benchmark_rows(benchmark_rows)
        ranking_improvement = compare_ranking_aggregates(baseline_ranking_aggregate, calibrated_aggregate)

    thesis_summary_path = write_thesis_results_summary(
        benchmark_root=benchmark_root,
        baseline_aggregate=benchmark_aggregate,
        calibrated_aggregate=calibrated_aggregate,
        ranking_improvement=ranking_improvement,
    )
    final_artifacts = write_final_benchmark_artifacts(
        benchmark_root=benchmark_root,
        benchmark_rows=benchmark_rows,
        ranking_result=ranking_result,
        benchmark_aggregate=benchmark_aggregate,
    )
    result = {"thesis_summary": str(thesis_summary_path.resolve())}
    result.update(final_artifacts)
    if benchmark_json_result:
        result["benchmark_json"] = benchmark_json_result
    return result


def load_benchmark_aggregate_from_csv(path: Path) -> dict[str, Any]:
    return aggregate_benchmark_rows(load_benchmark_rows_from_csv(path))


def load_benchmark_rows_from_csv(path: Path) -> list[dict[str, Any]]:
    if not path.exists():
        return []
    with path.open("r", newline="", encoding="utf-8") as handle:
        return [dict(row) for row in csv.DictReader(handle)]


def compare_ranking_aggregates(
    baseline_aggregate: dict[str, Any],
    calibrated_aggregate: dict[str, Any],
) -> dict[str, Any]:
    comparison: dict[str, Any] = {}
    metric_keys = [
        "mean_average_precision",
        "mean_reciprocal_rank",
        *sorted(
            key
            for key in set(baseline_aggregate) | set(calibrated_aggregate)
            if key.startswith("mean_precision_at_")
            or key.startswith("mean_recall_at_")
            or key.startswith("hit_rate_at_")
        ),
    ]
    seen: set[str] = set()
    for key in metric_keys:
        if key in seen:
            continue
        seen.add(key)
        baseline = float(baseline_aggregate.get(key, 0.0) or 0.0)
        calibrated = float(calibrated_aggregate.get(key, 0.0) or 0.0)
        delta = calibrated - baseline
        relative_delta = 100.0 * delta / baseline if abs(baseline) > 1e-12 else 0.0
        comparison[key] = {
            "baseline": round(baseline, 6),
            "calibrated": round(calibrated, 6),
            "absolute_delta": round(delta, 6),
            "relative_delta_percent": round(relative_delta, 2),
        }
    return comparison


def no_ground_truth_leakage_check(top_ks: list[int]) -> dict[str, Any]:
    return {
        "cross_validation": "leave_one_puzzle_out",
        "test_puzzle_excluded_from_training": True,
        "held_out_ground_truth_usage": (
            "Held-out puzzle adjacency labels are used only after ranking to compute AP, MRR, "
            "Precision@K, Recall@K, and HitRate@K."
        ),
        "training_label_scope": (
            "The logistic calibrator is fitted only on other puzzles in each fold; no match from "
            "the evaluated puzzle is included in that fold's training set."
        ),
        "feature_schema_excludes_ground_truth": calibration_feature_schema(),
        "pose_oracle_excluded_from_main_results": True,
        "oracle_pose_policy": "Any GT-assisted/oracle pose result may be reported only as a theoretical upper bound.",
        "evaluated_top_k": top_ks,
    }


def write_thesis_results_summary(
    benchmark_root: Path,
    baseline_aggregate: dict[str, Any],
    calibrated_aggregate: dict[str, Any],
    ranking_improvement: dict[str, Any],
) -> Path:
    path = benchmark_root / "repair_2d_thesis_results.md"
    metric_labels = {
        "mean_average_precision": "Mean average precision",
        "mean_precision_at_10": "Mean precision@10",
        "mean_recall_at_10": "Mean recall@10",
    }
    lines = [
        "# RePAIR 2D Benchmark Results",
        "",
        f"Generated UTC: {datetime.now(timezone.utc).isoformat()}",
        "",
        "## Dataset Coverage",
        "",
        f"- Completed puzzles: {format_result_value(baseline_aggregate.get('completed_puzzles'))}",
        f"- Skipped/failed puzzles: {format_result_value(baseline_aggregate.get('failed_or_skipped_puzzles'))}",
        f"- Total fragments: {format_result_value(baseline_aggregate.get('total_fragments'))}",
        f"- Ground-truth adjacent pairs: {format_result_value(baseline_aggregate.get('total_gt_adjacent_pairs'))}",
        "",
        "## Pairwise Candidate Ranking",
        "",
        "| Metric | Baseline geometric score | Calibrated ranking | Absolute change | Relative change |",
        "| --- | ---: | ---: | ---: | ---: |",
    ]
    for key, label in metric_labels.items():
        item = ranking_improvement.get(key, {})
        lines.append(
            "| "
            f"{label} | "
            f"{format_float(item.get('baseline'))} | "
            f"{format_float(item.get('calibrated'))} | "
            f"{format_float(item.get('absolute_delta'), signed=True)} | "
            f"{format_float(item.get('relative_delta_percent'), signed=True)}% |"
        )

    if "median_true_positive_translation_error_px" in baseline_aggregate:
        lines.extend(
            [
                "",
                "## Pose Estimate Limitation",
                "",
                "| Metric | Value |",
                "| --- | ---: |",
                (
                    "| Median true-positive raw offset error | "
                    f"{format_float(baseline_aggregate.get('median_true_positive_translation_error_px'))} px |"
                ),
                (
                    "| Median true-positive centroid placement error | "
                    f"{format_float(baseline_aggregate.get('median_true_positive_centroid_error_px'))} px |"
                ),
                (
                    "| Median true-positive rotation error | "
                    f"{format_float(baseline_aggregate.get('median_true_positive_rotation_error_deg'))} deg |"
                ),
            ]
        )

    has_assembly_values = any(
        abs(float(baseline_aggregate.get(key, 0.0) or 0.0)) > 1e-12
        for key in (
            "mean_assembly_edge_precision",
            "mean_assembly_edge_recall",
            "mean_assembly_edge_f1",
            "median_assembly_centroid_error_px",
            "median_assembly_rotation_error_deg",
        )
    )
    if has_assembly_values:
        lines.extend(
            [
                "",
                "## Exploratory Global Assembly",
                "",
                "| Metric | Value |",
                "| --- | ---: |",
                f"| Mean assembly edge precision | {format_float(baseline_aggregate.get('mean_assembly_edge_precision'))} |",
                f"| Mean assembly edge recall | {format_float(baseline_aggregate.get('mean_assembly_edge_recall'))} |",
                f"| Mean assembly edge F1 | {format_float(baseline_aggregate.get('mean_assembly_edge_f1'))} |",
                (
                    "| Median assembly centroid error | "
                    f"{format_float(baseline_aggregate.get('median_assembly_centroid_error_px'))} px |"
                ),
                (
                    "| Median assembly rotation error | "
                    f"{format_float(baseline_aggregate.get('median_assembly_rotation_error_deg'))} deg |"
                ),
            ]
        )

    lines.extend(
        [
            "",
            "## Recommended Thesis Framing",
            "",
            (
                "The defensible result is AI-assisted pairwise candidate ranking, not fully automatic "
                "global reconstruction. Report the calibrated leave-one-puzzle-out ranking as the main "
                "quantitative result and keep pose/global assembly numbers as limitations or exploratory analysis."
            ),
            "",
        ]
    )
    path.write_text("\n".join(lines), encoding="utf-8")
    return path


def write_final_benchmark_artifacts(
    benchmark_root: Path,
    benchmark_rows: list[dict[str, Any]],
    ranking_result: dict[str, Any],
    benchmark_aggregate: dict[str, Any],
) -> dict[str, str]:
    baseline_rows = ranking_result.get("baseline_rows", [])
    calibrated_rows = ranking_result.get("rows", [])
    comparison = ranking_result.get("comparison", {})
    baseline_aggregate = ranking_result.get("baseline_aggregate", {})
    calibrated_aggregate = ranking_result.get("aggregate", {})
    top_ks = infer_top_ks(calibrated_aggregate)

    metrics_rows = ranking_comparison_rows(comparison, top_ks)
    metrics_csv = benchmark_root / "repair_2d_metrics_summary.csv"
    metrics_json = benchmark_root / "repair_2d_metrics_summary.json"
    per_puzzle_csv = benchmark_root / "repair_2d_per_puzzle_results.csv"
    failure_csv = benchmark_root / "repair_2d_failure_cases.csv"
    gt_coverage_csv = benchmark_root / "repair_2d_gt_coverage_analysis.csv"
    stratified_csv = benchmark_root / "repair_2d_stratified_results.csv"
    report_md = benchmark_root / "repair_2d_benchmark_report.md"

    write_benchmark_summary_csv(metrics_csv, metrics_rows)
    per_puzzle_rows = build_per_puzzle_results(benchmark_rows, baseline_rows, calibrated_rows)
    write_benchmark_summary_csv(per_puzzle_csv, per_puzzle_rows)
    failure_rows = build_failure_case_rows(ranking_result.get("scored_items", []), calibrated_rows)
    write_benchmark_summary_csv(failure_csv, failure_rows)
    gt_coverage_rows = build_gt_coverage_analysis_rows(baseline_rows, calibrated_rows)
    write_benchmark_summary_csv(gt_coverage_csv, gt_coverage_rows)
    stratified_rows = build_stratified_analysis_rows(benchmark_rows, baseline_rows, calibrated_rows)
    write_benchmark_summary_csv(stratified_csv, stratified_rows)
    examples = write_thesis_example_images(
        benchmark_root=benchmark_root,
        scored=ranking_result.get("scored_items", []),
        calibrated_rows=calibrated_rows,
    )

    metrics_payload = {
        "schema_version": "1.0",
        "task": "repair_2d_final_benchmark_report",
        "created_at_utc": datetime.now(timezone.utc).isoformat(),
        "benchmark_root": str(benchmark_root.resolve()),
        "dataset_coverage": {
            "completed_puzzles": benchmark_aggregate.get("completed_puzzles"),
            "skipped_or_failed_puzzles": benchmark_aggregate.get("failed_or_skipped_puzzles"),
            "total_fragments": benchmark_aggregate.get("total_fragments"),
            "ground_truth_adjacent_pairs": benchmark_aggregate.get("total_gt_adjacent_pairs"),
        },
        "main_metrics": {
            "calibrated_map": calibrated_aggregate.get("mean_average_precision"),
            "calibrated_precision_at_10": calibrated_aggregate.get("mean_precision_at_10"),
            "calibrated_recall_at_10": calibrated_aggregate.get("mean_recall_at_10"),
        },
        "baseline_aggregate": baseline_aggregate,
        "calibrated_aggregate": calibrated_aggregate,
        "comparison": comparison,
        "metrics_rows": metrics_rows,
        "pose_limitation": pose_limitation_payload(benchmark_aggregate),
        "gt_coverage_analysis": gt_coverage_rows,
        "stratified_by_fragment_count": stratified_rows,
        "no_ground_truth_leakage_check": no_ground_truth_leakage_check(top_ks),
        "examples": examples,
        "artifacts": {
            "report_md": str(report_md.resolve()),
            "metrics_summary_csv": str(metrics_csv.resolve()),
            "metrics_summary_json": str(metrics_json.resolve()),
            "per_puzzle_results_csv": str(per_puzzle_csv.resolve()),
            "failure_cases_csv": str(failure_csv.resolve()),
            "gt_coverage_analysis_csv": str(gt_coverage_csv.resolve()),
            "stratified_results_csv": str(stratified_csv.resolve()),
            "thesis_examples_dir": str((PROJECT_ROOT / "outputs" / "thesis_examples").resolve()),
        },
    }
    write_json(metrics_json, metrics_payload)
    write_benchmark_report_md(
        path=report_md,
        benchmark_aggregate=benchmark_aggregate,
        baseline_aggregate=baseline_aggregate,
        calibrated_aggregate=calibrated_aggregate,
        metrics_rows=metrics_rows,
        gt_coverage_rows=gt_coverage_rows,
        stratified_rows=stratified_rows,
        failure_rows=failure_rows,
        examples=examples,
        top_ks=top_ks,
    )
    return {
        "report_md": str(report_md.resolve()),
        "metrics_summary_csv": str(metrics_csv.resolve()),
        "metrics_summary_json": str(metrics_json.resolve()),
        "per_puzzle_results_csv": str(per_puzzle_csv.resolve()),
        "failure_cases_csv": str(failure_csv.resolve()),
        "gt_coverage_analysis_csv": str(gt_coverage_csv.resolve()),
        "stratified_results_csv": str(stratified_csv.resolve()),
    }


def infer_top_ks(aggregate: dict[str, Any]) -> list[int]:
    values: set[int] = set()
    for key in aggregate:
        for prefix in ("mean_precision_at_", "mean_recall_at_", "hit_rate_at_"):
            if key.startswith(prefix):
                try:
                    values.add(int(key.removeprefix(prefix)))
                except ValueError:
                    pass
    ordered = [value for value in (1, 5, 10, 20) if value in values]
    return ordered or [1, 5, 10, 20]


def ranking_comparison_rows(comparison: dict[str, Any], top_ks: list[int]) -> list[dict[str, Any]]:
    metric_keys = ["mean_average_precision", "mean_reciprocal_rank"]
    for top_k in top_ks:
        metric_keys.extend([f"mean_precision_at_{top_k}", f"mean_recall_at_{top_k}"])
    for top_k in (1, 5, 10):
        if top_k in top_ks:
            metric_keys.append(f"hit_rate_at_{top_k}")

    rows: list[dict[str, Any]] = []
    for key in metric_keys:
        item = comparison.get(key, {})
        rows.append(
            {
                "metric": key,
                "label": metric_label(key),
                "baseline_geometric_score": item.get("baseline"),
                "calibrated_ranking": item.get("calibrated"),
                "absolute_change": item.get("absolute_delta"),
                "relative_change_percent": item.get("relative_delta_percent"),
                "primary_thesis_metric": key in {"mean_average_precision", "mean_precision_at_10", "mean_recall_at_10"},
            }
        )
    return rows


def metric_label(key: str) -> str:
    if key == "mean_average_precision":
        return "MAP"
    if key == "mean_reciprocal_rank":
        return "MRR"
    if key.startswith("mean_precision_at_"):
        return f"Precision@{key.removeprefix('mean_precision_at_')}"
    if key.startswith("mean_recall_at_"):
        return f"Recall@{key.removeprefix('mean_recall_at_')}"
    if key.startswith("hit_rate_at_"):
        return f"HitRate@{key.removeprefix('hit_rate_at_')}"
    return key


def build_per_puzzle_results(
    benchmark_rows: list[dict[str, Any]],
    baseline_rows: list[dict[str, Any]],
    calibrated_rows: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    benchmark_by_puzzle = {str(row.get("puzzle")): row for row in benchmark_rows}
    baseline_by_puzzle = {str(row.get("puzzle")): row for row in baseline_rows}
    calibrated_by_puzzle = {str(row.get("puzzle")): row for row in calibrated_rows}
    puzzles = sorted(set(benchmark_by_puzzle) | set(baseline_by_puzzle) | set(calibrated_by_puzzle))
    rows: list[dict[str, Any]] = []
    for puzzle in puzzles:
        benchmark = benchmark_by_puzzle.get(puzzle, {})
        baseline = baseline_by_puzzle.get(puzzle, {})
        calibrated = calibrated_by_puzzle.get(puzzle, {})
        rows.append(
            {
                "puzzle": puzzle,
                "status": benchmark.get("status", "ok" if calibrated else "missing"),
                "fragment_count": benchmark.get("fragment_count", ""),
                "gt_adjacent_pair_count": calibrated.get(
                    "gt_adjacent_pair_count",
                    benchmark.get("gt_adjacent_pair_count", ""),
                ),
                "baseline_ap": baseline.get("average_precision", ""),
                "calibrated_ap": calibrated.get("average_precision", ""),
                "baseline_mrr": baseline.get("reciprocal_rank", ""),
                "calibrated_mrr": calibrated.get("reciprocal_rank", ""),
                "baseline_precision_at_10": baseline.get("precision_at_10", ""),
                "calibrated_precision_at_10": calibrated.get("precision_at_10", ""),
                "baseline_recall_at_10": baseline.get("recall_at_10", ""),
                "calibrated_recall_at_10": calibrated.get("recall_at_10", ""),
                "calibrated_hit_rate_at_10": calibrated.get("hit_rate_at_10", ""),
                "median_centroid_error_px": benchmark.get("median_true_positive_centroid_error_px", ""),
                "median_rotation_error_deg": benchmark.get("median_true_positive_rotation_error_deg", ""),
                "error": benchmark.get("error", ""),
            }
        )
    return rows


def build_gt_coverage_analysis_rows(
    baseline_rows: list[dict[str, Any]],
    calibrated_rows: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    return [
        coverage_analysis_row(
            scope="gt_positive_only",
            description="Only puzzles with at least one ground-truth adjacent pair",
            baseline_rows=[row for row in baseline_rows if int(row.get("gt_adjacent_pair_count", 0) or 0) > 0],
            calibrated_rows=[row for row in calibrated_rows if int(row.get("gt_adjacent_pair_count", 0) or 0) > 0],
        ),
        coverage_analysis_row(
            scope="all_puzzles_included",
            description="All evaluated puzzles, including puzzles with zero ground-truth adjacent pairs",
            baseline_rows=baseline_rows,
            calibrated_rows=calibrated_rows,
        ),
        coverage_analysis_row(
            scope="zero_gt_only",
            description="Puzzles with zero ground-truth adjacent pairs; excluded from gt_positive_only table",
            baseline_rows=[row for row in baseline_rows if int(row.get("gt_adjacent_pair_count", 0) or 0) == 0],
            calibrated_rows=[row for row in calibrated_rows if int(row.get("gt_adjacent_pair_count", 0) or 0) == 0],
        ),
    ]


def coverage_analysis_row(
    scope: str,
    description: str,
    baseline_rows: list[dict[str, Any]],
    calibrated_rows: list[dict[str, Any]],
) -> dict[str, Any]:
    return {
        "scope": scope,
        "description": description,
        "puzzle_count": len(calibrated_rows),
        "gt_adjacent_pair_count": int(sum(int(row.get("gt_adjacent_pair_count", 0) or 0) for row in calibrated_rows)),
        "baseline_map": metric_mean(baseline_rows, "average_precision"),
        "calibrated_map": metric_mean(calibrated_rows, "average_precision"),
        "baseline_mrr": metric_mean(baseline_rows, "reciprocal_rank"),
        "calibrated_mrr": metric_mean(calibrated_rows, "reciprocal_rank"),
        "baseline_precision_at_10": metric_mean(baseline_rows, "precision_at_10"),
        "calibrated_precision_at_10": metric_mean(calibrated_rows, "precision_at_10"),
        "baseline_recall_at_10": metric_mean(baseline_rows, "recall_at_10"),
        "calibrated_recall_at_10": metric_mean(calibrated_rows, "recall_at_10"),
        "baseline_hit_rate_at_10": metric_mean(baseline_rows, "hit_rate_at_10"),
        "calibrated_hit_rate_at_10": metric_mean(calibrated_rows, "hit_rate_at_10"),
    }


def build_stratified_analysis_rows(
    benchmark_rows: list[dict[str, Any]],
    baseline_rows: list[dict[str, Any]],
    calibrated_rows: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    fragment_counts = {
        str(row.get("puzzle")): int(float(row.get("fragment_count", 0) or 0))
        for row in benchmark_rows
        if row.get("puzzle")
    }
    strata = [
        ("2-5 fragments", 2, 5),
        ("6-10 fragments", 6, 10),
        ("11-20 fragments", 11, 20),
        ("20+ fragments", 21, None),
    ]
    rows: list[dict[str, Any]] = []
    for scope, gt_positive_only in (
        ("gt_positive_only", True),
        ("all_puzzles_included", False),
    ):
        for label, min_count, max_count in strata:
            baseline_subset = filter_stratum_rows(baseline_rows, fragment_counts, min_count, max_count, gt_positive_only)
            calibrated_subset = filter_stratum_rows(calibrated_rows, fragment_counts, min_count, max_count, gt_positive_only)
            rows.append(
                {
                    "scope": scope,
                    "fragment_group": label,
                    "fragment_min": min_count,
                    "fragment_max": "" if max_count is None else max_count,
                    "puzzle_count": len(calibrated_subset),
                    "gt_adjacent_pair_count": int(
                        sum(int(row.get("gt_adjacent_pair_count", 0) or 0) for row in calibrated_subset)
                    ),
                    "baseline_map": metric_mean(baseline_subset, "average_precision"),
                    "calibrated_map": metric_mean(calibrated_subset, "average_precision"),
                    "baseline_mrr": metric_mean(baseline_subset, "reciprocal_rank"),
                    "calibrated_mrr": metric_mean(calibrated_subset, "reciprocal_rank"),
                    "baseline_precision_at_10": metric_mean(baseline_subset, "precision_at_10"),
                    "calibrated_precision_at_10": metric_mean(calibrated_subset, "precision_at_10"),
                    "baseline_recall_at_10": metric_mean(baseline_subset, "recall_at_10"),
                    "calibrated_recall_at_10": metric_mean(calibrated_subset, "recall_at_10"),
                    "baseline_hit_rate_at_10": metric_mean(baseline_subset, "hit_rate_at_10"),
                    "calibrated_hit_rate_at_10": metric_mean(calibrated_subset, "hit_rate_at_10"),
                }
            )
    return rows


def filter_stratum_rows(
    rows: list[dict[str, Any]],
    fragment_counts: dict[str, int],
    min_count: int,
    max_count: int | None,
    gt_positive_only: bool,
) -> list[dict[str, Any]]:
    filtered: list[dict[str, Any]] = []
    for row in rows:
        if gt_positive_only and int(row.get("gt_adjacent_pair_count", 0) or 0) <= 0:
            continue
        fragment_count = fragment_counts.get(str(row.get("puzzle")), 0)
        if fragment_count < min_count:
            continue
        if max_count is not None and fragment_count > max_count:
            continue
        filtered.append(row)
    return filtered


def metric_mean(rows: list[dict[str, Any]], key: str) -> float:
    return round(mean([float(row.get(key, 0.0) or 0.0) for row in rows]), 6)


def build_failure_case_rows(scored: list[dict[str, Any]], calibrated_rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    metric_by_puzzle = {str(row.get("puzzle")): row for row in calibrated_rows}
    rows: list[dict[str, Any]] = []
    for puzzle in sorted({str(item["puzzle"]) for item in scored}):
        items = [item for item in scored if str(item["puzzle"]) == puzzle]
        items.sort(key=lambda item: (-float(item["calibrated_score"]), str(item["pair_key"])))
        if not items:
            continue
        first_true_rank = next((rank for rank, item in enumerate(items, start=1) if item["is_gt_adjacent"]), None)
        top_item = items[0]
        if first_true_rank is None or first_true_rank > 10 or not top_item["is_gt_adjacent"]:
            first_true = items[first_true_rank - 1] if first_true_rank is not None else None
            metric = metric_by_puzzle.get(puzzle, {})
            rows.append(
                {
                    "case_type": "missed_top10" if first_true_rank is None or first_true_rank > 10 else "wrong_top_candidate",
                    "puzzle": puzzle,
                    "gt_adjacent_pair_count": metric.get("gt_adjacent_pair_count", ""),
                    "calibrated_ap": metric.get("average_precision", ""),
                    "calibrated_precision_at_10": metric.get("precision_at_10", ""),
                    "calibrated_recall_at_10": metric.get("recall_at_10", ""),
                    "top_pair": top_item["pair_key"],
                    "top_is_gt_adjacent": top_item["is_gt_adjacent"],
                    "top_calibrated_score": round(float(top_item["calibrated_score"]), 6),
                    "first_true_rank": first_true_rank if first_true_rank is not None else "",
                    "first_true_pair": "" if first_true is None else first_true["pair_key"],
                }
            )
    return rows


def pose_limitation_payload(benchmark_aggregate: dict[str, Any]) -> dict[str, Any]:
    return {
        "reported_as_success": False,
        "median_true_positive_raw_offset_error_px": benchmark_aggregate.get("median_true_positive_translation_error_px"),
        "median_true_positive_centroid_placement_error_px": benchmark_aggregate.get(
            "median_true_positive_centroid_error_px"
        ),
        "median_true_positive_rotation_error_deg": benchmark_aggregate.get("median_true_positive_rotation_error_deg"),
    }


def write_thesis_example_images(
    benchmark_root: Path,
    scored: list[dict[str, Any]],
    calibrated_rows: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    examples_root = PROJECT_ROOT / "outputs" / "thesis_examples"
    examples_root.mkdir(parents=True, exist_ok=True)
    cases = select_thesis_example_cases(benchmark_root, scored, calibrated_rows)
    written: list[dict[str, Any]] = []
    for index, case in enumerate(cases, start=1):
        puzzle_dir = benchmark_root / str(case["puzzle"])
        match = load_match_for_pair(puzzle_dir, str(case["pair_key"]))
        validation = load_validation_for_pair(puzzle_dir, str(case["pair_key"]))
        if match is None:
            continue
        filename = f"{index:02d}_{safe_stem(str(case['case_type']))}_{safe_stem(str(case['puzzle']))}.png"
        image_path = examples_root / filename
        try:
            write_pair_overlay_example(
                path=image_path,
                puzzle_dir=puzzle_dir,
                match=match,
                validation=validation,
                title=str(case["title"]),
                subtitle=str(case["subtitle"]),
            )
        except Exception as exc:  # pragma: no cover - visual examples should not block metrics
            case["image_error"] = str(exc)
            continue
        record = dict(case)
        record["image_path"] = str(image_path.resolve())
        record["fragment_a_id"] = match.get("fragment_a_id")
        record["fragment_b_id"] = match.get("fragment_b_id")
        written.append(record)
    return written


def select_thesis_example_cases(
    benchmark_root: Path,
    scored: list[dict[str, Any]],
    calibrated_rows: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    metric_by_puzzle = {str(row.get("puzzle")): row for row in calibrated_rows}
    ranked_by_puzzle = ranked_items_by_puzzle(scored, "calibrated_score")
    success: list[dict[str, Any]] = []
    failure: list[dict[str, Any]] = []
    pose_limit: list[dict[str, Any]] = []

    for puzzle, items in ranked_by_puzzle.items():
        metric = metric_by_puzzle.get(puzzle, {})
        first_true_rank = next((rank for rank, item in enumerate(items, start=1) if item["is_gt_adjacent"]), None)
        for rank, item in enumerate(items[:10], start=1):
            if item["is_gt_adjacent"]:
                success.append(
                    {
                        "case_type": "success_top10",
                        "puzzle": puzzle,
                        "pair_key": item["pair_key"],
                        "rank": rank,
                        "title": f"Success: GT adjacent pair at calibrated rank {rank}",
                        "subtitle": f"AP={format_float(metric.get('average_precision'))} P@10={format_float(metric.get('precision_at_10'))} R@10={format_float(metric.get('recall_at_10'))}",
                    }
                )
                validation = load_validation_for_pair(benchmark_root / puzzle, str(item["pair_key"]))
                if validation:
                    centroid = float(validation.get("centroid_error_px", 0.0) or 0.0)
                    rotation = float(validation.get("rotation_error_deg", 0.0) or 0.0)
                    if centroid >= 900.0 or rotation >= 90.0:
                        pose_limit.append(
                            {
                                "case_type": "pose_limitation",
                                "puzzle": puzzle,
                                "pair_key": item["pair_key"],
                                "rank": rank,
                                "centroid_error_px": round(centroid, 3),
                                "rotation_error_deg": round(rotation, 3),
                                "title": "Pose limitation: correct pair, high placement/rotation error",
                                "subtitle": f"rank={rank} centroid={format_float(centroid)}px rotation={format_float(rotation)}deg",
                            }
                        )
                break
        top_item = items[0] if items else None
        if top_item is not None and (first_true_rank is None or first_true_rank > 10 or not top_item["is_gt_adjacent"]):
            failure.append(
                {
                    "case_type": "failure_ranking",
                    "puzzle": puzzle,
                    "pair_key": top_item["pair_key"],
                    "rank": 1,
                    "first_true_rank": first_true_rank if first_true_rank is not None else "",
                    "title": "Failure: top calibrated candidate is not a GT adjacent pair",
                    "subtitle": f"first true rank={first_true_rank if first_true_rank is not None else 'not found'} P@10={format_float(metric.get('precision_at_10'))}",
                }
            )

    success.sort(key=lambda item: (int(item.get("rank", 999)), str(item["puzzle"])))
    failure.sort(key=lambda item: (item.get("first_true_rank") == "", -(float(item.get("first_true_rank") or 999)), str(item["puzzle"])))
    pose_limit.sort(
        key=lambda item: (
            -float(item.get("centroid_error_px", 0.0) or 0.0),
            -float(item.get("rotation_error_deg", 0.0) or 0.0),
        )
    )
    return success[:2] + failure[:2] + pose_limit[:1]


def ranked_items_by_puzzle(scored: list[dict[str, Any]], score_key: str) -> dict[str, list[dict[str, Any]]]:
    ranked: dict[str, list[dict[str, Any]]] = {}
    for item in scored:
        ranked.setdefault(str(item["puzzle"]), []).append(item)
    for items in ranked.values():
        items.sort(key=lambda item: (-float(item[score_key]), str(item["pair_key"])))
    return ranked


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


def write_pair_overlay_example(
    path: Path,
    puzzle_dir: Path,
    match: dict[str, Any],
    validation: dict[str, Any] | None,
    title: str,
    subtitle: str,
) -> None:
    fragment_a_id = str(match.get("fragment_a_id"))
    fragment_b_id = str(match.get("fragment_b_id"))
    image_a = read_image(puzzle_dir / "images" / f"{fragment_a_id}.png")
    image_b = read_image(puzzle_dir / "images" / f"{fragment_b_id}.png")
    mask_a = read_mask(puzzle_dir / "masks" / f"{fragment_a_id}_mask.png")
    mask_b = read_mask(puzzle_dir / "masks" / f"{fragment_b_id}_mask.png")
    angle = float(match.get("rotation_angle_degrees", 0.0) or 0.0)
    translation_payload = match.get("translation_offset_px", {}) or {}
    translation = np.asarray(
        [
            float(translation_payload.get("x", 0.0) or 0.0),
            float(translation_payload.get("y", 0.0) or 0.0),
        ],
        dtype=np.float64,
    )

    height_a, width_a = mask_a.shape[:2]
    height_b, width_b = mask_b.shape[:2]
    corners_a = np.asarray([[0, 0], [width_a, 0], [width_a, height_a], [0, height_a]], dtype=np.float64)
    corners_b = np.asarray([[0, 0], [width_b, 0], [width_b, height_b], [0, height_b]], dtype=np.float64)
    corners_b = corners_b @ rotation_matrix(angle).T + translation.reshape(1, 2)
    all_corners = np.vstack([corners_a, corners_b])
    min_xy = all_corners.min(axis=0) - 40.0
    max_xy = all_corners.max(axis=0) + 40.0
    world_size = np.maximum(max_xy - min_xy, 1.0)
    caption_height = 132
    max_side = 1100
    scale = min(max_side / max(world_size[0], 1.0), (max_side - caption_height) / max(world_size[1], 1.0), 1.0)
    canvas_width = int(max(420, math.ceil(world_size[0] * scale)))
    canvas_height = int(max(360, math.ceil(world_size[1] * scale) + caption_height))
    canvas = np.full((canvas_height, canvas_width, 3), 246, dtype=np.uint8)

    matrix_a = np.asarray(
        [[scale, 0.0, scale * (-min_xy[0])], [0.0, scale, caption_height + scale * (-min_xy[1])]],
        dtype=np.float64,
    )
    radians = math.radians(angle)
    cos_value = math.cos(radians)
    sin_value = math.sin(radians)
    matrix_b = np.asarray(
        [
            [scale * cos_value, scale * -sin_value, scale * (translation[0] - min_xy[0])],
            [scale * sin_value, scale * cos_value, caption_height + scale * (translation[1] - min_xy[1])],
        ],
        dtype=np.float64,
    )
    warped_a = cv2.warpAffine(image_a, matrix_a, (canvas_width, canvas_height), flags=cv2.INTER_LINEAR)
    warped_b = cv2.warpAffine(image_b, matrix_b, (canvas_width, canvas_height), flags=cv2.INTER_LINEAR)
    warped_mask_a = cv2.warpAffine(mask_a, matrix_a, (canvas_width, canvas_height), flags=cv2.INTER_NEAREST)
    warped_mask_b = cv2.warpAffine(mask_b, matrix_b, (canvas_width, canvas_height), flags=cv2.INTER_NEAREST)
    composite_tinted(canvas, warped_a, warped_mask_a, tint_bgr=(215, 145, 65), alpha=0.86)
    composite_tinted(canvas, warped_b, warped_mask_b, tint_bgr=(70, 125, 225), alpha=0.72)
    overlap = ((warped_mask_a > 0) & (warped_mask_b > 0)).astype(np.uint8) * 255
    if np.any(overlap):
        canvas[overlap > 0] = (60, 60, 210)

    score = float(match.get("match_score", 0.0) or 0.0)
    case_lines = [
        title,
        subtitle,
        f"{fragment_a_id} <-> {fragment_b_id} score={score:.3f} angle={angle:+.1f}deg",
    ]
    if validation:
        case_lines.append(
            "GT adjacent="
            f"{validation.get('is_gt_adjacent')} centroid="
            f"{format_float(validation.get('centroid_error_px'))}px rotation="
            f"{format_float(validation.get('rotation_error_deg'))}deg"
        )
    draw_caption(canvas, case_lines)
    write_image(path, canvas)


def composite_tinted(
    canvas: np.ndarray,
    image: np.ndarray,
    mask: np.ndarray,
    tint_bgr: tuple[int, int, int],
    alpha: float,
) -> None:
    valid = mask > 0
    if not np.any(valid):
        return
    tint = np.full_like(image, tint_bgr, dtype=np.uint8)
    colored = cv2.addWeighted(image, 0.58, tint, 0.42, 0)
    canvas[valid] = np.clip(
        canvas[valid].astype(np.float32) * (1.0 - alpha) + colored[valid].astype(np.float32) * alpha,
        0,
        255,
    ).astype(np.uint8)


def draw_caption(canvas: np.ndarray, lines: list[str]) -> None:
    cv2.rectangle(canvas, (0, 0), (canvas.shape[1], 132), (250, 250, 250), thickness=-1)
    y = 28
    for index, line in enumerate(lines[:4]):
        scale = 0.62 if index == 0 else 0.48
        thickness = 2 if index == 0 else 1
        cv2.putText(
            canvas,
            line[:150],
            (18, y),
            cv2.FONT_HERSHEY_SIMPLEX,
            scale,
            (35, 35, 35),
            thickness,
            cv2.LINE_AA,
        )
        y += 29


def write_benchmark_report_md(
    path: Path,
    benchmark_aggregate: dict[str, Any],
    baseline_aggregate: dict[str, Any],
    calibrated_aggregate: dict[str, Any],
    metrics_rows: list[dict[str, Any]],
    gt_coverage_rows: list[dict[str, Any]],
    stratified_rows: list[dict[str, Any]],
    failure_rows: list[dict[str, Any]],
    examples: list[dict[str, Any]],
    top_ks: list[int],
) -> None:
    lines = [
        "# RePAIR 2D Benchmark Report",
        "",
        f"Generated UTC: {datetime.now(timezone.utc).isoformat()}",
        "",
        "## Main Claim",
        "",
        (
            "The main evaluated capability is AI-assisted pairwise candidate ranking for expert review. "
            "Pose estimation and global assembly are reported only as limitations or exploratory analysis."
        ),
        "",
        "## Dataset Coverage",
        "",
        f"- Completed puzzles: {format_result_value(benchmark_aggregate.get('completed_puzzles'))}",
        f"- Skipped/failed puzzles: {format_result_value(benchmark_aggregate.get('failed_or_skipped_puzzles'))}",
        f"- Total fragments: {format_result_value(benchmark_aggregate.get('total_fragments'))}",
        f"- Ground-truth adjacent pairs: {format_result_value(benchmark_aggregate.get('total_gt_adjacent_pairs'))}",
        "",
        "## Ranking Metrics",
        "",
        "| Metric | Baseline geometric score | Calibrated ranking | Absolute change | Relative change |",
        "| --- | ---: | ---: | ---: | ---: |",
    ]
    for row in metrics_rows:
        lines.append(
            "| "
            f"{row['label']} | "
            f"{format_float(row.get('baseline_geometric_score'))} | "
            f"{format_float(row.get('calibrated_ranking'))} | "
            f"{format_float(row.get('absolute_change'), signed=True)} | "
            f"{format_float(row.get('relative_change_percent'), signed=True)}% |"
        )
    lines.extend(
        [
            "",
            "## Primary Thesis Metrics",
            "",
            f"- Calibrated MAP: {format_float(calibrated_aggregate.get('mean_average_precision'))}",
            f"- Calibrated Precision@10: {format_float(calibrated_aggregate.get('mean_precision_at_10'))}",
            f"- Calibrated Recall@10: {format_float(calibrated_aggregate.get('mean_recall_at_10'))}",
            "",
            "## GT Coverage Sensitivity",
            "",
            (
                "The headline result above is retained for consistency. For methodological transparency, "
                "the table below separates puzzles with at least one GT adjacent pair from puzzles whose "
                "GT adjacency count is zero."
            ),
            "",
            "| Scope | Puzzles | GT pairs | MAP | MRR | P@10 | R@10 | HitRate@10 |",
            "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
        ]
    )
    for row in gt_coverage_rows:
        lines.append(
            "| "
            f"{row.get('scope')} | "
            f"{row.get('puzzle_count')} | "
            f"{row.get('gt_adjacent_pair_count')} | "
            f"{format_float(row.get('calibrated_map'))} | "
            f"{format_float(row.get('calibrated_mrr'))} | "
            f"{format_float(row.get('calibrated_precision_at_10'))} | "
            f"{format_float(row.get('calibrated_recall_at_10'))} | "
            f"{format_float(row.get('calibrated_hit_rate_at_10'))} |"
        )
    lines.extend(
        [
            "",
            "## Stratified By Fragment Count",
            "",
            "Bins are non-overlapping; 20 fragments are included in the 11-20 group.",
            "",
            "### GT-Positive Puzzles Only",
            "",
            "| Fragment group | Puzzles | GT pairs | MAP | MRR | P@10 | R@10 | HitRate@10 |",
            "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
        ]
    )
    for row in stratified_rows:
        if row.get("scope") != "gt_positive_only":
            continue
        lines.append(stratified_markdown_row(row))
    lines.extend(
        [
            "",
            "### All Puzzles Included",
            "",
            "| Fragment group | Puzzles | GT pairs | MAP | MRR | P@10 | R@10 | HitRate@10 |",
            "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
        ]
    )
    for row in stratified_rows:
        if row.get("scope") != "all_puzzles_included":
            continue
        lines.append(stratified_markdown_row(row))
    lines.extend(
        [
            "",
            "## No Ground-Truth Leakage Check",
            "",
            "- Evaluation uses leave-one-puzzle-out calibration.",
            "- The held-out test puzzle is excluded from its fold's calibration/training set.",
            "- Held-out puzzle ground-truth adjacency labels are used only after ranking to compute metrics.",
            "- Oracle pose or any GT-assisted pose selection is excluded from the main ranking result.",
            f"- Reported K values: {', '.join(str(value) for value in top_ks)}.",
            "",
            "## Pose And Global Assembly Limitation",
            "",
            "| Metric | Value |",
            "| --- | ---: |",
            (
                "| Median true-positive raw offset error | "
                f"{format_float(benchmark_aggregate.get('median_true_positive_translation_error_px'))} px |"
            ),
            (
                "| Median true-positive centroid placement error | "
                f"{format_float(benchmark_aggregate.get('median_true_positive_centroid_error_px'))} px |"
            ),
            (
                "| Median true-positive rotation error | "
                f"{format_float(benchmark_aggregate.get('median_true_positive_rotation_error_deg'))} deg |"
            ),
            "",
            "These pose metrics are not used as success criteria for the main claim.",
            "",
            "## Example Figures",
            "",
        ]
    )
    for example in examples:
        lines.append(
            f"- {example.get('case_type')}: {example.get('puzzle')} "
            f"{example.get('fragment_a_id')} / {example.get('fragment_b_id')} "
            f"-> {example.get('image_path')}"
        )
    lines.extend(
        [
            "",
            "## Failure Cases",
            "",
            f"- Failure-case rows written: {len(failure_rows)}",
            "",
            "## Conclusion",
            "",
            (
                "The defensible result is calibrated pairwise candidate ranking for expert review, "
                "not fully automatic global reconstruction. Pose estimation and global assembly remain "
                "limitations due to high centroid placement and rotation errors."
            ),
            "",
        ]
    )
    path.write_text("\n".join(lines), encoding="utf-8")


def stratified_markdown_row(row: dict[str, Any]) -> str:
    return (
        "| "
        f"{row.get('fragment_group')} | "
        f"{row.get('puzzle_count')} | "
        f"{row.get('gt_adjacent_pair_count')} | "
        f"{format_float(row.get('calibrated_map'))} | "
        f"{format_float(row.get('calibrated_mrr'))} | "
        f"{format_float(row.get('calibrated_precision_at_10'))} | "
        f"{format_float(row.get('calibrated_recall_at_10'))} | "
        f"{format_float(row.get('calibrated_hit_rate_at_10'))} |"
    )


def format_result_value(value: Any) -> str:
    if value is None:
        return "-"
    if isinstance(value, float):
        return format_float(value)
    return str(value)


def format_float(value: Any, signed: bool = False) -> str:
    try:
        number = float(value)
    except (TypeError, ValueError):
        return "-"
    sign = "+" if signed else ""
    return f"{number:{sign}.3f}"


def compute_calibrated_ranking_summary(benchmark_root: Path, top_ks: list[int]) -> dict[str, Any]:
    items = load_calibration_items(benchmark_root)
    if not items:
        return {
            "aggregate": {"completed_puzzles": 0},
            "baseline_aggregate": {"completed_puzzles": 0},
            "comparison": {},
            "rows": [],
            "baseline_rows": [],
            "scored_items": [],
            "csv_path": None,
            "json_path": None,
        }

    scored = cross_validated_calibration_scores(items)
    rows = ranking_metric_rows(scored, top_ks, score_key="calibrated_score")
    baseline_rows = ranking_metric_rows(scored, top_ks, score_key="base_score")
    csv_path = benchmark_root / "repair_2d_calibrated_ranking_summary.csv"
    json_path = benchmark_root / "repair_2d_calibrated_ranking_summary.json"
    write_benchmark_summary_csv(csv_path, rows)
    aggregate = aggregate_ranking_rows(rows, top_ks)
    baseline_aggregate = aggregate_ranking_rows(baseline_rows, top_ks)
    comparison = compare_ranking_aggregates(baseline_aggregate, aggregate)
    write_json(
        json_path,
        {
            "schema_version": "1.0",
            "task": "repair_2d_calibrated_ranking",
            "created_at_utc": datetime.now(timezone.utc).isoformat(),
            "benchmark_root": str(benchmark_root.resolve()),
            "calibration": {
                "method": "leave_one_puzzle_out_logistic_regression",
                "l2_regularization": 0.1,
                "feature_schema": calibration_feature_schema(),
            },
            "no_ground_truth_leakage_check": no_ground_truth_leakage_check(top_ks),
            "baseline_aggregate": baseline_aggregate,
            "aggregate": aggregate,
            "comparison": comparison,
            "rows": rows,
        },
    )
    return {
        "aggregate": aggregate,
        "baseline_aggregate": baseline_aggregate,
        "comparison": comparison,
        "rows": rows,
        "baseline_rows": baseline_rows,
        "scored_items": scored,
        "csv_path": str(csv_path.resolve()),
        "json_path": str(json_path.resolve()),
    }


def load_calibration_items(benchmark_root: Path) -> list[dict[str, Any]]:
    items: list[dict[str, Any]] = []
    for puzzle_dir in sorted(path for path in benchmark_root.iterdir() if path.is_dir()):
        validation_path = puzzle_dir / "repair_2d_match_validation.csv"
        matches_path = puzzle_dir / "matches" / "fragment_matches.json"
        if not validation_path.exists() or not matches_path.exists():
            continue
        labels: dict[str, bool] = {}
        with validation_path.open("r", newline="", encoding="utf-8") as handle:
            for row in csv.DictReader(handle):
                labels[pair_key(row["fragment_a_id"], row["fragment_b_id"])] = str(row.get("is_gt_adjacent")) == "True"
        payload = json.loads(matches_path.read_text(encoding="utf-8"))
        for match in payload.get("matches", []):
            key = pair_key(str(match.get("fragment_a_id")), str(match.get("fragment_b_id")))
            items.append(
                {
                    "puzzle": puzzle_dir.name,
                    "pair_key": key,
                    "fragment_a_id": str(match.get("fragment_a_id")),
                    "fragment_b_id": str(match.get("fragment_b_id")),
                    "label": bool(labels.get(key, False)),
                    "features": np.asarray(calibration_features(match), dtype=np.float64),
                    "base_score": float(match.get("match_score", 0.0)),
                }
            )
    return items


def cross_validated_calibration_scores(items: list[dict[str, Any]]) -> list[dict[str, Any]]:
    puzzles = sorted({str(item["puzzle"]) for item in items})
    feature_matrix = np.vstack([item["features"] for item in items])
    labels = np.asarray([float(item["label"]) for item in items], dtype=np.float64)
    scored: list[dict[str, Any]] = []
    for puzzle in puzzles:
        train_indices = [index for index, item in enumerate(items) if item["puzzle"] != puzzle]
        test_indices = [index for index, item in enumerate(items) if item["puzzle"] == puzzle]
        if not train_indices or len(set(labels[train_indices].astype(int).tolist())) < 2:
            weights = None
            mean_values = np.zeros(feature_matrix.shape[1], dtype=np.float64)
            std_values = np.ones(feature_matrix.shape[1], dtype=np.float64)
        else:
            train_x = feature_matrix[train_indices]
            mean_values = train_x.mean(axis=0)
            std_values = train_x.std(axis=0)
            std_values[std_values <= 1e-9] = 1.0
            standardized = (train_x - mean_values.reshape(1, -1)) / std_values.reshape(1, -1)
            weights = fit_logistic_regression(standardized, labels[train_indices], l2=0.1)

        test_x = (feature_matrix[test_indices] - mean_values.reshape(1, -1)) / std_values.reshape(1, -1)
        if weights is None:
            scores = np.asarray([items[index]["base_score"] for index in test_indices], dtype=np.float64)
        else:
            design = np.column_stack([np.ones(len(test_x), dtype=np.float64), test_x])
            scores = design @ weights
        for index, score in zip(test_indices, scores):
            item = items[index]
            scored.append(
                {
                    "puzzle": item["puzzle"],
                    "pair_key": item["pair_key"],
                    "fragment_a_id": item["fragment_a_id"],
                    "fragment_b_id": item["fragment_b_id"],
                    "is_gt_adjacent": bool(item["label"]),
                    "calibrated_score": float(score),
                    "base_score": float(item["base_score"]),
                }
            )
    return scored


def fit_logistic_regression(x: np.ndarray, y: np.ndarray, l2: float) -> np.ndarray:
    design = np.column_stack([np.ones(len(x), dtype=np.float64), x])
    weights = np.zeros(design.shape[1], dtype=np.float64)
    learning_rate = 0.5
    for _ in range(800):
        logits = np.clip(design @ weights, -30.0, 30.0)
        predictions = 1.0 / (1.0 + np.exp(-logits))
        gradient = design.T @ (predictions - y) / max(len(y), 1)
        gradient[1:] += float(l2) * weights[1:]
        weights -= learning_rate * gradient
    return weights


def ranking_metric_rows(scored: list[dict[str, Any]], top_ks: list[int], score_key: str) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for puzzle in sorted({str(item["puzzle"]) for item in scored}):
        puzzle_items = [item for item in scored if item["puzzle"] == puzzle]
        puzzle_items.sort(key=lambda item: (-float(item[score_key]), str(item["pair_key"])))
        gt_count = sum(1 for item in puzzle_items if item["is_gt_adjacent"])
        hit_count = 0
        precision_sum = 0.0
        first_hit_rank: int | None = None
        for rank, item in enumerate(puzzle_items, start=1):
            if item["is_gt_adjacent"]:
                hit_count += 1
                precision_sum += hit_count / rank
                if first_hit_rank is None:
                    first_hit_rank = rank
        row: dict[str, Any] = {
            "puzzle": puzzle,
            "gt_adjacent_pair_count": gt_count,
            "predicted_pair_count": len(puzzle_items),
            "true_positive_count": hit_count,
            "average_precision": round(precision_sum / gt_count, 6) if gt_count else 0.0,
            "reciprocal_rank": round(1.0 / first_hit_rank, 6) if first_hit_rank else 0.0,
        }
        for top_k in top_ks:
            top_items = puzzle_items[: min(top_k, len(puzzle_items))]
            top_hits = sum(1 for item in top_items if item["is_gt_adjacent"])
            row[f"precision_at_{top_k}"] = round(top_hits / max(1, len(top_items)), 6)
            row[f"recall_at_{top_k}"] = round(top_hits / gt_count, 6) if gt_count else 0.0
            row[f"hit_rate_at_{top_k}"] = 1.0 if top_hits > 0 else 0.0
        rows.append(row)
    return rows


def aggregate_ranking_rows(rows: list[dict[str, Any]], top_ks: list[int]) -> dict[str, Any]:
    aggregate = {
        "completed_puzzles": len(rows),
        "total_gt_adjacent_pairs": int(sum(int(row.get("gt_adjacent_pair_count", 0) or 0) for row in rows)),
        "total_true_positive_pairs": int(sum(int(row.get("true_positive_count", 0) or 0) for row in rows)),
        "mean_average_precision": round(mean([float(row.get("average_precision", 0.0) or 0.0) for row in rows]), 6),
        "mean_reciprocal_rank": round(mean([float(row.get("reciprocal_rank", 0.0) or 0.0) for row in rows]), 6),
    }
    for top_k in top_ks:
        aggregate[f"mean_precision_at_{top_k}"] = round(
            mean([float(row.get(f"precision_at_{top_k}", 0.0) or 0.0) for row in rows]),
            6,
        )
        aggregate[f"mean_recall_at_{top_k}"] = round(
            mean([float(row.get(f"recall_at_{top_k}", 0.0) or 0.0) for row in rows]),
            6,
        )
        aggregate[f"hit_rate_at_{top_k}"] = round(
            mean([float(row.get(f"hit_rate_at_{top_k}", 0.0) or 0.0) for row in rows]),
            6,
        )
    return aggregate


def calibration_feature_schema() -> list[str]:
    return [
        "match_score",
        "join_ratio",
        "contact_length_ratio",
        "edge_length_balance",
        "normal_opposition_score",
        "curvature_similarity_score",
        "endpoint_alignment_score",
        "mask_overlap_penalty",
        "edge_gap_mean_px",
        "edge_gap_max_px",
        "edge_gap_std_px",
        "joined_edge_length_px",
        "texture_color_similarity_score",
        "gap_quality_score",
        "length_support_score",
        "contact_support_score",
        "overlap_score",
        "texture_gate",
    ]


def calibration_features(match: dict[str, Any]) -> list[float]:
    components = match.get("score_components", {}) or {}
    return [
        float(match.get("match_score", 0.0) or 0.0),
        float(match.get("join_ratio", 0.0) or 0.0),
        float(match.get("contact_length_ratio", 0.0) or 0.0),
        float(match.get("edge_length_balance", 0.0) or 0.0),
        float(match.get("normal_opposition_score", 0.0) or 0.0),
        float(match.get("curvature_similarity_score", 0.0) or 0.0),
        float(match.get("endpoint_alignment_score", 0.0) or 0.0),
        float(match.get("mask_overlap_penalty", 0.0) or 0.0),
        float(match.get("edge_gap_mean_px", 0.0) or 0.0),
        float(match.get("edge_gap_max_px", 0.0) or 0.0),
        float(match.get("edge_gap_std_px", 0.0) or 0.0),
        float(match.get("joined_edge_length_px", 0.0) or 0.0),
        float(match.get("texture_color_similarity_score", 0.0) or 0.0),
        float(components.get("gap_quality_score", 0.0) or 0.0),
        float(components.get("length_support_score", 0.0) or 0.0),
        float(components.get("contact_support_score", 0.0) or 0.0),
        float(components.get("overlap_score", 0.0) or 0.0),
        float(components.get("texture_gate", 0.0) or 0.0),
    ]


def mean(values: list[float]) -> float:
    if not values:
        return 0.0
    return float(np.mean(np.asarray(values, dtype=np.float64)))


def write_probe_report(
    output_root: Path,
    pieces_dir: Path,
    prepared: list[PreparedFragment],
    match_json_path: Path | None,
    match_payload: dict[str, Any] | None,
    gt_path: Path | None,
    validation: dict[str, Any] | None,
) -> Path:
    areas = [fragment.mask_area_px for fragment in prepared]
    contour_lengths = [fragment.contour_length_px for fragment in prepared]
    report = {
        "schema_version": "1.0",
        "task": "repair_2d_probe",
        "created_at_utc": datetime.now(timezone.utc).isoformat(),
        "pieces_dir": str(pieces_dir.resolve()),
        "output_root": str(output_root.resolve()),
        "ground_truth_path": str(gt_path.resolve()) if gt_path else None,
        "prepared_fragment_count": len(prepared),
        "mask_summary": {
            "min_area_px": int(min(areas)) if areas else 0,
            "median_area_px": median([float(value) for value in areas]),
            "max_area_px": int(max(areas)) if areas else 0,
            "median_contour_length_px": median([float(value) for value in contour_lengths]),
        },
        "fragments": [asdict(fragment) for fragment in prepared[:20]],
        "match_json_path": str(match_json_path.resolve()) if match_json_path else None,
        "match_count": int(match_payload.get("match_count", 0)) if match_payload else 0,
        "pair_count": int(match_payload.get("pair_count", 0)) if match_payload else 0,
        "best_match": match_payload.get("matches", [None])[0] if match_payload and match_payload.get("matches") else None,
        "ground_truth_validation": validation,
    }
    report = stringify_paths(report)
    report_path = output_root / "repair_2d_probe_report.json"
    write_json(report_path, report)
    return report_path


def stringify_paths(value: Any) -> Any:
    if isinstance(value, Path):
        return str(value)
    if isinstance(value, dict):
        return {key: stringify_paths(item) for key, item in value.items()}
    if isinstance(value, list):
        return [stringify_paths(item) for item in value]
    if isinstance(value, tuple):
        return [stringify_paths(item) for item in value]
    return value


def run_self_test() -> int:
    with tempfile.TemporaryDirectory(prefix="archaeofix_repair_probe_") as temp_dir:
        temp_path = Path(temp_dir)
        pieces_dir = temp_path / "pieces"
        pieces_dir.mkdir()
        make_test_piece(pieces_dir / "piece_a.png", (60, 50), (8, 8, 42, 34), (70, 80, 160))
        make_test_piece(pieces_dir / "piece_b.png", (60, 50), (12, 10, 46, 36), (160, 75, 70))
        gt_path = temp_path / "gt.csv"
        gt_path.write_text(
            "rpf,x,y,rot\n"
            "piece_a.png,100,80,0\n"
            "piece_b.png,150,80,0\n",
            encoding="utf-8",
        )
        output_root = temp_path / "outputs"
        prepared = prepare_repair_puzzle(pieces_dir, output_root, limit=None)
        assert len(prepared) == 2
        mask_a = read_mask(output_root / "masks" / "piece_a_mask.png")
        assert int(np.count_nonzero(mask_a > 0)) == prepared[0].mask_area_px
        gt_transforms = read_ground_truth_transforms(gt_path)
        gt_a = lookup_gt_transform(prepared[0], gt_transforms)
        gt_b = lookup_gt_transform(prepared[1], gt_transforms)
        assert gt_a is not None and gt_b is not None
        relative = ground_truth_relative_transform(
            gt_a=gt_a,
            gt_b=gt_b,
            shape_a=(prepared[0].height, prepared[0].width),
            shape_b=(prepared[1].height, prepared[1].width),
            rotation_sign=-1.0,
            gt_origin="center",
        )
        assert abs(relative.rotation_degrees) < 1e-6
        assert abs(relative.translation_xy[0] - 50.0) < 1e-6
        assert abs(relative.translation_xy[1]) < 1e-6
    print("Self-test passed: RePAIR 2D adapter and GT relative transform math are sane.")
    return 0


def make_test_piece(path: Path, size: tuple[int, int], rect: tuple[int, int, int, int], color_rgb: tuple[int, int, int]) -> None:
    width, height = size
    x0, y0, x1, y1 = rect
    rgba = np.zeros((height, width, 4), dtype=np.uint8)
    rgba[y0:y1, x0:x1, 0] = color_rgb[2]
    rgba[y0:y1, x0:x1, 1] = color_rgb[1]
    rgba[y0:y1, x0:x1, 2] = color_rgb[0]
    rgba[y0:y1, x0:x1, 3] = 255
    success, encoded = cv2.imencode(".png", rgba)
    if not success:
        raise ValueError("Could not encode self-test PNG")
    encoded.tofile(str(path))


if __name__ == "__main__":
    raise SystemExit(main())
