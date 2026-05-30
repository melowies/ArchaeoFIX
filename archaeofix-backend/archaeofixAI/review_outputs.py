"""Review helper for first-stage segmentation outputs."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import cv2
import numpy as np

PROJECT_ROOT = Path(__file__).resolve().parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from archaeofix_segmentation.io_utils import read_image, read_json, write_image  # noqa: E402


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Inspect segmentation metadata and QC images.")
    parser.add_argument("--outputs", type=Path, default=Path("outputs"))
    parser.add_argument("--only", choices=["all", "ok", "review", "failed"], default="all")
    parser.add_argument("--contact-sheet", type=Path, default=None)
    parser.add_argument("--thumb-width", type=int, default=420)
    return parser


def load_records(outputs_root: Path, status_filter: str) -> list[dict]:
    records: list[dict] = []
    for path in sorted((outputs_root / "metadata").glob("*_metadata.json")):
        record = read_json(path)
        record["_metadata_path"] = str(path)
        if status_filter == "all" or record.get("analysis_status") == status_filter:
            records.append(record)
    records.sort(key=lambda item: (item.get("confidence", 0.0), item.get("filename", "")))
    return records


def qc_path_for_record(record: dict) -> Path | None:
    outputs = record.get("outputs", {})
    qc = outputs.get("qc_montage") or outputs.get("overlay")
    if not qc:
        return None
    path = Path(qc)
    if not path.is_absolute():
        path = PROJECT_ROOT / path
    return path if path.exists() else None


def print_summary(records: list[dict]) -> None:
    if not records:
        print("No metadata records matched the requested filter.")
        return

    print(f"Records: {len(records)}")
    print("Sorted by lowest confidence first:\n")
    for idx, record in enumerate(records, start=1):
        warnings = ", ".join(record.get("warnings", [])) or "none"
        print(
            f"{idx:03d}. {record.get('part_id')} | "
            f"status={record.get('analysis_status')} | "
            f"confidence={record.get('confidence', 0.0):.2f} | "
            f"area={record.get('mask_area_fraction', 0.0):.3f} | "
            f"warnings={warnings}"
        )


def make_thumbnail(image: np.ndarray, width: int, caption: str) -> np.ndarray:
    height = max(1, int(round(image.shape[0] * (width / image.shape[1]))))
    thumb = cv2.resize(image, (width, height), interpolation=cv2.INTER_AREA)
    caption_height = 64
    canvas = np.full((height + caption_height, width, 3), 245, dtype=np.uint8)
    canvas[:height, :] = thumb
    cv2.putText(
        canvas,
        caption[:70],
        (10, height + 28),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.58,
        (20, 20, 20),
        1,
        cv2.LINE_AA,
    )
    return canvas


def save_contact_sheet(records: list[dict], path: Path, thumb_width: int) -> None:
    thumbs: list[np.ndarray] = []
    for record in records:
        qc_path = qc_path_for_record(record)
        if qc_path is None:
            continue
        image = read_image(qc_path)
        caption = (
            f"{record.get('analysis_status')} "
            f"{record.get('confidence', 0.0):.2f} "
            f"{record.get('part_id')}"
        )
        thumbs.append(make_thumbnail(image, thumb_width, caption))

    if not thumbs:
        print("No QC images were available for a contact sheet.")
        return

    columns = 2 if len(thumbs) > 1 else 1
    rows = int(np.ceil(len(thumbs) / columns))
    cell_h = max(thumb.shape[0] for thumb in thumbs)
    sheet = np.full((rows * cell_h, columns * thumb_width, 3), 255, dtype=np.uint8)
    for idx, thumb in enumerate(thumbs):
        row = idx // columns
        col = idx % columns
        y = row * cell_h
        x = col * thumb_width
        sheet[y : y + thumb.shape[0], x : x + thumb.shape[1]] = thumb

    write_image(path, sheet)
    print(f"Saved contact sheet: {path}")


def main() -> int:
    args = build_parser().parse_args()
    records = load_records(args.outputs.resolve(), args.only)
    print_summary(records)
    if args.contact_sheet is not None:
        save_contact_sheet(records, args.contact_sheet.resolve(), args.thumb_width)
    return 0 if records else 1


if __name__ == "__main__":
    raise SystemExit(main())
