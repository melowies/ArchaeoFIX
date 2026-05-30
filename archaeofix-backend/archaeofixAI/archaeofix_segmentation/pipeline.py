"""End-to-end orchestration for first-stage part profile processing."""

from __future__ import annotations

from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import cv2
import numpy as np

from .config import PipelineConfig
from .contours import contour_points, external_contours, select_main_contour, simplify_contour
from .io_utils import (
    read_image,
    read_mask,
    relative_or_absolute,
    unique_stem,
    write_image,
    write_json,
    write_jsonl,
)
from .preprocess import normalize_lighting
from .quality import QualityReport, analyze_quality
from .records import PartRecord, records_from_folder
from .segmentation import segment_part
from .visualization import draw_overlay, make_qc_montage


@dataclass
class ProcessingResult:
    """High-level outcome for one part record."""

    part_id: str
    input_path: Path
    output_stem: str
    success: bool
    status: str
    confidence: float
    warnings: list[str]
    metadata_path: Path


def output_dirs(output_root: Path, save_debug_masks: bool = False) -> dict[str, Path]:
    """Return and create the requested output directory structure."""

    dirs = {
        "masks": output_root / "masks",
        "contours": output_root / "contours",
        "overlays": output_root / "overlays",
        "metadata": output_root / "metadata",
        "status": output_root / "status",
    }
    if save_debug_masks:
        dirs["debug_masks"] = output_root / "debug_masks"
    for directory in dirs.values():
        directory.mkdir(parents=True, exist_ok=True)
    return dirs


def contour_payload(
    record: PartRecord,
    width: int,
    height: int,
    main_contour: np.ndarray | None,
    simplified_contour: np.ndarray | None,
) -> dict[str, Any]:
    """Build the contour JSON payload."""

    area = 0.0 if main_contour is None else float(cv2.contourArea(main_contour))
    perimeter = 0.0 if main_contour is None else float(cv2.arcLength(main_contour, True))
    return {
        "schema_version": "1.0",
        "task": "first_stage_outer_contour",
        "part_id": record.part_id,
        "filename": record.image_path.name,
        "image_width": width,
        "image_height": height,
        "area_px": round(area, 3),
        "perimeter_px": round(perimeter, 3),
        "outer_contour_points": contour_points(main_contour),
        "simplified_outer_contour_points": contour_points(simplified_contour),
        "coordinate_system": "image_xy_pixels_origin_top_left",
        "notes": [
            "outer_contour_points are the full outer edge extracted from the binary mask",
            "simplified_outer_contour_points are intended for display and first matching experiments",
        ],
    }


def mask_iou(predicted_mask: np.ndarray, truth_mask: np.ndarray) -> float:
    """Compute IoU against a synthetic or hand-labeled ground-truth mask."""

    if truth_mask.shape[:2] != predicted_mask.shape[:2]:
        truth_mask = cv2.resize(
            truth_mask,
            (predicted_mask.shape[1], predicted_mask.shape[0]),
            interpolation=cv2.INTER_NEAREST,
        )
    pred = predicted_mask > 0
    truth = truth_mask > 0
    union = np.count_nonzero(pred | truth)
    if union == 0:
        return 0.0
    return float(np.count_nonzero(pred & truth) / union)


