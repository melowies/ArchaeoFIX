"""Generate an HTML and CSV review report for fragment matching outputs."""

from __future__ import annotations

import argparse
import csv
import html
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

PROJECT_ROOT = Path(__file__).resolve().parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from archaeofix_segmentation.io_utils import read_json  # noqa: E402
from archaeofix_segmentation.matching import (  # noqa: E402
    COMPETING_STATUS,
    PROBABLE_STATUS,
    REVIEW_STATUS,
    STRONG_STATUS,
    WEAK_STATUS,
    MatchingConfig,
    finalize_match_review_payload,
)


FILTER_ORDER = [
    ("strong", "Strong only"),
    ("probable", "Probable"),
    ("review", "Review"),
    ("weak", "Weak"),
]
FILTER_TITLES = {
    "strong": "Strong candidates",
    "probable": "Probable matches",
    "review": "Review candidates",
    "weak": "Weak candidates",
}


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Create a match review report from fragment match JSON and overlay PNGs."
    )
    parser.add_argument(
        "--matches-json",
        type=Path,
        default=PROJECT_ROOT / "outputs" / "matches" / "fragment_matches.json",
        help="Path to fragment_matches.json.",
    )
    parser.add_argument(
        "--html",
        type=Path,
        default=PROJECT_ROOT / "outputs" / "matches" / "match_review_report.html",
        help="Output HTML report path.",
    )
    parser.add_argument(
        "--csv",
        type=Path,
        default=PROJECT_ROOT / "outputs" / "matches" / "match_summary.csv",
        help="Output CSV summary path.",
    )
    parser.add_argument(
        "--final-csv",
        type=Path,
        default=PROJECT_ROOT / "outputs" / "matches" / "final_candidate_matches.csv",
        help="Output curated final CSV path.",
    )
    parser.add_argument(
        "--final-top-k-per-fragment",
        type=int,
        default=MatchingConfig.final_top_k_per_fragment,
        help="Primary final-review matches kept per fragment. Use 0 to disable.",
    )
    return parser


def load_matches(path: Path) -> dict[str, Any]:
    return read_json(path)


def get_summary_matches(payload: dict[str, Any]) -> list[dict[str, Any]]:
    matches = [match for match in payload.get("matches", []) if match.get("is_primary_match", True)]
    matches.sort(
        key=lambda item: (
            -float(item.get("match_score", 0.0)),
            -float(item.get("contact_length_ratio", 0.0)),
            item.get("fragment_a_id", ""),
            item.get("fragment_b_id", ""),
        )
    )
    return matches


def get_final_candidate_matches(payload: dict[str, Any]) -> list[dict[str, Any]]:
    matches = [
        match
        for match in get_summary_matches(payload)
        if match.get("is_primary_candidate", True) or match.get("status") == COMPETING_STATUS
    ]
    matches.sort(
        key=lambda item: (
            0 if item.get("is_primary_candidate", True) else 1,
            -float(item.get("match_score", 0.0)),
            -float(item.get("contact_length_ratio", 0.0)),
            item.get("fragment_a_id", ""),
            item.get("fragment_b_id", ""),
        )
    )
    return matches


def status_bucket(status: str | None) -> str:
    if status == STRONG_STATUS:
        return "strong"
    if status == PROBABLE_STATUS:
        return "probable"
    if status in {REVIEW_STATUS, COMPETING_STATUS}:
        return "review"
    if status == WEAK_STATUS:
        return "weak"
    return "review"


def resolve_overlay_path(raw_path: Any, report_dir: Path) -> tuple[str, str]:
    if not raw_path:
        return "", ""

    overlay_path = Path(str(raw_path))
    if not overlay_path.is_absolute():
        overlay_path = (PROJECT_ROOT / overlay_path).resolve()

    if overlay_path.exists():
        try:
            rel_path = overlay_path.relative_to(report_dir).as_posix()
        except ValueError:
            rel_path = overlay_path.as_posix()
        return overlay_path.as_posix(), rel_path

    return overlay_path.as_posix(), ""


def format_number(value: Any, digits: int = 4) -> str:
    if value is None:
        return ""
    try:
        return f"{float(value):.{digits}f}"
    except (TypeError, ValueError):
        return str(value)


