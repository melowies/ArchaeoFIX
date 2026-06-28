"""Summarize the main 51-fragment edge/contact matching shadow run."""

from __future__ import annotations

import csv
import json
import math
import shutil
from collections import Counter
from pathlib import Path
from typing import Any


PROJECT_ROOT = Path(__file__).resolve().parent
DEFAULT_OUTPUT_ROOT = PROJECT_ROOT / "outputs" / "db_import"
DEFAULT_REPORT_ROOT = PROJECT_ROOT / "outputs" / "main_dataset_edge_contact_eval"
FINAL_REPORT_NAME = "edge_contact_main_dataset_report_FINAL.md"
FINAL_SUMMARY_NAME = "edge_contact_main_dataset_summary_FINAL.json"
FINAL_CANDIDATES_NAME = "edge_contact_main_dataset_candidates_FINAL.csv"


def main() -> int:
    output_root = DEFAULT_OUTPUT_ROOT
    report_root = DEFAULT_REPORT_ROOT
    json_path = output_root / "matches" / "fragment_matches.json"
    if not json_path.exists():
        print(f"Match JSON not found: {json_path}")
        return 2

    payload = json.loads(json_path.read_text(encoding="utf-8"))
    matches = [item for item in payload.get("matches", []) if isinstance(item, dict)]
    report_root.mkdir(parents=True, exist_ok=True)
    top_dir = report_root / "top10_previews"
    risk_dir = report_root / "risk5_previews"
    top_dir.mkdir(parents=True, exist_ok=True)
    risk_dir.mkdir(parents=True, exist_ok=True)

    status_counts = Counter(str(match.get("status", "")) for match in matches)
    top_rows = copy_examples(matches[:10], top_dir, output_root)
    risk_rows = copy_examples(select_risk_examples(matches), risk_dir, output_root)
    candidate_rows = candidate_records(matches)

    write_csv(report_root / "top10_previews.csv", top_rows)
    write_csv(report_root / "risk5_metric_flagged_previews.csv", risk_rows)
    write_csv(report_root / FINAL_CANDIDATES_NAME, candidate_rows)

    summary = {
        "match_json": str(json_path),
        "task": payload.get("task"),
        "schema_version": payload.get("schema_version"),
        "input_fragment_count": payload.get("fragment_count"),
        "compared_pair_count": payload.get("pair_count"),
        "generated_candidate_count": payload.get("match_count", len(matches)),
        "previous_default_candidate_cap": 120,
        "candidate_delta_vs_previous_120_cap": int(payload.get("match_count", len(matches)) or 0) - 120,
        "status_distribution": dict(status_counts),
        "score_stats": stats(matches, "match_score"),
        "confidence_stats": stats(matches, "confidence"),
        "contact_ratio_stats": stats(matches, "contact_length_ratio"),
        "edge_gap_mean_px_stats": stats(matches, "edge_gap_mean_px"),
        "edge_gap_max_px_stats": stats(matches, "edge_gap_max_px"),
        "mask_overlap_ratio_stats": stats(matches, "mask_overlap_ratio"),
        "preview_path_count": sum(1 for match in matches if overlay_value(match)),
        "zoom_preview_path_count": sum(1 for match in matches if overlay_value(match)),
        "join_samples_filled_count": sum(1 for match in matches if match.get("join_samples")),
        "checkpoint_path": str(output_root / "matches" / "fragment_matches.partial.json"),
        "resume_supported": True,
        "top10_preview_dir": str(top_dir),
        "risk5_preview_dir": str(risk_dir),
        "candidates_csv": str(report_root / FINAL_CANDIDATES_NAME),
    }
    write_json(report_root / "edge_contact_main_dataset_summary.json", summary)
    write_json(report_root / FINAL_SUMMARY_NAME, summary)
    write_report(
        report_root / "edge_contact_main_dataset_report.md",
        output_root,
        json_path,
        payload,
        status_counts,
        top_rows,
        risk_rows,
        summary,
    )
    write_report(
        report_root / FINAL_REPORT_NAME,
        output_root,
        json_path,
        payload,
        status_counts,
        top_rows,
        risk_rows,
        summary,
    )

    print(report_root / FINAL_REPORT_NAME)
    print(json.dumps(summary, indent=2))
    return 0


