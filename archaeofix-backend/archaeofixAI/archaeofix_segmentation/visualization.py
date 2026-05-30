"""Quality-control visualization helpers."""

from __future__ import annotations

import cv2
import numpy as np

from .quality import QualityReport


def draw_overlay(
    image_bgr: np.ndarray,
    mask: np.ndarray,
    contour: np.ndarray | None,
    simplified_contour: np.ndarray | None,
    quality: QualityReport,
) -> np.ndarray:
    """Draw a translucent mask, contour, bounding box, and QC status."""

    overlay = image_bgr.copy()
    color_layer = image_bgr.copy()
    color_layer[mask > 0] = (60, 210, 80)
    overlay = cv2.addWeighted(color_layer, 0.28, overlay, 0.72, 0)

    if contour is not None and len(contour) > 0:
        contour_thickness = max(1, int(round(min(image_bgr.shape[:2]) / 900)))
        cv2.drawContours(overlay, [contour], -1, (0, 255, 255), contour_thickness)
    # The simplified contour is still saved in JSON, but it is intentionally not
    # drawn in QC images. A simplified polygon can cut across curved boundaries
    # and make the visual review look worse than the full extracted edge.

    status_text = f"{quality.status.upper()}  confidence={quality.confidence:.2f}"
    cv2.putText(
        overlay,
        status_text,
        (18, 34),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.9,
        (0, 0, 0),
        4,
        cv2.LINE_AA,
    )
    cv2.putText(
        overlay,
        status_text,
        (18, 34),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.9,
        (255, 255, 255),
        2,
        cv2.LINE_AA,
    )
    return overlay


def label_panel(panel: np.ndarray, label: str) -> np.ndarray:
    """Add a small high-contrast label to a panel."""

    output = panel.copy()
    cv2.rectangle(output, (0, 0), (260, 38), (0, 0, 0), cv2.FILLED)
    cv2.putText(
        output,
        label,
        (12, 26),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.72,
        (255, 255, 255),
        2,
        cv2.LINE_AA,
    )
    return output


def make_qc_montage(
    image_bgr: np.ndarray,
    mask: np.ndarray,
    overlay_bgr: np.ndarray,
) -> np.ndarray:
    """Create a side-by-side original/mask/overlay review image."""

    mask_bgr = cv2.cvtColor(mask, cv2.COLOR_GRAY2BGR)
    panels = [
        label_panel(image_bgr, "Original"),
        label_panel(mask_bgr, "Binary mask"),
        label_panel(overlay_bgr, "Contour overlay"),
    ]
    return np.hstack(panels)