def format_offset(match: dict[str, Any]) -> str:
    offset = match.get("translation_offset_px") or {}
    x = format_number(offset.get("x"), 2)
    y = format_number(offset.get("y"), 2)
    return f"({x}, {y})"


def build_card(match: dict[str, Any], index: int, overlay_rel: str) -> str:
    score = format_number(match.get("match_score"), 4)
    contact_ratio = format_number(match.get("contact_length_ratio"), 4)
    joined_length = format_number(match.get("joined_edge_length_px"), 1)
    gap_mean = format_number(match.get("edge_gap_mean_px"), 2)
    gap_max = format_number(match.get("edge_gap_max_px"), 2)
    gap_std = format_number(match.get("edge_gap_std_px"), 2)
    overlap_penalty = format_number(match.get("mask_overlap_penalty"), 4)
    rotation = format_number(match.get("rotation_angle_degrees"), 2)
    fragment_a = html.escape(str(match.get("fragment_a_id", "")))
    fragment_b = html.escape(str(match.get("fragment_b_id", "")))
    status = html.escape(str(match.get("status", "")))
    bucket = html.escape(status_bucket(str(match.get("status"))))
    match_id = html.escape(str(match.get("match_id", "")))
    system_recommendation = html.escape(
        str(match.get("system_recommendation", match.get("status", "")))
    )
    expert_decision = html.escape(str(match.get("expert_decision", "pending")))
    is_primary_candidate = "yes" if match.get("is_primary_candidate", True) else "no"
    review_flags = match.get("review_flags") or []
    if isinstance(review_flags, list):
        review_flags_text = ", ".join(str(flag) for flag in review_flags)
    else:
        review_flags_text = str(review_flags)
    competing_with = html.escape(str(match.get("competing_with_match_id") or ""))
    overlay_html = (
        f'<img src="{html.escape(overlay_rel)}" alt="Overlay for {fragment_a} and {fragment_b}">' 
        if overlay_rel
        else '<div class="overlay-missing">Overlay image not found for this match.</div>'
    )

    fields = [
        ("Score", score),
        ("Contact ratio", contact_ratio),
        ("Joined length", joined_length),
        ("Gap mean", gap_mean),
        ("Gap max", gap_max),
        ("Gap std", gap_std),
        ("Overlap penalty", overlap_penalty),
        ("System recommendation", system_recommendation),
        ("Expert decision", expert_decision),
        ("Primary candidate", is_primary_candidate),
        ("Rotation", rotation),
        ("Translation offset", html.escape(format_offset(match))),
    ]
    if competing_with:
        fields.append(("Competes with", competing_with))
    if review_flags_text:
        fields.append(("Review flags", html.escape(review_flags_text)))

    metrics = "".join(
        f'<div class="metric"><span>{label}</span><strong>{value}</strong></div>'
        for label, value in fields
    )

    return f"""
    <article class="card" data-filter-bucket="{bucket}">
      <div class="card-header">
        <div>
          <div class="card-kicker">Match #{index:03d} - {match_id}</div>
          <h3>{fragment_a} <span>+</span> {fragment_b}</h3>
        </div>
        <div class="status-pill">{status}</div>
      </div>
      <div class="review-actions" aria-label="Human review actions">
        <span>pending</span>
        <span>approved</span>
        <span>rejected</span>
        <span>needs_review</span>
      </div>
      <div class="overlay-frame">{overlay_html}</div>
      <div class="metrics-grid">{metrics}</div>
    </article>
    """


def build_section(bucket: str, title: str, matches: list[dict[str, Any]], report_dir: Path) -> str:
    cards: list[str] = []
    for index, match in enumerate(matches, start=1):
        _, overlay_rel = resolve_overlay_path(match.get("outputs", {}).get("overlay"), report_dir)
        cards.append(build_card(match, index, overlay_rel))

    if not cards:
        body = '<div class="empty-state">No primary matches in this category.</div>'
    else:
        body = "\n".join(cards)

    return f"""
    <section class="group" data-filter-section="{html.escape(bucket)}">
      <div class="group-header">
        <h2>{html.escape(title)}</h2>
        <span>{len(matches)} match{'es' if len(matches) != 1 else ''}</span>
      </div>
      <div class="card-grid">{body}</div>
    </section>
    """


