"""Automatic quality checks for first-stage segmentation outputs."""

from __future__ import annotations

from dataclasses import dataclass

import cv2
import numpy as np

from .config import PipelineConfig


@dataclass
class QualityReport:
    """QC metrics and status for one processed part record."""

    success: bool
    status: str
    confidence: float
    warnings: list[str]
    mask_area: int
    mask_area_fraction: float
    contour_length: float
    contour_area: float
    solidity: float
    num_detected_contours: int
    num_large_candidate_objects: int
    touches_border: bool
    bounding_box: dict[str, int] | None


def contour_touches_border(contour: np.ndarray, width: int, height: int, margin: int) -> bool:
    """Return True if contour points touch the image border."""

    points = contour.reshape(-1, 2)
    return bool(
        np.any(points[:, 0] <= margin)
        or np.any(points[:, 1] <= margin)
        or np.any(points[:, 0] >= width - 1 - margin)
        or np.any(points[:, 1] >= height - 1 - margin)
    )


def analyze_quality(
    mask: np.ndarray,
    main_contour: np.ndarray | None,
    all_contours: list[np.ndarray],
    config: PipelineConfig,
) -> QualityReport:
    """Compute lightweight QC metrics and warnings."""

    height, width = mask.shape[:2]
    image_area = height * width
    mask_area = int(np.count_nonzero(mask))
    mask_area_fraction = mask_area / float(image_area)
    warnings: list[str] = []

    if main_contour is None or len(main_contour) == 0:
        return QualityReport(
            success=False,
            status="failed",
            confidence=0.0,
            warnings=["no_contour_detected"],
            mask_area=mask_area,
            mask_area_fraction=mask_area_fraction,
            contour_length=0.0,
            contour_area=0.0,
            solidity=0.0,
            num_detected_contours=len(all_contours),
            num_large_candidate_objects=0,
            touches_border=False,
            bounding_box=None,
        )

    contour_area = float(cv2.contourArea(main_contour))
    contour_length = float(cv2.arcLength(main_contour, closed=True))
    hull = cv2.convexHull(main_contour)
    hull_area = max(float(cv2.contourArea(hull)), 1.0)
    solidity = float(np.clip(contour_area / hull_area, 0.0, 1.0))
    x, y, w, h = cv2.boundingRect(main_contour)
    bounding_box = {"x": int(x), "y": int(y), "width": int(w), "height": int(h)}

    touches_border = contour_touches_border(
        main_contour,
        width=width,
        height=height,
        margin=config.border_touch_margin_px,
    )
    large_threshold = max(
        contour_area * config.multiple_object_area_ratio,
        image_area * config.min_mask_area_fraction,
    )
    num_large = sum(
        1 for contour in all_contours if float(cv2.contourArea(contour)) >= large_threshold
    )

    border_pixels = (
        np.count_nonzero(mask[0, :])
        + np.count_nonzero(mask[-1, :])
        + np.count_nonzero(mask[:, 0])
        + np.count_nonzero(mask[:, -1])
    )
    border_fraction = border_pixels / float(max(2 * (height + width), 1))

    if mask_area_fraction < config.min_mask_area_fraction:
        warnings.append("mask_area_too_small")
    if mask_area_fraction > config.max_mask_area_fraction:
        warnings.append("mask_area_too_large")
    if touches_border or border_fraction > config.suspicious_border_area_fraction:
        warnings.append("contour_touches_image_border")
    if num_large > 1:
        warnings.append("multiple_large_candidate_objects")
    if contour_length < config.min_contour_length_px:
        warnings.append("contour_length_suspiciously_short")
    if solidity < 0.28:
        warnings.append("mask_shape_low_solidity")

    confidence = 1.0
    if "mask_area_too_small" in warnings:
        confidence -= 0.45
    if "mask_area_too_large" in warnings:
        confidence -= 0.45
    if "contour_touches_image_border" in warnings:
        confidence -= 0.22
    if "multiple_large_candidate_objects" in warnings:
        confidence -= 0.18
    if "contour_length_suspiciously_short" in warnings:
        confidence -= 0.20
    if "mask_shape_low_solidity" in warnings:
        confidence -= 0.12

    confidence = round(float(np.clip(confidence, 0.0, 1.0)), 3)
    success = "mask_area_too_small" not in warnings and main_contour is not None
    if not success:
        status = "failed"
    elif warnings or confidence < 0.70:
        status = "review"
    else:
        status = "ok"

    return QualityReport(
        success=success,
        status=status,
        confidence=confidence,
        warnings=warnings,
        mask_area=mask_area,
        mask_area_fraction=mask_area_fraction,
        contour_length=contour_length,
        contour_area=contour_area,
        solidity=solidity,
        num_detected_contours=len(all_contours),
        num_large_candidate_objects=num_large,
        touches_border=touches_border,
        bounding_box=bounding_box,
    )