def metadata_payload(
    record: PartRecord,
    width: int,
    height: int,
    mask_path: Path,
    contour_path: Path,
    overlay_path: Path | None,
    qc_path: Path | None,
    method: str,
    candidate_scores: dict[str, float],
    quality: QualityReport,
    config: PipelineConfig,
    project_root: Path,
    synthetic_iou: float | None = None,
) -> dict[str, Any]:
    """Build the metadata JSON payload for one processed record."""

    payload = {
        "schema_version": "1.0",
        "task": "part_background_separation",
        "part_record": record.to_jsonable(project_root),
        "part_id": record.part_id,
        "filename": record.image_path.name,
        "source_path": relative_or_absolute(record.image_path, project_root),
        "processed_at_utc": datetime.now(timezone.utc).isoformat(),
        "success": quality.success,
        "analysis_status": quality.status,
        "confidence": quality.confidence,
        "segmentation_method": method,
        "candidate_method_scores": candidate_scores,
        "image_width": width,
        "image_height": height,
        "mask_area_px": quality.mask_area,
        "mask_area_fraction": round(quality.mask_area_fraction, 6),
        "contour_area_px": round(quality.contour_area, 3),
        "contour_length_px": round(quality.contour_length, 3),
        "solidity": round(quality.solidity, 4),
        "number_of_detected_contours": quality.num_detected_contours,
        "number_of_large_candidate_objects": quality.num_large_candidate_objects,
        "contour_touches_image_border": quality.touches_border,
        "bounding_box": quality.bounding_box,
        "warnings": quality.warnings,
        "outputs": {
            "mask": relative_or_absolute(mask_path, project_root),
            "contour": relative_or_absolute(contour_path, project_root),
            "overlay": relative_or_absolute(overlay_path, project_root) if overlay_path else None,
            "qc_montage": relative_or_absolute(qc_path, project_root) if qc_path else None,
        },
        "parameters": asdict(config),
    }
    if synthetic_iou is not None:
        payload["ground_truth_mask_iou"] = round(synthetic_iou, 4)
    return payload


def failure_result(
    record: PartRecord,
    output_stem: str,
    metadata_path: Path,
    message: str,
    mask_path: Path,
    contour_path: Path,
    config: PipelineConfig,
    project_root: Path,
) -> ProcessingResult:
    """Save failure metadata and return a failed result."""

    failure_quality = QualityReport(
        success=False,
        status="failed",
        confidence=0.0,
        warnings=[message],
        mask_area=0,
        mask_area_fraction=0.0,
        contour_length=0.0,
        contour_area=0.0,
        solidity=0.0,
        num_detected_contours=0,
        num_large_candidate_objects=0,
        touches_border=False,
        bounding_box=None,
    )
    metadata = metadata_payload(
        record=record,
        width=0,
        height=0,
        mask_path=mask_path,
        contour_path=contour_path,
        overlay_path=None,
        qc_path=None,
        method="failed_before_segmentation",
        candidate_scores={},
        quality=failure_quality,
        config=config,
        project_root=project_root,
    )
    write_json(metadata_path, metadata)
    return ProcessingResult(
        part_id=record.part_id,
        input_path=record.image_path,
        output_stem=output_stem,
        success=False,
        status="failed",
        confidence=0.0,
        warnings=failure_quality.warnings,
        metadata_path=metadata_path,
    )