def build_html(payload: dict[str, Any], matches: list[dict[str, Any]], report_dir: Path) -> str:
    grouped: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for match in matches:
        grouped[status_bucket(str(match.get("status")))].append(match)

    filter_buttons = ['<button type="button" class="active" data-filter="all">All</button>']
    for bucket, label in FILTER_ORDER:
        count = len(grouped.get(bucket, []))
        filter_buttons.append(
            f'<button type="button" data-filter="{bucket}">{html.escape(label)} ({count})</button>'
        )

    sections = []
    for bucket, _label in FILTER_ORDER:
        sections.append(build_section(bucket, FILTER_TITLES[bucket], grouped.get(bucket, []), report_dir))

    total_matches = len(matches)
    generated_at = html.escape(str(payload.get("generated_at_utc", "")))
    match_count = html.escape(str(payload.get("match_count", total_matches)))
    fragment_count = html.escape(str(payload.get("fragment_count", "")))
    pair_count = html.escape(str(payload.get("pair_count", "")))

    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Fragment Match Review Report</title>
  <style>
    :root {{
      --bg: #f6f0e8;
      --panel: #fffaf3;
      --panel-2: #f2e6d8;
      --text: #2d2018;
      --muted: #6b5a4e;
      --accent: #8b5e34;
      --accent-soft: #dbc2a7;
      --border: #d7c4b4;
      --shadow: 0 14px 32px rgba(60, 36, 20, 0.09);
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      font-family: Georgia, Cambria, "Times New Roman", serif;
      background:
        radial-gradient(circle at top left, rgba(139, 94, 52, 0.12), transparent 30%),
        radial-gradient(circle at top right, rgba(160, 99, 29, 0.08), transparent 24%),
        var(--bg);
      color: var(--text);
    }}
    header {{
      padding: 32px 24px 18px;
      border-bottom: 1px solid var(--border);
      background: linear-gradient(180deg, rgba(255, 250, 243, 0.95), rgba(246, 240, 232, 0.85));
      position: sticky;
      top: 0;
      z-index: 10;
      backdrop-filter: blur(8px);
    }}
    .wrap {{ max-width: 1400px; margin: 0 auto; }}
    h1 {{ margin: 0 0 8px; font-size: clamp(2rem, 4vw, 3.4rem); line-height: 1.05; }}
    .subtitle {{ color: var(--muted); margin: 0 0 18px; font-size: 1rem; }}
    .summary {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(170px, 1fr));
      gap: 12px;
    }}
    .summary div {{
      background: rgba(255, 250, 243, 0.8);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 12px 14px;
    }}
    .summary span {{ display: block; color: var(--muted); font-size: 0.86rem; margin-bottom: 4px; }}
    .summary strong {{ font-size: 1.1rem; }}
    .filters {{
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      margin-top: 16px;
    }}
    .filters button {{
      appearance: none;
      border: 1px solid var(--border);
      border-radius: 999px;
      background: rgba(255, 255, 255, 0.72);
      color: var(--text);
      cursor: pointer;
      font: inherit;
      font-size: 0.9rem;
      padding: 8px 12px;
    }}
    .filters button.active {{
      background: var(--accent);
      border-color: var(--accent);
      color: #fff;
    }}
    main {{ max-width: 1400px; margin: 0 auto; padding: 20px 24px 40px; }}
    .group {{ margin: 24px 0 36px; }}
    .group-header {{
      display: flex;
      align-items: baseline;
      justify-content: space-between;
      gap: 16px;
      margin-bottom: 14px;
      padding: 0 2px;
    }}
    .group-header h2 {{ margin: 0; font-size: 1.55rem; text-transform: capitalize; }}
    .group-header span {{ color: var(--muted); }}
    .card-grid {{ display: grid; gap: 16px; }}
    .card {{
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 22px;
      padding: 18px;
      box-shadow: var(--shadow);
    }}
    .card-header {{
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      gap: 16px;
      margin-bottom: 10px;
    }}
    .card-kicker {{
      font-size: 0.8rem;
      color: var(--muted);
      letter-spacing: 0.04em;
      text-transform: uppercase;
      margin-bottom: 4px;
    }}
    .card h3 {{ margin: 0; font-size: 1.2rem; line-height: 1.3; }}
    .card h3 span {{ color: var(--accent); }}
    .status-pill {{
      border-radius: 999px;
      border: 1px solid var(--border);
      padding: 7px 12px;
      font-size: 0.82rem;
      font-weight: 700;
      letter-spacing: 0.03em;
      text-transform: uppercase;
      background: #fff;
      white-space: nowrap;
    }}
    .review-actions {{
      display: flex;
      gap: 8px;
      flex-wrap: wrap;
      margin: 10px 0 14px;
    }}
    .review-actions span {{
      font-size: 0.75rem;
      text-transform: uppercase;
      letter-spacing: 0.06em;
      border-radius: 999px;
      border: 1px solid var(--accent-soft);
      padding: 5px 10px;
      background: var(--panel-2);
      color: var(--text);
    }}
    .overlay-frame {{
      background: #f4eadf;
      border: 1px solid var(--border);
      border-radius: 18px;
      overflow: hidden;
      min-height: 180px;
      display: flex;
      align-items: center;
      justify-content: center;
    }}
    .overlay-frame img {{ display: block; width: 100%; height: auto; }}
    .overlay-missing {{ color: var(--muted); padding: 18px; text-align: center; }}
    .metrics-grid {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(160px, 1fr));
      gap: 10px;
      margin-top: 14px;
    }}
    .metric {{
      border: 1px solid var(--border);
      border-radius: 14px;
      background: rgba(255, 255, 255, 0.58);
      padding: 10px 12px;
      min-height: 68px;
    }}
    .metric span {{ display: block; color: var(--muted); font-size: 0.78rem; margin-bottom: 6px; }}
    .metric strong {{ display: block; font-size: 1rem; line-height: 1.35; }}
    .empty-state {{
      border: 1px dashed var(--border);
      border-radius: 16px;
      padding: 18px;
      color: var(--muted);
      background: rgba(255, 255, 255, 0.35);
    }}
    footer {{ color: var(--muted); padding: 0 24px 28px; }}
    @media (max-width: 720px) {{
      header, main {{ padding-left: 16px; padding-right: 16px; }}
      .card-header {{ flex-direction: column; }}
      .group-header {{ flex-direction: column; align-items: flex-start; }}
    }}
  </style>
