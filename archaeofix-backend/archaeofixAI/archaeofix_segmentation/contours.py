"""Contour extraction utilities."""

from __future__ import annotations

import cv2
import numpy as np

from .config import PipelineConfig


def external_contours(mask: np.ndarray) -> list[np.ndarray]:
    """Find external contours from a binary mask."""

    binary = (mask > 0).astype(np.uint8) * 255
    contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    return sorted(contours, key=cv2.contourArea, reverse=True)


def select_main_contour(contours: list[np.ndarray]) -> np.ndarray | None:
    """Select the largest external contour as the main part candidate."""

    if not contours:
        return None
    return max(contours, key=cv2.contourArea)


def contour_points(contour: np.ndarray | None) -> list[list[int]]:
    """Convert an OpenCV contour to a JSON-friendly point list."""

    if contour is None or len(contour) == 0:
        return []
    return contour.reshape(-1, 2).astype(int).tolist()


def simplify_contour(contour: np.ndarray | None, config: PipelineConfig) -> np.ndarray | None:
    """Simplify a contour while preserving broad outer-edge geometry."""

    if contour is None or len(contour) == 0:
        return None
    perimeter = cv2.arcLength(contour, closed=True)
    epsilon = max(1.0, config.contour_simplify_epsilon_ratio * perimeter)
    return cv2.approxPolyDP(contour, epsilon, closed=True)


def filled_mask_from_contour(shape: tuple[int, int], contour: np.ndarray | None) -> np.ndarray:
    """Return a clean mask containing only the selected main contour."""

    mask = np.zeros(shape, dtype=np.uint8)
    if contour is not None and len(contour) > 0:
        cv2.drawContours(mask, [contour], contourIdx=-1, color=255, thickness=cv2.FILLED)
    return mask
