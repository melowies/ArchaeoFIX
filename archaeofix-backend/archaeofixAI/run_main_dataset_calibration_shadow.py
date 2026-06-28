"""Offline shadow test for RePAIR-calibrated ranking on the main photo dataset.

This script does not change the Django application or persisted candidates. It
trains the same feature-based logistic calibration used in the RePAIR benchmark
on RePAIR labels, applies that model to the existing main ArchaeoFIX match JSON,
and writes a comparison report for manual integration decisions.
"""

from __future__ import annotations

import argparse
import csv
from dataclasses import dataclass
from datetime import datetime, timezone
import json
import math
from pathlib import Path
import shutil
import sys
from typing import Any

import numpy as np

PROJECT_ROOT = Path(__file__).resolve().parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from run_repair_2d_probe import (  # noqa: E402
    aggregate_ranking_rows,
    calibration_feature_schema,
    calibration_features,
    compare_ranking_aggregates,
    fit_logistic_regression,
    load_calibration_items,
    ranking_metric_rows,
)


TOP_KS = [1, 5, 10]
DEFAULT_MAIN_OUTPUT_ROOT = PROJECT_ROOT / "outputs" / "db_import"
DEFAULT_REPAIR_BENCHMARK_ROOT = PROJECT_ROOT / "outputs" / "repair_2d_benchmark" / "full"
DEFAULT_SHADOW_OUTPUT_ROOT = PROJECT_ROOT / "outputs" / "main_dataset_calibration_test"
GROUP_KEYS = (
    "vase_group",
    "vessel_group",
    "object_group",
    "ceramic_group",
    "fragment_group",
    "proxy_group",
    "group",
)


