"""Image preprocessing for varied lighting and background conditions."""

from __future__ import annotations

import cv2
import numpy as np

from .config import PipelineConfig


def gray_world_white_balance(image_bgr: np.ndarray) -> np.ndarray:
    """Apply a robust gray-world color correction."""

    image_float = image_bgr.astype(np.float32)
    gray = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2GRAY)
    valid = (gray > 18) & (gray < 248)

    if np.count_nonzero(valid) < 100:
        means = image_float.reshape(-1, 3).mean(axis=0)
    else:
        means = image_float[valid].mean(axis=0)

    means = np.maximum(means, 1.0)
    target = float(means.mean())
    scales = target / means
    return np.clip(image_float * scales, 0, 255).astype(np.uint8)


def normalize_lighting(image_bgr: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Normalize contrast and suppress small texture noise."""

    balanced = gray_world_white_balance(image_bgr)
    lab = cv2.cvtColor(balanced, cv2.COLOR_BGR2LAB)
    l_channel, a_channel, b_channel = cv2.split(lab)

    clahe = cv2.createCLAHE(
        clipLimit=config.clahe_clip_limit,
        tileGridSize=config.clahe_tile_grid_size,
    )
    l_equalized = clahe.apply(l_channel)
    equalized = cv2.merge([l_equalized, a_channel, b_channel])
    normalized = cv2.cvtColor(equalized, cv2.COLOR_LAB2BGR)

    return cv2.bilateralFilter(
        normalized,
        config.bilateral_diameter,
        config.bilateral_sigma_color,
        config.bilateral_sigma_space,
    )