def process_part_record(
    record: PartRecord,
    output_root: Path,
    config: PipelineConfig | None = None,
    output_stem: str | None = None,
    project_root: Path | None = None,
) -> ProcessingResult:
    """Process one part record and save mask, contour, QC images, and metadata."""

    config = config or PipelineConfig()
    project_root = project_root or Path.cwd()
    dirs = output_dirs(output_root, save_debug_masks=config.save_debug_masks)
    output_stem = output_stem or record.part_id

    mask_path = dirs["masks"] / f"{output_stem}_mask.png"
    contour_path = dirs["contours"] / f"{output_stem}_contour.json"
    overlay_path = dirs["overlays"] / f"{output_stem}_overlay.png"
    qc_path = dirs["overlays"] / f"{output_stem}_qc.png"
    metadata_path = dirs["metadata"] / f"{output_stem}_metadata.json"

    try:
        original = read_image(record.image_path)
        height, width = original.shape[:2]
        preprocessed = normalize_lighting(original, config)
        segmentation = segment_part(preprocessed, config)

        final_contours = external_contours(segmentation.mask)
        candidate_contours = segmentation.candidate_contours or final_contours
        main_contour = select_main_contour(final_contours)
        simplified = simplify_contour(main_contour, config)
        quality = analyze_quality(segmentation.mask, main_contour, candidate_contours, config)

        write_image(mask_path, segmentation.mask)
        write_json(contour_path, contour_payload(record, width, height, main_contour, simplified))

        if config.save_debug_masks:
            for name, debug_mask in segmentation.intermediate_masks.items():
                write_image(dirs["debug_masks"] / f"{output_stem}_{name}.png", debug_mask)

        overlay_saved_path: Path | None = None
        qc_saved_path: Path | None = None
        if config.save_overlay:
            overlay = draw_overlay(original, segmentation.mask, main_contour, simplified, quality)
            write_image(overlay_path, overlay)
            overlay_saved_path = overlay_path

            if config.save_qc_montage:
                qc = make_qc_montage(original, segmentation.mask, overlay)
                write_image(qc_path, qc)
                qc_saved_path = qc_path

        synthetic_iou = None
        if record.ground_truth_mask_path and record.ground_truth_mask_path.exists():
            synthetic_iou = mask_iou(segmentation.mask, read_mask(record.ground_truth_mask_path))

        metadata = metadata_payload(
            record=record,
            width=width,
            height=height,
            mask_path=mask_path,
            contour_path=contour_path,
            overlay_path=overlay_saved_path,
            qc_path=qc_saved_path,
            method=segmentation.method,
            candidate_scores=segmentation.candidate_scores,
            quality=quality,
            config=config,
            project_root=project_root,
            synthetic_iou=synthetic_iou,
        )
        write_json(metadata_path, metadata)

        return ProcessingResult(
            part_id=record.part_id,
            input_path=record.image_path,
            output_stem=output_stem,
            success=quality.success,
            status=quality.status,
            confidence=quality.confidence,
            warnings=quality.warnings,
            metadata_path=metadata_path,
        )
    except Exception as exc:
        return failure_result(
            record=record,
            output_stem=output_stem,
            metadata_path=metadata_path,
            message=f"processing_exception: {type(exc).__name__}: {exc}",
            mask_path=mask_path,
            contour_path=contour_path,
            config=config,
            project_root=project_root,
        )


def result_status_record(result: ProcessingResult, project_root: Path) -> dict[str, Any]:
    """Build a compact per-record status line."""

    return {
        "part_id": result.part_id,
        "source_path": relative_or_absolute(result.input_path, project_root),
        "output_stem": result.output_stem,
        "success": result.success,
        "analysis_status": result.status,
        "confidence": result.confidence,
        "warnings": result.warnings,
        "metadata_path": relative_or_absolute(result.metadata_path, project_root),
    }


def process_records(
    records: list[PartRecord],
    output_root: Path,
    config: PipelineConfig | None = None,
    limit: int | None = None,
    project_root: Path | None = None,
) -> list[ProcessingResult]:
    """Process every supplied part record and save a project status JSONL file."""

    config = config or PipelineConfig()
    project_root = project_root or Path.cwd()
    if limit is not None:
        records = records[:limit]

    used_stems: set[str] = set()
    results: list[ProcessingResult] = []
    for record in records:
        stem = unique_stem(record.part_id or record.image_path, used_stems)
        results.append(
            process_part_record(
                record=record,
                output_root=output_root,
                config=config,
                output_stem=stem,
                project_root=project_root,
            )
        )

    status_path = output_dirs(output_root, save_debug_masks=config.save_debug_masks)["status"] / (
        "part_record_status.jsonl"
    )
    write_jsonl(status_path, (result_status_record(result, project_root) for result in results))
    return results


def process_folder(
    input_dir: Path,
    output_root: Path,
    config: PipelineConfig | None = None,
    limit: int | None = None,
    project_root: Path | None = None,
    source_type: str = "real_cached",
) -> list[ProcessingResult]:
    """Process every supported image in a folder as part records."""

    config = config or PipelineConfig()
    records = records_from_folder(input_dir, config=config, source_type=source_type)
    return process_records(
        records=records,
        output_root=output_root,
        config=config,
        limit=limit,
        project_root=project_root,
    )