@dataclass(frozen=True)
class CalibrationModel:
    mean: np.ndarray
    std: np.ndarray
    weights: np.ndarray
    training_item_count: int
    training_positive_count: int
    training_negative_count: int
    source: str


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Apply the RePAIR calibrated pairwise ranking model to the existing "
            "main ArchaeoFIX 51-photo match outputs without changing the app."
        )
    )
    parser.add_argument(
        "--main-output-root",
        type=Path,
        default=DEFAULT_MAIN_OUTPUT_ROOT,
        help="ArchaeoFIX output root containing masks/metadata/matches.",
    )
    parser.add_argument(
        "--repair-benchmark-root",
        type=Path,
        default=DEFAULT_REPAIR_BENCHMARK_ROOT,
        help="Existing RePAIR benchmark root used to train calibration weights.",
    )
    parser.add_argument(
        "--output-root",
        type=Path,
        default=DEFAULT_SHADOW_OUTPUT_ROOT,
        help="Folder for shadow-test reports and copied example overlays.",
    )
    parser.add_argument(
        "--pair-labels",
        type=Path,
        default=None,
        help=(
            "Optional CSV with fragment_a_id, fragment_b_id and is_positive/"
            "is_adjacent labels for true adjacent-pair evaluation."
        ),
    )
    parser.add_argument(
        "--fragment-groups",
        type=Path,
        default=None,
        help=(
            "Optional CSV with fragment_id and vase_group/group. Used only as "
            "weak proxy labels when true adjacent labels are unavailable."
        ),
    )
    parser.add_argument(
        "--allow-capture-batch-proxy",
        action="store_true",
        help=(
            "If no explicit group labels exist, infer very weak groups from "
            "WhatsApp filename HH.MM capture batches. This is for visual triage "
            "only and is not treated as a same-vase label."
        ),
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    main_output_root = args.main_output_root.resolve()
    repair_root = args.repair_benchmark_root.resolve()
    output_root = args.output_root.resolve()
    output_root.mkdir(parents=True, exist_ok=True)

    matches_path = main_output_root / "matches" / "fragment_matches.json"
    if not matches_path.exists():
        print(f"Main match JSON not found: {matches_path}", file=sys.stderr)
        return 2

    repair_items = load_calibration_items(repair_root)
    if not repair_items:
        print(f"No RePAIR calibration items found under: {repair_root}", file=sys.stderr)
        return 2

    model = train_repair_calibration_model(repair_items, repair_root)
    payload = json.loads(matches_path.read_text(encoding="utf-8"))
    matches = [match for match in payload.get("matches", []) if isinstance(match, dict)]
    if not matches:
        print(f"No matches found in: {matches_path}", file=sys.stderr)
        return 2

    labels, label_mode, label_note = load_evaluation_labels(
        args=args,
        main_output_root=main_output_root,
        matches=matches,
    )
    group_template_path = None
    if labels is None:
        group_template_path = write_fragment_group_template(output_root, main_output_root, matches)
    scored = score_main_matches(matches, model, labels)
    write_pairwise_results(output_root / "main_dataset_calibration_pairwise_results.csv", scored)

    metric_rows, metric_summary = build_metric_outputs(scored, label_mode)
    write_metrics_csv(output_root / "main_dataset_calibration_metrics.csv", metric_rows)

    changed_rows = build_changed_ranking_rows(scored)
    write_csv(output_root / "main_dataset_calibration_changed_rankings.csv", changed_rows)

    examples = write_examples(scored, main_output_root, output_root, label_mode)
    report_path = output_root / "main_dataset_calibration_test_report.md"
    write_report(
        path=report_path,
        main_output_root=main_output_root,
        repair_root=repair_root,
        payload=payload,
        model=model,
        label_mode=label_mode,
        label_note=label_note,
        group_template_path=group_template_path,
        metric_rows=metric_rows,
        metric_summary=metric_summary,
        changed_rows=changed_rows,
        examples=examples,
    )
    write_json(
        output_root / "main_dataset_calibration_test_summary.json",
        {
            "schema_version": "1.0",
            "task": "main_dataset_calibration_shadow_test",
            "created_at_utc": datetime.now(timezone.utc).isoformat(),
            "main_output_root": str(main_output_root),
            "repair_benchmark_root": str(repair_root),
            "match_count": len(scored),
            "fragment_count": int(payload.get("fragment_count", 0) or 0),
            "label_mode": label_mode,
            "label_note": label_note,
            "fragment_group_template": str(group_template_path) if group_template_path else None,
            "model": model_metadata(model),
            "metrics": metric_summary,
            "example_count": len(examples),
        },
    )

    print(f"Report: {report_path}")
    print(f"Pairwise CSV: {output_root / 'main_dataset_calibration_pairwise_results.csv'}")
    print(f"Metrics CSV: {output_root / 'main_dataset_calibration_metrics.csv'}")
    print(f"Changed rankings CSV: {output_root / 'main_dataset_calibration_changed_rankings.csv'}")
    print(f"Examples: {output_root / 'examples'}")
    return 0


def train_repair_calibration_model(items: list[dict[str, Any]], repair_root: Path) -> CalibrationModel:
    feature_matrix = np.vstack([item["features"] for item in items]).astype(np.float64)
    labels = np.asarray([float(item["label"]) for item in items], dtype=np.float64)
    mean_values = feature_matrix.mean(axis=0)
    std_values = feature_matrix.std(axis=0)
    std_values[std_values <= 1e-9] = 1.0
    standardized = (feature_matrix - mean_values.reshape(1, -1)) / std_values.reshape(1, -1)
    weights = fit_logistic_regression(standardized, labels, l2=0.1)
    positive_count = int(labels.sum())
    return CalibrationModel(
        mean=mean_values,
        std=std_values,
        weights=weights,
        training_item_count=len(items),
        training_positive_count=positive_count,
        training_negative_count=len(items) - positive_count,
        source=str(repair_root),
    )


def score_main_matches(
    matches: list[dict[str, Any]],
    model: CalibrationModel,
    labels: dict[str, bool] | None,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for match in matches:
        features = np.asarray(calibration_features(match), dtype=np.float64)
        z = (features - model.mean) / model.std
        design = np.concatenate([np.asarray([1.0], dtype=np.float64), z])
        calibrated_logit = float(design @ model.weights)
        calibrated_probability = float(1.0 / (1.0 + math.exp(-max(-30.0, min(30.0, calibrated_logit)))))
        key = pair_key(str(match.get("fragment_a_id")), str(match.get("fragment_b_id")))
        label_value = labels.get(key) if labels is not None and key in labels else None
        components = match.get("score_components", {}) or {}
        base_score = float(match.get("match_score", 0.0) or 0.0)
        confidence = float(match.get("confidence", base_score) or 0.0)
        rows.append(
            {
                "puzzle": "main_dataset",
                "pair_key": key,
                "match_id": str(match.get("match_id", "")),
                "fragment_a_id": str(match.get("fragment_a_id", "")),
                "fragment_b_id": str(match.get("fragment_b_id", "")),
                "edge_candidate_a_id": str(match.get("edge_candidate_a_id", "")),
                "edge_candidate_b_id": str(match.get("edge_candidate_b_id", "")),
                "is_positive": bool(label_value) if label_value is not None else None,
                "base_score": base_score,
                "match_score": base_score,
                "confidence_score": confidence,
                "geometry_score": float(components.get("geometry_score", base_score) or 0.0),
                "contact_length_ratio": float(match.get("contact_length_ratio", 0.0) or 0.0),
                "calibrated_score": calibrated_logit,
                "calibrated_probability": calibrated_probability,
                "status": str(match.get("status", "")),
                "overlay": str((match.get("outputs") or {}).get("overlay", "")),
            }
        )
    add_ranks(rows, "match_score", "baseline_rank")
    add_ranks(rows, "confidence_score", "confidence_rank")
    add_ranks(rows, "calibrated_score", "calibrated_rank")
    for row in rows:
        row["rank_delta_calibrated_minus_baseline"] = int(row["calibrated_rank"]) - int(row["baseline_rank"])
        row["rank_abs_delta"] = abs(int(row["rank_delta_calibrated_minus_baseline"]))
        row["top10_baseline"] = int(row["baseline_rank"]) <= 10
        row["top10_calibrated"] = int(row["calibrated_rank"]) <= 10
    return rows


def add_ranks(rows: list[dict[str, Any]], score_key: str, rank_key: str) -> None:
    ordered = sorted(rows, key=lambda row: (-float(row.get(score_key, 0.0) or 0.0), str(row["pair_key"])))
    for rank, row in enumerate(ordered, start=1):
        row[rank_key] = rank


def load_evaluation_labels(
    args: argparse.Namespace,
    main_output_root: Path,
    matches: list[dict[str, Any]],
) -> tuple[dict[str, bool] | None, str, str]:
    if args.pair_labels is not None:
        labels = load_pair_labels(args.pair_labels.resolve())
        return labels, "true_adjacent_pair_labels", (
            f"Loaded explicit pair labels from {args.pair_labels.resolve()}. "
            "Labels are used only after runtime scores are computed."
        )

    groups: dict[str, str] = {}
    if args.fragment_groups is not None:
        groups = load_fragment_groups(args.fragment_groups.resolve())
        source_note = f"Loaded proxy fragment groups from {args.fragment_groups.resolve()}."
    else:
        groups = infer_fragment_groups_from_metadata(main_output_root / "metadata")
        source_note = "Tried to infer proxy vase groups from metadata attributes and source folders."

    labels = labels_from_groups(matches, groups)
    if labels:
        return labels, "proxy_same_group_labels", (
            f"{source_note} Pairs within the same explicit group are weak positives; "
            "pairs from different explicit groups are negatives. This is not true adjacency."
        )

    if args.allow_capture_batch_proxy:
        groups = infer_capture_batch_groups(main_output_root / "metadata")
        labels = labels_from_groups(matches, groups)
        if labels:
            return labels, "capture_batch_proxy_labels", (
                "No explicit adjacent/vase labels were found. A very weak capture-batch proxy "
                "was inferred from WhatsApp HH.MM filenames only for visual triage. This is not "
                "a true same-vase or adjacent-pair label and should not drive integration alone."
            )

    return None, "unlabeled_shadow_test", (
        "No explicit adjacent-pair labels or reliable same-vase/proxy group labels were found "
        "for the 51-photo main dataset. Runtime calibrated scores were computed without GT, "
        "but MAP/MRR/Precision/Recall cannot be claimed for this dataset until labels are added."
    )


def load_pair_labels(path: Path) -> dict[str, bool]:
    labels: dict[str, bool] = {}
    with path.open("r", newline="", encoding="utf-8") as handle:
        for row in csv.DictReader(handle):
            fragment_a = row.get("fragment_a_id") or row.get("fragment_a") or row.get("a")
            fragment_b = row.get("fragment_b_id") or row.get("fragment_b") or row.get("b")
            if not fragment_a or not fragment_b:
                continue
            raw_label = (
                row.get("is_positive")
                or row.get("is_adjacent")
                or row.get("label")
                or row.get("positive")
                or ""
            )
            labels[pair_key(fragment_a, fragment_b)] = parse_bool(raw_label)
    return labels


def load_fragment_groups(path: Path) -> dict[str, str]:
    groups: dict[str, str] = {}
    with path.open("r", newline="", encoding="utf-8") as handle:
        for row in csv.DictReader(handle):
            fragment_id = row.get("fragment_id") or row.get("part_id") or row.get("id")
            group = first_non_empty(row.get(key) for key in GROUP_KEYS)
            if fragment_id and group:
                groups[str(fragment_id)] = str(group)
    return groups


def infer_fragment_groups_from_metadata(metadata_dir: Path) -> dict[str, str]:
    groups: dict[str, str] = {}
    if not metadata_dir.exists():
        return groups
    for path in sorted(metadata_dir.glob("*_metadata.json")):
        payload = json.loads(path.read_text(encoding="utf-8"))
        fragment_id = str(payload.get("part_id") or payload.get("part_record", {}).get("part_id") or "")
        attributes = payload.get("part_record", {}).get("attributes", {}) or {}
        group = first_non_empty(attributes.get(key) for key in GROUP_KEYS)
        if not group:
            source_path = str(payload.get("source_path") or payload.get("part_record", {}).get("image_path") or "")
            source_parent = Path(source_path.replace("\\", "/")).parent.name
            if source_parent and source_parent.lower() not in {"", ".", "raw", "data"}:
                group = source_parent
        if fragment_id and group:
            groups[fragment_id] = str(group)
    return groups if len(set(groups.values())) >= 2 else {}


def infer_capture_batch_groups(metadata_dir: Path) -> dict[str, str]:
    groups: dict[str, str] = {}
    if not metadata_dir.exists():
        return groups
    for path in sorted(metadata_dir.glob("*_metadata.json")):
        payload = json.loads(path.read_text(encoding="utf-8"))
        fragment_id = str(payload.get("part_id") or payload.get("part_record", {}).get("part_id") or "")
        filename = str(payload.get("filename") or payload.get("part_record", {}).get("display_name") or "")
        normalized = filename.replace("_", " ")
        marker = " at "
        if marker not in normalized:
            continue
        tail = normalized.split(marker, 1)[1]
        parts = tail.split(".")
        if len(parts) < 2:
            continue
        hour = parts[0].strip()
        minute = parts[1].strip()
        if hour.isdigit() and minute.isdigit():
            groups[fragment_id] = f"capture_{hour}.{minute}"
    return groups if len(set(groups.values())) >= 2 else {}


def labels_from_groups(matches: list[dict[str, Any]], groups: dict[str, str]) -> dict[str, bool]:
    if len(set(groups.values())) < 2:
        return {}
    labels: dict[str, bool] = {}
    for match in matches:
        fragment_a = str(match.get("fragment_a_id", ""))
        fragment_b = str(match.get("fragment_b_id", ""))
        group_a = groups.get(fragment_a)
        group_b = groups.get(fragment_b)
        if not group_a or not group_b:
            continue
        labels[pair_key(fragment_a, fragment_b)] = group_a == group_b
    positives = sum(1 for value in labels.values() if value)
    negatives = len(labels) - positives
    if positives <= 0 or negatives <= 0:
        return {}
    return labels


def build_metric_outputs(scored: list[dict[str, Any]], label_mode: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    if not any(row["is_positive"] is not None for row in scored):
        ranking_summary = rank_shift_summary(scored)
        rows = [
            {
                "label_mode": label_mode,
                "method": "match_score",
                "map": "",
                "mrr": "",
                "precision_at_1": "",
                "precision_at_5": "",
                "precision_at_10": "",
                "recall_at_1": "",
                "recall_at_5": "",
                "recall_at_10": "",
                "hit_rate_at_1": "",
                "hit_rate_at_5": "",
                "hit_rate_at_10": "",
                "absolute_change_vs_match_score": "",
                "relative_change_vs_match_score_percent": "",
                **ranking_summary,
            },
            {
                "label_mode": label_mode,
                "method": "calibrated_score",
                "map": "",
                "mrr": "",
                "precision_at_1": "",
                "precision_at_5": "",
                "precision_at_10": "",
                "recall_at_1": "",
                "recall_at_5": "",
                "recall_at_10": "",
                "hit_rate_at_1": "",
                "hit_rate_at_5": "",
                "hit_rate_at_10": "",
                "absolute_change_vs_match_score": "",
                "relative_change_vs_match_score_percent": "",
                **ranking_summary,
            },
        ]
        return rows, {"label_mode": label_mode, "rank_shift_summary": ranking_summary}

    metric_rows: list[dict[str, Any]] = []
    metric_by_method: dict[str, dict[str, Any]] = {}
    score_keys = [
        ("match_score", "match_score"),
        ("confidence_score", "confidence"),
        ("geometry_score", "geometry_score"),
        ("contact_length_ratio", "contact_length_ratio"),
        ("calibrated_score", "calibrated_score"),
    ]
    metric_items = [
        {
            "puzzle": "main_dataset",
            "pair_key": row["pair_key"],
            "is_gt_adjacent": bool(row["is_positive"]),
            **row,
        }
        for row in scored
        if row["is_positive"] is not None
    ]
    for score_key, method in score_keys:
        rows = ranking_metric_rows(metric_items, TOP_KS, score_key=score_key)
        aggregate = aggregate_ranking_rows(rows, TOP_KS)
        metric_by_method[method] = aggregate
        metric_rows.append(flat_metric_row(label_mode, method, aggregate, None))

    baseline = metric_by_method["match_score"]
    for row in metric_rows:
        method = row["method"]
        if method == "match_score":
            continue
        comparison = compare_ranking_aggregates(baseline, metric_by_method[method])
        primary = comparison.get("mean_precision_at_10", {})
        row["absolute_change_vs_match_score"] = primary.get("absolute_change", "")
        row["relative_change_vs_match_score_percent"] = primary.get("relative_change_percent", "")
    return metric_rows, {"label_mode": label_mode, "methods": metric_by_method}


def flat_metric_row(
    label_mode: str,
    method: str,
    aggregate: dict[str, Any],
    comparison: dict[str, Any] | None,
) -> dict[str, Any]:
    row = {
        "label_mode": label_mode,
        "method": method,
        "map": aggregate.get("mean_average_precision", ""),
        "mrr": aggregate.get("mean_reciprocal_rank", ""),
        "precision_at_1": aggregate.get("mean_precision_at_1", ""),
        "precision_at_5": aggregate.get("mean_precision_at_5", ""),
        "precision_at_10": aggregate.get("mean_precision_at_10", ""),
        "recall_at_1": aggregate.get("mean_recall_at_1", ""),
        "recall_at_5": aggregate.get("mean_recall_at_5", ""),
        "recall_at_10": aggregate.get("mean_recall_at_10", ""),
        "hit_rate_at_1": aggregate.get("hit_rate_at_1", ""),
        "hit_rate_at_5": aggregate.get("hit_rate_at_5", ""),
        "hit_rate_at_10": aggregate.get("hit_rate_at_10", ""),
        "absolute_change_vs_match_score": "",
        "relative_change_vs_match_score_percent": "",
    }
    if comparison:
        primary = comparison.get("mean_precision_at_10", {})
        row["absolute_change_vs_match_score"] = primary.get("absolute_change", "")
        row["relative_change_vs_match_score_percent"] = primary.get("relative_change_percent", "")
    return row


def build_changed_ranking_rows(scored: list[dict[str, Any]]) -> list[dict[str, Any]]:
    rows = sorted(
        scored,
        key=lambda row: (
            -int(row["rank_abs_delta"]),
            int(row["calibrated_rank"]),
            str(row["pair_key"]),
        ),
    )
    output: list[dict[str, Any]] = []
    for row in rows:
        baseline_top10 = bool(row["top10_baseline"])
        calibrated_top10 = bool(row["top10_calibrated"])
        if baseline_top10 and calibrated_top10 and int(row["rank_abs_delta"]) <= 2:
            continue
        movement = "promoted_by_calibration" if int(row["rank_delta_calibrated_minus_baseline"]) < 0 else "demoted_by_calibration"
        if baseline_top10 and not calibrated_top10:
            movement = "left_top10_after_calibration"
        elif calibrated_top10 and not baseline_top10:
            movement = "entered_top10_after_calibration"
        output.append(
            {
                "movement": movement,
                "pair_key": row["pair_key"],
                "fragment_a_id": row["fragment_a_id"],
                "fragment_b_id": row["fragment_b_id"],
                "is_positive": nullable_bool(row["is_positive"]),
                "baseline_rank": row["baseline_rank"],
                "calibrated_rank": row["calibrated_rank"],
                "rank_delta_calibrated_minus_baseline": row["rank_delta_calibrated_minus_baseline"],
                "match_score": round(float(row["match_score"]), 6),
                "confidence_score": round(float(row["confidence_score"]), 6),
                "calibrated_score": round(float(row["calibrated_score"]), 6),
                "calibrated_probability": round(float(row["calibrated_probability"]), 6),
                "status": row["status"],
                "overlay": row["overlay"],
            }
        )
    return output


def write_examples(
    scored: list[dict[str, Any]],
    main_output_root: Path,
    output_root: Path,
    label_mode: str,
) -> list[dict[str, Any]]:
    examples_dir = output_root / "examples"
    compatibility_dir = output_root / "main_dataset_calibration_examples"
    examples_dir.mkdir(parents=True, exist_ok=True)
    compatibility_dir.mkdir(parents=True, exist_ok=True)

    examples: list[dict[str, Any]] = []
    if label_mode != "unlabeled_shadow_test":
        examples.extend(select_labeled_examples(scored))
    else:
        examples.extend(select_unlabeled_examples(scored))

    written: list[dict[str, Any]] = []
    used_names: set[str] = set()
    for index, example in enumerate(examples, start=1):
        source_path = resolve_overlay_path(example["overlay"], main_output_root)
        if source_path is None:
            continue
        safe_name = safe_filename(
            f"{index:02d}_{example['case_type']}_{example['fragment_a_id']}__{example['fragment_b_id']}.png"
        )
        if safe_name in used_names:
            continue
        used_names.add(safe_name)
        target_path = examples_dir / safe_name
        compatibility_path = compatibility_dir / safe_name
        shutil.copyfile(source_path, target_path)
        shutil.copyfile(source_path, compatibility_path)
        record = dict(example)
        record["image_path"] = str(target_path)
        record["compatibility_image_path"] = str(compatibility_path)
        written.append(record)
    write_csv(output_root / "main_dataset_calibration_examples.csv", written)
    return written


def select_labeled_examples(scored: list[dict[str, Any]]) -> list[dict[str, Any]]:
    positives = [row for row in scored if row["is_positive"]]
    improved = [
        row
        for row in positives
        if int(row["calibrated_rank"]) < int(row["baseline_rank"])
        and (int(row["calibrated_rank"]) <= 10 or int(row["baseline_rank"]) > 10)
    ]
    worsened = [
        row
        for row in positives
        if int(row["calibrated_rank"]) > int(row["baseline_rank"])
        and (int(row["baseline_rank"]) <= 10 or int(row["calibrated_rank"]) > 10)
    ]
    stable = [
        row
        for row in positives
        if abs(int(row["calibrated_rank"]) - int(row["baseline_rank"])) <= 1
    ]
    examples: list[dict[str, Any]] = []
    examples.extend(example_records(improved, "calibrated_improved_positive", 2, ascending=True))
    examples.extend(example_records(worsened, "calibrated_worsened_positive", 2, ascending=False))
    examples.extend(example_records(stable, "stable_positive", 2, ascending=True))
    return examples


def select_unlabeled_examples(scored: list[dict[str, Any]]) -> list[dict[str, Any]]:
    promoted = [row for row in scored if int(row["rank_delta_calibrated_minus_baseline"]) < 0]
    demoted = [row for row in scored if int(row["rank_delta_calibrated_minus_baseline"]) > 0]
    stable = [row for row in scored if abs(int(row["rank_delta_calibrated_minus_baseline"])) <= 1]
    examples: list[dict[str, Any]] = []
    examples.extend(example_records(promoted, "visual_review_promoted_by_calibration", 2, ascending=True))
    examples.extend(example_records(demoted, "visual_review_demoted_by_calibration", 2, ascending=False))
    examples.extend(example_records(stable, "visual_review_stable_ranking", 2, ascending=True))
    return examples


def example_records(rows: list[dict[str, Any]], case_type: str, limit: int, ascending: bool) -> list[dict[str, Any]]:
    ordered = sorted(
        rows,
        key=lambda row: (
            int(row["rank_delta_calibrated_minus_baseline"]) if ascending else -int(row["rank_delta_calibrated_minus_baseline"]),
            int(row["calibrated_rank"]),
            str(row["pair_key"]),
        ),
    )
    records: list[dict[str, Any]] = []
    for row in ordered[:limit]:
        records.append(
            {
                "case_type": case_type,
                "pair_key": row["pair_key"],
                "fragment_a_id": row["fragment_a_id"],
                "fragment_b_id": row["fragment_b_id"],
                "is_positive": nullable_bool(row["is_positive"]),
                "baseline_rank": row["baseline_rank"],
                "calibrated_rank": row["calibrated_rank"],
                "match_score": round(float(row["match_score"]), 6),
                "calibrated_score": round(float(row["calibrated_score"]), 6),
                "overlay": row["overlay"],
            }
        )
    return records


def write_report(
    path: Path,
    main_output_root: Path,
    repair_root: Path,
    payload: dict[str, Any],
    model: CalibrationModel,
    label_mode: str,
    label_note: str,
    group_template_path: Path | None,
    metric_rows: list[dict[str, Any]],
    metric_summary: dict[str, Any],
    changed_rows: list[dict[str, Any]],
    examples: list[dict[str, Any]],
) -> None:
    _ = metric_summary
    top10_summary = {
        "top10_overlap_count": "",
        "top10_overlap_ratio": "",
        "changed_top10_count": "",
    }
    if metric_rows:
        top10_summary.update(
            {
                "top10_overlap_count": metric_rows[0].get("top10_overlap_count", ""),
                "top10_overlap_ratio": metric_rows[0].get("top10_overlap_ratio", ""),
                "changed_top10_count": metric_rows[0].get("changed_top10_count", ""),
            }
        )
    lines = [
        "# Main Dataset Calibration Shadow Test",
        "",
        f"Generated UTC: {datetime.now(timezone.utc).isoformat()}",
        "",
        "## Scope",
        "",
        f"- Main output root: `{main_output_root}`",
        f"- RePAIR calibration source: `{repair_root}`",
        f"- Main fragment count: {payload.get('fragment_count', 0)}",
        f"- Main candidate pair count: {payload.get('match_count', len(changed_rows))}",
        "- Application integration: not performed in this shadow test.",
        "",
        "## Calibration Model",
        "",
        "- Runtime scoring uses only match feature values.",
        "- Ground-truth adjacency is not used while scoring the main dataset.",
        f"- Feature schema: {', '.join(calibration_feature_schema())}",
        f"- RePAIR training items: {model.training_item_count}",
        f"- RePAIR positives / negatives: {model.training_positive_count} / {model.training_negative_count}",
        "- Model: L2-regularized logistic regression trained on existing RePAIR benchmark labels.",
        "",
        "## Main Dataset Labels",
        "",
        f"- Label mode: `{label_mode}`",
        f"- Note: {label_note}",
    ]
    if group_template_path is not None:
        lines.extend(
            [
                f"- Fragment group template: `{group_template_path}`",
                "- Fill this CSV with real `vase_group` values to rerun proxy same-vase evaluation.",
            ]
        )
    lines.append("")
    if label_mode == "unlabeled_shadow_test":
        lines.extend(
            [
                "## Quantitative Evaluation",
                "",
                (
                    "MAP, MRR, Precision@K, Recall@K, and HitRate@K are not reported for the "
                    "main 51-photo dataset because no reliable adjacent or same-vase labels were found."
                ),
                "",
                "This is still useful as a shadow test: it shows which candidates would move if calibrated "
                "ranking were enabled, and it produces copied overlays for visual inspection.",
                "",
            ]
        )
    else:
        lines.extend(
            [
                "## Quantitative Evaluation",
                "",
                "| Method | MAP | MRR | P@1 | P@5 | P@10 | R@1 | R@5 | R@10 | Hit@1 | Hit@5 | Hit@10 | Delta P@10 vs match_score |",
                "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
            ]
        )
        for row in metric_rows:
            lines.append(
                "| "
                f"{row.get('method')} | "
                f"{fmt(row.get('map'))} | "
                f"{fmt(row.get('mrr'))} | "
                f"{fmt(row.get('precision_at_1'))} | "
                f"{fmt(row.get('precision_at_5'))} | "
                f"{fmt(row.get('precision_at_10'))} | "
                f"{fmt(row.get('recall_at_1'))} | "
                f"{fmt(row.get('recall_at_5'))} | "
                f"{fmt(row.get('recall_at_10'))} | "
                f"{fmt(row.get('hit_rate_at_1'))} | "
                f"{fmt(row.get('hit_rate_at_5'))} | "
                f"{fmt(row.get('hit_rate_at_10'))} | "
                f"{fmt(row.get('absolute_change_vs_match_score'), signed=True)} |"
            )
        lines.append("")
    shift = rank_shift_summary_from_changed_rows(changed_rows)
    lines.extend(
        [
            "## Ranking Shift Summary",
            "",
            f"- Changed ranking rows written: {len(changed_rows)}",
            f"- Top-10 overlap count: {top10_summary.get('top10_overlap_count')}",
            f"- Top-10 overlap ratio: {fmt(top10_summary.get('top10_overlap_ratio'))}",
            f"- Changed top-10 membership count: {top10_summary.get('changed_top10_count')}",
            f"- Entered top 10 after calibration: {shift.get('entered_top10_after_calibration', 0)}",
            f"- Left top 10 after calibration: {shift.get('left_top10_after_calibration', 0)}",
            f"- Promoted by calibration: {shift.get('promoted_by_calibration', 0)}",
            f"- Demoted by calibration: {shift.get('demoted_by_calibration', 0)}",
            "",
            "## Example Overlays",
            "",
        ]
    )
    for example in examples:
        lines.append(
            "- "
            f"{example.get('case_type')}: "
            f"{example.get('fragment_a_id')} / {example.get('fragment_b_id')} "
            f"baseline rank {example.get('baseline_rank')} -> calibrated rank {example.get('calibrated_rank')} "
            f"`{example.get('image_path')}`"
        )
    lines.extend(
        [
            "",
            "## Integration Decision",
            "",
            (
                "Do not integrate calibrated ranking into the live application from this shadow test alone "
                "unless labelled or expert-reviewed top-10 quality confirms that candidate quality does not "
                "drop on the main photo dataset."
            ),
            "",
        ]
    )
    if label_mode == "unlabeled_shadow_test":
        lines.extend(
            [
                (
                    "Current decision: hold integration. The RePAIR-calibrated model can be inspected visually, "
                    "but the 51-photo dataset needs explicit adjacent-pair labels, same-vase group labels, or "
                    "expert review labels before it can justify changing the application ranking."
                ),
                "",
            ]
        )
    path.write_text("\n".join(lines), encoding="utf-8")


def write_pairwise_results(path: Path, scored: list[dict[str, Any]]) -> None:
    fieldnames = [
        "pair_key",
        "match_id",
        "fragment_a_id",
        "fragment_b_id",
        "edge_candidate_a_id",
        "edge_candidate_b_id",
        "is_positive",
        "match_score",
        "confidence_score",
        "geometry_score",
        "contact_length_ratio",
        "calibrated_score",
        "calibrated_probability",
        "baseline_rank",
        "confidence_rank",
        "calibrated_rank",
        "rank_delta_calibrated_minus_baseline",
        "top10_baseline",
        "top10_calibrated",
        "status",
        "overlay",
    ]
    rows: list[dict[str, Any]] = []
    for row in sorted(scored, key=lambda item: int(item["calibrated_rank"])):
        rows.append({key: csv_value(row.get(key)) for key in fieldnames})
    write_csv(path, rows, fieldnames)


def write_fragment_group_template(
    output_root: Path,
    main_output_root: Path,
    matches: list[dict[str, Any]],
) -> Path:
    metadata_by_fragment = load_metadata_index(main_output_root / "metadata")
    fragment_ids = sorted(
        {
            str(match.get("fragment_a_id", ""))
            for match in matches
            if str(match.get("fragment_a_id", ""))
        }
        | {
            str(match.get("fragment_b_id", ""))
            for match in matches
            if str(match.get("fragment_b_id", ""))
        }
    )
    rows = []
    for fragment_id in fragment_ids:
        metadata = metadata_by_fragment.get(fragment_id, {})
        rows.append(
            {
                "fragment_id": fragment_id,
                "vase_group": "",
                "source_filename": metadata.get("filename", ""),
                "source_path": metadata.get("source_path", ""),
            }
        )
    path = output_root / "main_dataset_fragment_groups_template.csv"
    write_csv(path, rows, ["fragment_id", "vase_group", "source_filename", "source_path"])
    return path


def load_metadata_index(metadata_dir: Path) -> dict[str, dict[str, Any]]:
    index: dict[str, dict[str, Any]] = {}
    if not metadata_dir.exists():
        return index
    for path in metadata_dir.glob("*_metadata.json"):
        payload = json.loads(path.read_text(encoding="utf-8"))
        fragment_id = str(payload.get("part_id") or payload.get("part_record", {}).get("part_id") or "")
        if fragment_id:
            index[fragment_id] = payload
    return index


def write_metrics_csv(path: Path, rows: list[dict[str, Any]]) -> None:
    fieldnames = [
        "label_mode",
        "method",
        "map",
        "mrr",
        "precision_at_1",
        "precision_at_5",
        "precision_at_10",
        "recall_at_1",
        "recall_at_5",
        "recall_at_10",
        "hit_rate_at_1",
        "hit_rate_at_5",
        "hit_rate_at_10",
        "absolute_change_vs_match_score",
        "relative_change_vs_match_score_percent",
        "top10_overlap_count",
        "top10_overlap_ratio",
        "changed_top10_count",
    ]
    write_csv(path, rows, fieldnames)


def write_csv(path: Path, rows: list[dict[str, Any]], fieldnames: list[str] | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if fieldnames is None:
        keys: list[str] = []
        for row in rows:
            for key in row.keys():
                if key not in keys:
                    keys.append(key)
        fieldnames = keys
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames, extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            writer.writerow({key: csv_value(row.get(key)) for key in fieldnames})


def write_json(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")


def rank_shift_summary(scored: list[dict[str, Any]]) -> dict[str, Any]:
    baseline_top = {row["pair_key"] for row in scored if int(row["baseline_rank"]) <= 10}
    calibrated_top = {row["pair_key"] for row in scored if int(row["calibrated_rank"]) <= 10}
    overlap = len(baseline_top & calibrated_top)
    return {
        "top10_overlap_count": overlap,
        "top10_overlap_ratio": round(overlap / max(1, len(baseline_top | calibrated_top)), 6),
        "changed_top10_count": len(baseline_top ^ calibrated_top),
    }


def rank_shift_summary_from_changed_rows(rows: list[dict[str, Any]]) -> dict[str, int]:
    summary = {
        "entered_top10_after_calibration": 0,
        "left_top10_after_calibration": 0,
        "promoted_by_calibration": 0,
        "demoted_by_calibration": 0,
    }
    for row in rows:
        movement = str(row.get("movement", ""))
        if movement in summary:
            summary[movement] += 1
    return summary


def scored_top_pairs(metric_summary: dict[str, Any], method: str) -> set[str]:
    _ = metric_summary, method
    return set()


def top_k_overlap(left: set[str], right: set[str]) -> dict[str, Any]:
    if not left and not right:
        return {}
    overlap = len(left & right)
    return {
        "top10_overlap_count": overlap,
        "top10_overlap_ratio": round(overlap / max(1, len(left | right)), 6),
        "changed_top10_count": len(left ^ right),
    }


def resolve_overlay_path(overlay: str, main_output_root: Path) -> Path | None:
    if not overlay:
        return None
    candidate = Path(overlay)
    candidates = []
    if candidate.is_absolute():
        candidates.append(candidate)
    candidates.append(PROJECT_ROOT / candidate)
    candidates.append(main_output_root / candidate)
    candidates.append(main_output_root / "matches" / candidate.name)
    for path in candidates:
        resolved = path.resolve()
        if resolved.exists():
            return resolved
    return None


def pair_key(fragment_a: str, fragment_b: str) -> str:
    left, right = sorted((str(fragment_a), str(fragment_b)))
    return f"{left}|{right}"


def parse_bool(value: Any) -> bool:
    return str(value).strip().lower() in {"1", "true", "yes", "y", "positive", "adjacent", "same"}


def first_non_empty(values: Any) -> str:
    for value in values:
        if value is not None and str(value).strip():
            return str(value).strip()
    return ""


def csv_value(value: Any) -> Any:
    if value is None:
        return ""
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, float):
        return round(value, 6)
    return value


def nullable_bool(value: Any) -> str:
    if value is None:
        return ""
    return "true" if bool(value) else "false"


def safe_filename(value: str) -> str:
    safe = []
    for char in value:
        if char.isalnum() or char in {"-", "_", "."}:
            safe.append(char)
        else:
            safe.append("_")
    return "".join(safe)[:180]


def fmt(value: Any, signed: bool = False) -> str:
    if value in {"", None}:
        return "-"
    try:
        number = float(value)
    except (TypeError, ValueError):
        return str(value)
    sign = "+" if signed else ""
    return f"{number:{sign}.3f}"


def model_metadata(model: CalibrationModel) -> dict[str, Any]:
    return {
        "method": "repair_feature_logistic_regression",
        "model_version": "repair_l2_logistic_shadow_v1",
        "feature_schema": calibration_feature_schema(),
        "training_item_count": model.training_item_count,
        "training_positive_count": model.training_positive_count,
        "training_negative_count": model.training_negative_count,
        "source": model.source,
        "weights": [round(float(value), 8) for value in model.weights.tolist()],
        "mean": [round(float(value), 8) for value in model.mean.tolist()],
        "std": [round(float(value), 8) for value in model.std.tolist()],
    }


if __name__ == "__main__":
    raise SystemExit(main())