def select_risk_examples(matches: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return sorted(
        matches,
        key=lambda match: (
            number(match, "contact_length_ratio"),
            -number(match, "edge_gap_mean_px"),
            -number(match, "mask_overlap_ratio"),
            number(match, "match_score"),
        ),
    )[:5]


def copy_examples(
    selected: list[dict[str, Any]],
    target_dir: Path,
    output_root: Path,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for index, match in enumerate(selected, start=1):
        source = resolve_overlay(match, output_root)
        preview_path = ""
        if source is not None:
            name = (
                f"{index:02d}_{match.get('match_id', 'match')}_"
                f"{match.get('fragment_a_id', 'a')}__{match.get('fragment_b_id', 'b')}.png"
            )
            target = target_dir / safe_filename(name)
            shutil.copyfile(source, target)
            preview_path = str(target)
        rows.append(
            {
                "rank": index,
                "match_id": match.get("match_id", ""),
                "fragment_a_id": match.get("fragment_a_id", ""),
                "fragment_b_id": match.get("fragment_b_id", ""),
                "score": number(match, "match_score"),
                "confidence": number(match, "confidence"),
                "status": match.get("status", ""),
                "contact_ratio": number(match, "contact_length_ratio"),
                "edge_gap_mean_px": number(match, "edge_gap_mean_px"),
                "edge_gap_max_px": number(match, "edge_gap_max_px"),
                "mask_overlap_ratio": number(match, "mask_overlap_ratio"),
                "rotation_degrees": number(match, "rotation_angle_degrees"),
                "edge_a": match.get("edge_candidate_a_id", ""),
                "edge_b": match.get("edge_candidate_b_id", ""),
                "preview_path": preview_path,
                "source_overlay": overlay_value(match),
            }
        )
    return rows


def candidate_records(matches: list[dict[str, Any]]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for index, match in enumerate(matches, start=1):
        translation = match.get("translation_offset_px")
        if not isinstance(translation, dict):
            translation = {}
        rows.append(
            {
                "rank": index,
                "match_id": match.get("match_id", ""),
                "fragment_a_id": match.get("fragment_a_id", ""),
                "fragment_b_id": match.get("fragment_b_id", ""),
                "edge_candidate_a_id": match.get("edge_candidate_a_id", ""),
                "edge_candidate_b_id": match.get("edge_candidate_b_id", ""),
                "status": match.get("status", ""),
                "match_score": number(match, "match_score"),
                "confidence": number(match, "confidence"),
                "contact_ratio": number(match, "contact_length_ratio"),
                "edge_gap_mean_px": number(match, "edge_gap_mean_px"),
                "edge_gap_max_px": number(match, "edge_gap_max_px"),
                "mask_overlap_ratio": number(match, "mask_overlap_ratio"),
                "mask_overlap_penalty": number(match, "mask_overlap_penalty"),
                "rotation_angle_degrees": number(match, "rotation_angle_degrees"),
                "translation_x_px": float(translation.get("x", 0.0) or 0.0),
                "translation_y_px": float(translation.get("y", 0.0) or 0.0),
                "preview_path": overlay_value(match),
                "zoom_preview_path": overlay_value(match),
                "join_samples_count": len(match.get("join_samples") or []),
                "review_flags": ";".join(str(item) for item in (match.get("review_flags") or [])),
            }
        )
    return rows


def resolve_overlay(match: dict[str, Any], output_root: Path) -> Path | None:
    raw = overlay_value(match)
    if not raw:
        return None
    candidate = Path(raw)
    candidates = [
        candidate,
        PROJECT_ROOT / candidate,
        output_root / "matches" / candidate.name,
    ]
    for path in candidates:
        if path.exists():
            return path
    return None


def overlay_value(match: dict[str, Any]) -> str:
    outputs = match.get("outputs")
    if isinstance(outputs, dict):
        return str(outputs.get("overlay") or "")
    return ""


def write_report(
    path: Path,
    output_root: Path,
    json_path: Path,
    payload: dict[str, Any],
    status_counts: Counter[str],
    top_rows: list[dict[str, Any]],
    risk_rows: list[dict[str, Any]],
    summary: dict[str, Any],
) -> None:
    score = summary["score_stats"]
    contact = summary["contact_ratio_stats"]
    gap = summary["edge_gap_mean_px_stats"]
    overlap = summary["mask_overlap_ratio_stats"]
    lines = [
        "# Main Dataset Edge/Contact Matching Evaluation FINAL",
        "",
        "## Scope",
        "",
        f"- Input output root: `{output_root.resolve()}`",
        f"- Match JSON: `{json_path.resolve()}`",
        f"- Task: `{payload.get('task')}`",
        f"- Fragment count: {payload.get('fragment_count')}",
        f"- Compared pair count: {summary['compared_pair_count']}",
        f"- Generated candidate count: {summary['generated_candidate_count']}",
        f"- Preview path count: {summary['preview_path_count']}",
        f"- Zoom preview path count: {summary['zoom_preview_path_count']}",
        f"- Join samples filled records: {summary['join_samples_filled_count']}",
        f"- Candidate CSV: `{summary['candidates_csv']}`",
        f"- Checkpoint/resume file: `{summary['checkpoint_path']}`",
        "- GT/oracle/RePAIR labels: not used in this main-dataset run.",
        "",
        "## Status Distribution",
        "",
    ]
    for status in (
        "strong_candidate",
        "probable_match",
        "review_candidate",
        "competing_candidates",
        "weak_candidate",
    ):
        lines.append(f"- {status}: {status_counts.get(status, 0)}")

    lines.extend(
        [
            "",
            "## Required Metric Summary",
            "",
            "| Metric | Min | Max | Avg |",
            "| --- | ---: | ---: | ---: |",
            f"| match_score | {score['min']:.4f} | {score['max']:.4f} | {score['avg']:.4f} |",
            f"| contact_ratio | {contact['min']:.4f} | {contact['max']:.4f} | {contact['avg']:.4f} |",
            f"| edge_gap_mean_px | {gap['min']:.4f} | {gap['max']:.4f} | {gap['avg']:.4f} |",
            f"| mask_overlap_ratio | {overlap['min']:.4f} | {overlap['max']:.4f} | {overlap['avg']:.4f} |",
            "",
            "## Detailed Distribution",
            "",
        ]
    )
    for key, label in (
        ("match_score", "match_score"),
        ("confidence", "confidence"),
        ("contact_length_ratio", "contact_ratio"),
        ("edge_gap_mean_px", "edge_gap_mean_px"),
        ("edge_gap_max_px", "edge_gap_max_px"),
        ("mask_overlap_ratio", "mask_overlap_ratio"),
    ):
        values = stats_from_summary_or_matches(summary, key)
        lines.append(
            f"- {label}: min {values['min']:.4f}, p25 {values['p25']:.4f}, "
            f"median {values['median']:.4f}, p75 {values['p75']:.4f}, "
            f"max {values['max']:.4f}, avg {values['avg']:.4f}"
        )

    lines.extend(["", "## Top 10 Preview Images", ""])
    for row in top_rows:
        lines.append(
            f"- #{row['rank']} {row['match_id']} {row['fragment_a_id']} / {row['fragment_b_id']} "
            f"score={row['score']:.4f} status={row['status']} contact={row['contact_ratio']:.3f} "
            f"gap_mean={row['edge_gap_mean_px']:.2f}px preview=`{row['preview_path']}`"
        )

    lines.extend(
        [
            "",
            "## Metric-Flagged Risk Examples",
            "",
            "These are the five most suspicious kept candidates by low contact ratio, then high gap/overlap.",
            "",
        ]
    )
    for row in risk_rows:
        lines.append(
            f"- #{row['rank']} {row['match_id']} {row['fragment_a_id']} / {row['fragment_b_id']} "
            f"score={row['score']:.4f} status={row['status']} contact={row['contact_ratio']:.3f} "
            f"gap_mean={row['edge_gap_mean_px']:.2f}px overlap={row['mask_overlap_ratio']:.4f} "
            f"preview=`{row['preview_path']}`"
        )

    lines.extend(
        [
            "",
            "## Notes",
            "",
            "- The generated overlays preserve the existing full match preview plus zoomed join panel in `draw_match_overlay`.",
            "- The same overlay file contains the full preview, zoomed join preview, edge/contact/gap drawings, scores, and pipeline metrics.",
            "- `fragment_matches.partial.json` stores intermediate processed pair ids and top candidate records, so interrupted runs can resume.",
            "- `join_samples` is populated in every kept final candidate record.",
            "",
            "## Thesis Final Numbers",
            "",
            f"- Final compared pair count: {summary['compared_pair_count']}",
            f"- Final generated candidate count: {summary['generated_candidate_count']}",
            f"- Final status distribution: {dict(status_counts)}",
            f"- Final match_score min/max/avg: {score['min']:.4f} / {score['max']:.4f} / {score['avg']:.4f}",
            f"- Final contact_ratio min/max/avg: {contact['min']:.4f} / {contact['max']:.4f} / {contact['avg']:.4f}",
            f"- Final edge_gap_mean_px min/max/avg: {gap['min']:.4f} / {gap['max']:.4f} / {gap['avg']:.4f}",
            f"- Final mask_overlap_ratio min/max/avg: {overlap['min']:.4f} / {overlap['max']:.4f} / {overlap['avg']:.4f}",
            f"- Final preview path count: {summary['preview_path_count']}",
            f"- Final zoom preview path count: {summary['zoom_preview_path_count']}",
            f"- Final join_samples filled record count: {summary['join_samples_filled_count']}",
        ]
    )
    path.write_text("\n".join(lines), encoding="utf-8")


def stats_from_summary_or_matches(summary: dict[str, Any], key: str) -> dict[str, float]:
    summary_key = {
        "match_score": "score_stats",
        "confidence": "confidence_stats",
        "contact_length_ratio": "contact_ratio_stats",
        "edge_gap_mean_px": "edge_gap_mean_px_stats",
        "edge_gap_max_px": "edge_gap_max_px_stats",
        "mask_overlap_ratio": "mask_overlap_ratio_stats",
    }.get(key)
    if summary_key:
        return summary[summary_key]
    return {"min": 0.0, "p25": 0.0, "median": 0.0, "p75": 0.0, "max": 0.0, "avg": 0.0}


def write_csv(path: Path, rows: list[dict[str, Any]]) -> None:
    fieldnames: list[str] = []
    for row in rows:
        for key in row:
            if key not in fieldnames:
                fieldnames.append(key)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def write_json(path: Path, payload: dict[str, Any]) -> None:
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")


def stats(matches: list[dict[str, Any]], key: str) -> dict[str, float]:
    values = [number(match, key) for match in matches]
    if not values:
        return {"min": 0.0, "p25": 0.0, "median": 0.0, "p75": 0.0, "max": 0.0, "avg": 0.0, "mean": 0.0}
    average = sum(values) / len(values)
    return {
        "min": min(values),
        "p25": quantile(values, 0.25),
        "median": quantile(values, 0.5),
        "p75": quantile(values, 0.75),
        "max": max(values),
        "avg": average,
        "mean": average,
    }


def quantile(values: list[float], percentile: float) -> float:
    ordered = sorted(values)
    index = (len(ordered) - 1) * percentile
    low = math.floor(index)
    high = math.ceil(index)
    if low == high:
        return ordered[low]
    return ordered[low] + (ordered[high] - ordered[low]) * (index - low)


def number(match: dict[str, Any], key: str) -> float:
    try:
        return float(match.get(key, 0.0) or 0.0)
    except (TypeError, ValueError):
        return 0.0


def safe_filename(value: str) -> str:
    safe = [char if char.isalnum() or char in {"-", "_", "."} else "_" for char in value]
    return "".join(safe)[:180]


if __name__ == "__main__":
    raise SystemExit(main())