</head>
<body>
  <header>
    <div class="wrap">
      <h1>Fragment Match Review Report</h1>
      <p class="subtitle">Curated final candidates, sorted by score descending. Review the overlay and metrics before approving a likely join.</p>
      <div class="summary">
        <div><span>Generated at</span><strong>{generated_at or "Unknown"}</strong></div>
        <div><span>Fragments</span><strong>{fragment_count or "Unknown"}</strong></div>
        <div><span>Pairs checked</span><strong>{pair_count or "Unknown"}</strong></div>
        <div><span>Matches kept</span><strong>{match_count}</strong></div>
        <div><span>Final candidates shown</span><strong>{total_matches}</strong></div>
      </div>
      <div class="filters" aria-label="Report filters">
        {''.join(filter_buttons)}
      </div>
    </div>
  </header>
  <main>
    {''.join(sections)}
  </main>
  <footer class="wrap">Review labels are static markers for human evaluation; decisions can be captured in a downstream workflow if needed.</footer>
  <script>
    const buttons = document.querySelectorAll("[data-filter]");
    const cards = document.querySelectorAll("[data-filter-bucket]");
    const sections = document.querySelectorAll("[data-filter-section]");
    function applyFilter(filter) {{
      buttons.forEach((button) => button.classList.toggle("active", button.dataset.filter === filter));
      cards.forEach((card) => {{
        card.hidden = filter !== "all" && card.dataset.filterBucket !== filter;
      }});
      sections.forEach((section) => {{
        const visibleCards = section.querySelectorAll(".card:not([hidden])");
        const emptyState = section.querySelector(".empty-state");
        section.hidden = filter !== "all" && section.dataset.filterSection !== filter;
        if (emptyState) {{
          emptyState.hidden = filter !== "all" && section.dataset.filterSection !== filter;
        }}
        if (filter === "all" && visibleCards.length === 0 && !emptyState) {{
          section.hidden = true;
        }}
      }});
    }}
    buttons.forEach((button) => {{
      button.addEventListener("click", () => applyFilter(button.dataset.filter));
    }});
  </script>
