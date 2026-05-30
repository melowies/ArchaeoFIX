"""Command-line runner for fragment edge/corner matching."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from archaeofix_segmentation.matching import MatchingConfig, match_output_root  # noqa: E402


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


def main() -> int:
    args = build_parser().parse_args()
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
        project_root=PROJECT_ROOT,
        limit=args.max_fragments,
        max_pairs=args.max_pairs,
        resume=args.resume,
        features_path=args.features_cache.resolve() if args.features_cache else None,
    )

    print(f"Input outputs: {output_root}")
    print(f"Match JSON:    {json_path}")
    print(f"Fragments:     {payload['fragment_count']}")
    print(f"Pairs checked:  {payload['pair_count']}")
    print(f"Matches kept:   {payload['match_count']}")
    if payload["matches"]:
        best = payload["matches"][0]
        print(
            "Best match:    "
            f"{best['fragment_a_id']} <-> {best['fragment_b_id']} "
            f"score={best['match_score']:.3f} status={best['status']}"
        )
    return 0 if payload["match_count"] > 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
