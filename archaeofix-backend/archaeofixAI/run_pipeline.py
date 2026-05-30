"""Command-line runner for the first-stage part image pipeline."""

from __future__ import annotations

import argparse
import sys
from collections import Counter
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from archaeofix_segmentation import PipelineConfig, process_folder, process_records, read_part_records  # noqa: E402


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Separate parts from background and extract outer contours."
    )
    input_group = parser.add_mutually_exclusive_group()
    input_group.add_argument(
        "--input",
        type=Path,
        default=Path("data/raw"),
        help="Folder containing cached real stock/product/part photos.",
    )
    input_group.add_argument(
        "--records",
        type=Path,
        default=None,
        help="JSON, JSONL, or CSV part records with image_path and optional source_url.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("outputs"),
        help="Output root. Subfolders for masks, contours, overlays, metadata, and status are created.",
    )
    parser.add_argument(
        "--max-records",
        type=int,
        default=None,
        help="Process only the first N records. Useful for quick testing.",
    )
    parser.add_argument(
        "--source-type",
        default="real_cached",
        help="Source type assigned when processing a folder instead of a record manifest.",
    )
    parser.add_argument(
        "--no-grabcut",
        action="store_true",
        help="Disable GrabCut refinement and use the best classical mask directly.",
    )
    parser.add_argument(
        "--no-warm-prior",
        action="store_true",
        help="Disable the optional warm material color cue.",
    )
    parser.add_argument(
        "--min-area-fraction",
        type=float,
        default=PipelineConfig.min_mask_area_fraction,
        help="Warn/fail if the mask is smaller than this fraction of the image.",
    )
    parser.add_argument(
        "--max-area-fraction",
        type=float,
        default=PipelineConfig.max_mask_area_fraction,
        help="Warn if the mask is larger than this fraction of the image.",
    )
    parser.add_argument(
        "--no-qc-montage",
        action="store_true",
        help="Skip side-by-side QC montage images.",
    )
    parser.add_argument(
        "--debug-masks",
        action="store_true",
        help="Save intermediate candidate masks for tuning.",
    )
    return parser


def main() -> int:
    args = build_parser().parse_args()
    output_root = args.output.resolve()

    config = PipelineConfig(
        use_grabcut=not args.no_grabcut,
        use_warm_material_prior=not args.no_warm_prior,
        min_mask_area_fraction=args.min_area_fraction,
        max_mask_area_fraction=args.max_area_fraction,
        save_qc_montage=not args.no_qc_montage,
        save_debug_masks=args.debug_masks,
    )

    if args.records is not None:
        record_path = args.records.resolve()
        if not record_path.exists():
            print(f"Record manifest does not exist: {record_path}", file=sys.stderr)
            return 2
        records = read_part_records(record_path, project_root=PROJECT_ROOT)
        print(f"Records: {record_path}")
        print(f"Loaded records: {len(records)}")
        results = process_records(
            records=records,
            output_root=output_root,
            config=config,
            limit=args.max_records,
            project_root=PROJECT_ROOT,
        )
    else:
        input_dir = args.input.resolve()
        if not input_dir.exists():
            print(f"Input folder does not exist: {input_dir}", file=sys.stderr)
            return 2
        print(f"Input:  {input_dir}")
        results = process_folder(
            input_dir=input_dir,
            output_root=output_root,
            config=config,
            limit=args.max_records,
            project_root=PROJECT_ROOT,
            source_type=args.source_type,
        )

    print(f"Output: {output_root}")
    if not results:
        print("No supported images or records found.")
        return 1

    counts = Counter(result.status for result in results)
    print("\nDone.")
    print(f"Processed: {len(results)}")
    for status in ("ok", "review", "failed"):
        print(f"{status:>7}: {counts.get(status, 0)}")

    print("\nLowest-confidence outputs:")
    for result in sorted(results, key=lambda item: item.confidence)[:5]:
        warning_text = ", ".join(result.warnings) if result.warnings else "none"
        print(
            f"- {result.output_stem}: status={result.status}, "
            f"confidence={result.confidence:.2f}, warnings={warning_text}"
        )
    print(f"\nStatus JSONL: {output_root / 'status' / 'part_record_status.jsonl'}")
    return 0 if counts.get("failed", 0) == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