</body>
</html>
"""


def write_csv(matches: list[dict[str, Any]], csv_path: Path, report_dir: Path) -> None:
    columns = [
        "rank",
        "match_id",
        "status",
        "system_recommendation",
        "expert_decision",
        "is_primary_candidate",
        "review_flags",
        "competing_edge_id",
        "competing_with_match_id",
        "fragment_a_id",
        "fragment_b_id",
        "edge_candidate_a_id",
        "edge_candidate_b_id",
        "match_score",
        "contact_length_ratio",
        "join_ratio",
        "joined_edge_length_px",
        "edge_gap_mean_px",
        "edge_gap_max_px",
        "edge_gap_std_px",
        "mask_overlap_penalty",
        "rotation_angle_degrees",
        "translation_offset_x_px",
        "translation_offset_y_px",
        "overlay_path",
        "overlay_relative_path",
    ]

    csv_path.parent.mkdir(parents=True, exist_ok=True)
    with csv_path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=columns)
        writer.writeheader()
        for rank, match in enumerate(matches, start=1):
            overlay_abs, overlay_rel = resolve_overlay_path(match.get("outputs", {}).get("overlay"), report_dir)
            offset = match.get("translation_offset_px") or {}
            review_flags = match.get("review_flags") or []
            if isinstance(review_flags, list):
                review_flags_text = ";".join(str(flag) for flag in review_flags)
            else:
                review_flags_text = str(review_flags)
            writer.writerow(
                {
                    "rank": rank,
                    "match_id": match.get("match_id", ""),
                    "status": match.get("status", ""),
                    "system_recommendation": match.get(
                        "system_recommendation",
                        match.get("status", ""),
                    ),
                    "expert_decision": match.get("expert_decision", ""),
                    "is_primary_candidate": match.get("is_primary_candidate", ""),
                    "review_flags": review_flags_text,
                    "competing_edge_id": match.get("competing_edge_id", ""),
                    "competing_with_match_id": match.get("competing_with_match_id", ""),
                    "fragment_a_id": match.get("fragment_a_id", ""),
                    "fragment_b_id": match.get("fragment_b_id", ""),
                    "edge_candidate_a_id": match.get("edge_candidate_a_id", ""),
                    "edge_candidate_b_id": match.get("edge_candidate_b_id", ""),
                    "match_score": format_number(match.get("match_score")),
                    "contact_length_ratio": format_number(match.get("contact_length_ratio")),
                    "join_ratio": format_number(match.get("join_ratio")),
                    "joined_edge_length_px": format_number(match.get("joined_edge_length_px"), 1),
                    "edge_gap_mean_px": format_number(match.get("edge_gap_mean_px"), 2),
                    "edge_gap_max_px": format_number(match.get("edge_gap_max_px"), 2),
                    "edge_gap_std_px": format_number(match.get("edge_gap_std_px"), 2),
                    "mask_overlap_penalty": format_number(match.get("mask_overlap_penalty")),
                    "rotation_angle_degrees": format_number(match.get("rotation_angle_degrees"), 2),
                    "translation_offset_x_px": format_number(offset.get("x"), 2),
                    "translation_offset_y_px": format_number(offset.get("y"), 2),
                    "overlay_path": overlay_abs,
                    "overlay_relative_path": overlay_rel,
                }
            )


def main() -> int:
    args = build_parser().parse_args()
    matches_json = args.matches_json.resolve()
    if not matches_json.exists():
        print(f"Match JSON not found: {matches_json}", file=sys.stderr)
        return 2

    payload = load_matches(matches_json)
    review_config = MatchingConfig(
        final_top_k_per_fragment=(
            None if args.final_top_k_per_fragment <= 0 else args.final_top_k_per_fragment
        )
    )
    finalize_match_review_payload(payload, review_config)
    summary_matches = get_summary_matches(payload)
    final_matches = get_final_candidate_matches(payload)
    report_dir = args.html.resolve().parent

    html_text = build_html(payload, final_matches, report_dir)
    args.html.parent.mkdir(parents=True, exist_ok=True)
    args.html.write_text(html_text, encoding="utf-8")

    write_csv(summary_matches, args.csv.resolve(), report_dir)
    write_csv(final_matches, args.final_csv.resolve(), report_dir)

    print(f"Primary matches: {len(summary_matches)}")
    print(f"Final candidates: {len(final_matches)}")
    print(f"HTML report:    {args.html.resolve()}")
    print(f"CSV summary:    {args.csv.resolve()}")
    print(f"Final CSV:      {args.final_csv.resolve()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
