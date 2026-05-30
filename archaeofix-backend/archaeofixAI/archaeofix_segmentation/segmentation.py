"""Classical first-stage part/background segmentation."""

from __future__ import annotations

from dataclasses import dataclass

import cv2
import numpy as np

from .config import PipelineConfig
from .contours import external_contours, filled_mask_from_contour, select_main_contour


@dataclass
class SegmentationResult:
    """Selected mask plus debugging details."""

    mask: np.ndarray
    foreground_score: np.ndarray
    method: str
    candidate_contours: list[np.ndarray]
    intermediate_masks: dict[str, np.ndarray]
    candidate_scores: dict[str, float]


def odd_kernel_size(image_shape: tuple[int, int], fraction: float) -> int:
    """Return an odd morphology kernel size relative to the image."""

    height, width = image_shape[:2]
    size = max(3, int(round(min(height, width) * fraction)))
    if size % 2 == 0:
        size += 1
    return size


def border_mask(shape: tuple[int, int], fraction: float) -> np.ndarray:
    """Create a bool mask for image-border background samples."""

    height, width = shape[:2]
    margin = max(4, int(round(min(height, width) * fraction)))
    mask = np.zeros((height, width), dtype=bool)
    mask[:margin, :] = True
    mask[-margin:, :] = True
    mask[:, :margin] = True
    mask[:, -margin:] = True
    return mask


def fill_holes(mask: np.ndarray) -> np.ndarray:
    """Fill enclosed holes in a binary mask using flood fill."""

    binary = (mask > 0).astype(np.uint8) * 255
    height, width = binary.shape[:2]
    flood = binary.copy()
    flood_mask = np.zeros((height + 2, width + 2), dtype=np.uint8)
    cv2.floodFill(flood, flood_mask, seedPoint=(0, 0), newVal=255)
    holes = cv2.bitwise_not(flood)
    return cv2.bitwise_or(binary, holes)


def clean_mask(mask: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Remove small noise, close cracks, and fill holes."""

    binary = (mask > 0).astype(np.uint8) * 255
    kernel_size = odd_kernel_size(binary.shape, config.morph_kernel_fraction)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (kernel_size, kernel_size))
    opened = cv2.morphologyEx(binary, cv2.MORPH_OPEN, kernel, iterations=1)
    closed = cv2.morphologyEx(opened, cv2.MORPH_CLOSE, kernel, iterations=2)
    return fill_holes(closed)


def foreground_distance_score(image_bgr: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Estimate foreground as color distance from the image-border background."""

    lab = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2LAB).astype(np.float32)
    hsv = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2HSV).astype(np.float32)
    samples = border_mask(lab.shape[:2], config.border_sample_fraction)

    features = np.dstack(
        [
            lab[..., 0] * 0.22,
            lab[..., 1] * 1.15,
            lab[..., 2] * 1.15,
            hsv[..., 1] * 0.35,
        ]
    )
    border_features = features[samples]
    median = np.median(border_features, axis=0)
    mad = np.median(np.abs(border_features - median), axis=0)
    scale = np.maximum(mad * 1.4826, np.array([8.0, 5.0, 5.0, 8.0], dtype=np.float32))
    distance = np.sqrt(np.sum(((features - median) / scale) ** 2, axis=2))
    high = max(float(np.percentile(distance, 98.5)), 1.0)
    return np.clip(distance / high, 0.0, 1.0).astype(np.float32)


def foreground_chroma_score(image_bgr: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Estimate foreground using chroma differences while ignoring shadow luminance."""

    lab = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2LAB).astype(np.float32)
    hsv = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2HSV).astype(np.float32)
    samples = border_mask(lab.shape[:2], config.border_sample_fraction)

    features = np.dstack(
        [
            lab[..., 1] * 1.15,
            lab[..., 2] * 1.15,
            hsv[..., 1] * 0.42,
        ]
    )
    border_features = features[samples]
    median = np.median(border_features, axis=0)
    mad = np.median(np.abs(border_features - median), axis=0)
    scale = np.maximum(mad * 1.4826, np.array([5.0, 5.0, 8.0], dtype=np.float32))
    distance = np.sqrt(np.sum(((features - median) / scale) ** 2, axis=2))
    high = max(float(np.percentile(distance, 98.5)), 1.0)
    return np.clip(distance / high, 0.0, 1.0).astype(np.float32)


def mask_from_foreground_score(score: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Threshold the foreground-distance score with adaptive fallbacks."""

    score_u8 = np.clip(score * 255.0, 0, 255).astype(np.uint8)
    otsu_threshold, _ = cv2.threshold(
        score_u8, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU
    )
    threshold = max(float(otsu_threshold) / 255.0, config.min_foreground_score)
    mask = (score >= threshold).astype(np.uint8) * 255

    area_fraction = float(np.count_nonzero(mask)) / mask.size
    if area_fraction < config.min_mask_area_fraction:
        for percentile in (92, 88, 84, 80, 76):
            fallback_threshold = max(
                float(np.percentile(score, percentile)),
                config.min_foreground_score * 0.72,
            )
            mask = (score >= fallback_threshold).astype(np.uint8) * 255
            area_fraction = float(np.count_nonzero(mask)) / mask.size
            if area_fraction >= config.min_mask_area_fraction * 0.7:
                break

    return clean_mask(mask, config)


def warm_material_score(image_bgr: np.ndarray) -> np.ndarray:
    """Estimate terracotta/wood/cardboard-like material pixels as a soft cue."""

    hsv = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2HSV).astype(np.float32)
    lab = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2LAB).astype(np.float32)

    hue = hsv[..., 0]
    saturation = hsv[..., 1]
    value = hsv[..., 2]
    a_channel = lab[..., 1]
    b_channel = lab[..., 2]

    warm_hue = (((hue <= 32) | (hue >= 165))).astype(np.float32)
    brown_hue = (((hue >= 3) & (hue <= 42))).astype(np.float32)
    sat_score = np.clip((saturation - 22.0) / 130.0, 0.0, 1.0)
    red_score = np.clip((a_channel - 116.0) / 62.0, 0.0, 1.0)
    yellow_score = np.clip((b_channel - 119.0) / 74.0, 0.0, 1.0)

    not_too_dark = np.clip((value - 18.0) / 70.0, 0.0, 1.0)
    not_blown = 1.0 - np.clip((value - 240.0) / 15.0, 0.0, 1.0)
    brightness_gate = not_too_dark * not_blown

    green_penalty = (((hue >= 42) & (hue <= 95)) & (saturation > 35)).astype(np.float32)
    blue_penalty = (((hue >= 95) & (hue <= 140)) & (saturation > 35)).astype(np.float32)

    score = (
        0.24 * warm_hue * sat_score
        + 0.16 * brown_hue
        + 0.23 * red_score
        + 0.23 * yellow_score
        + 0.14 * sat_score
    )
    score = score * brightness_gate
    score = score - 0.25 * green_penalty - 0.16 * blue_penalty
    return np.clip(score, 0.0, 1.0).astype(np.float32)


def mask_from_warm_prior(image_bgr: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Build a candidate mask from optional warm material color cues."""

    score = warm_material_score(image_bgr)
    score_u8 = np.clip(score * 255.0, 0, 255).astype(np.uint8)
    otsu_threshold, _ = cv2.threshold(
        score_u8, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU
    )
    threshold = max(float(otsu_threshold) / 255.0, 0.32)
    return clean_mask((score >= threshold).astype(np.uint8) * 255, config)


def resize_for_kmeans(image_bgr: np.ndarray, config: PipelineConfig) -> tuple[np.ndarray, float]:
    """Resize large images before clustering."""

    height, width = image_bgr.shape[:2]
    max_side = max(height, width)
    if max_side <= config.kmeans_max_side:
        return image_bgr, 1.0

    scale = config.kmeans_max_side / float(max_side)
    resized = cv2.resize(
        image_bgr,
        (int(round(width * scale)), int(round(height * scale))),
        interpolation=cv2.INTER_AREA,
    )
    return resized, scale


def mask_from_kmeans(image_bgr: np.ndarray, score: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Segment foreground clusters that differ from border/background clusters."""

    small, scale = resize_for_kmeans(image_bgr, config)
    small_score = cv2.resize(
        score,
        (small.shape[1], small.shape[0]),
        interpolation=cv2.INTER_AREA,
    )
    small_border = border_mask(small.shape[:2], config.border_sample_fraction)

    lab = cv2.cvtColor(small, cv2.COLOR_BGR2LAB).astype(np.float32)
    hsv = cv2.cvtColor(small, cv2.COLOR_BGR2HSV).astype(np.float32)
    height, width = small.shape[:2]
    yy, xx = np.mgrid[0:height, 0:width].astype(np.float32)
    xx = (xx / max(width - 1, 1) - 0.5) * 20.0
    yy = (yy / max(height - 1, 1) - 0.5) * 20.0
    features = np.dstack(
        [
            lab[..., 0] * 0.30,
            lab[..., 1] * 1.05,
            lab[..., 2] * 1.05,
            hsv[..., 1] * 0.35,
            xx,
            yy,
        ]
    ).reshape(-1, 6)

    criteria = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 30, 0.2)
    _compactness, labels, _centers = cv2.kmeans(
        features.astype(np.float32),
        config.kmeans_clusters,
        None,
        criteria,
        2,
        cv2.KMEANS_PP_CENTERS,
    )
    labels_2d = labels.reshape(height, width)

    center_weight = 1.0 - np.clip(
        np.sqrt((xx / 10.0) ** 2 + (yy / 10.0) ** 2),
        0.0,
        1.0,
    )
    selected_labels: list[int] = []
    label_scores: dict[int, float] = {}
    for label in range(config.kmeans_clusters):
        cluster_mask = labels_2d == label
        area_fraction = float(np.count_nonzero(cluster_mask)) / cluster_mask.size
        if area_fraction < 0.002 or area_fraction > 0.82:
            label_scores[label] = -1.0
            continue

        border_share = (
            float(np.count_nonzero(cluster_mask & small_border))
            / max(float(np.count_nonzero(small_border)), 1.0)
        )
        border_ratio = border_share / max(area_fraction, 1e-6)
        foreground_mean = float(small_score[cluster_mask].mean())
        center_mean = float(center_weight[cluster_mask].mean())
        interiorness = float(np.clip(1.0 - border_ratio, 0.0, 1.0))
        label_scores[label] = (
            0.55 * foreground_mean + 0.25 * interiorness + 0.20 * center_mean
        )

    best_score = max(label_scores.values()) if label_scores else -1.0
    for label, label_score in label_scores.items():
        if label_score >= max(0.42, best_score - 0.10):
            selected_labels.append(label)

    if not selected_labels:
        return np.zeros(score.shape, dtype=np.uint8)

    small_mask = np.isin(labels_2d, selected_labels).astype(np.uint8) * 255
    if scale != 1.0:
        mask = cv2.resize(
            small_mask,
            (image_bgr.shape[1], image_bgr.shape[0]),
            interpolation=cv2.INTER_NEAREST,
        )
    else:
        mask = small_mask
    return clean_mask(mask, config)


def edge_supported_mask(mask: np.ndarray, image_bgr: np.ndarray, config: PipelineConfig) -> np.ndarray:
    """Snap a coarse candidate toward strong local edges."""

    if np.count_nonzero(mask) == 0:
        return mask
    gray = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2GRAY)
    gray = cv2.GaussianBlur(gray, (5, 5), 0)
    median = float(np.median(gray))
    lower = int(max(0, 0.66 * median))
    upper = int(min(255, 1.33 * median))
    edges = cv2.Canny(gray, lower, upper)
    kernel_size = odd_kernel_size(mask.shape, config.morph_kernel_fraction * 1.6)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (kernel_size, kernel_size))
    near_edges = cv2.dilate(edges, kernel, iterations=2)
    expanded = cv2.dilate(mask, kernel, iterations=1)
    supported = cv2.bitwise_and(expanded, cv2.bitwise_or(mask, near_edges))
    return clean_mask(supported, config)


def mask_candidate_score(mask: np.ndarray, score: np.ndarray, config: PipelineConfig) -> float:
    """Score a candidate mask for plausibility before final refinement."""

    contours = external_contours(mask)
    if not contours:
        return -1.0

    height, width = mask.shape[:2]
    image_area = float(height * width)
    areas = [float(cv2.contourArea(contour)) for contour in contours]
    main_area = max(areas)
    area_fraction = main_area / image_area
    dominance = main_area / max(sum(areas), 1.0)

    area_score = 1.0
    if area_fraction < config.min_mask_area_fraction:
        area_score -= 0.70
    if area_fraction > config.max_mask_area_fraction:
        area_score -= 0.70

    main_contour = select_main_contour(contours)
    assert main_contour is not None
    perimeter = max(float(cv2.arcLength(main_contour, True)), 1.0)
    compactness = float(np.clip((4.0 * np.pi * main_area) / (perimeter * perimeter), 0.0, 1.0))
    border = border_mask(mask.shape[:2], config.border_sample_fraction)
    border_fraction = float(np.count_nonzero((mask > 0) & border)) / max(
        float(np.count_nonzero(mask)), 1.0
    )

    inside = mask > 0
    outside = ~inside
    if np.count_nonzero(inside) == 0 or np.count_nonzero(outside) == 0:
        contrast_score = 0.0
    else:
        contrast_score = float(score[inside].mean() - score[outside].mean())

    return (
        0.30 * area_score
        + 0.25 * dominance
        + 0.24 * max(contrast_score, 0.0)
        + 0.12 * min(compactness + 0.35, 1.0)
        + 0.09 * (1.0 - min(border_fraction * 3.0, 1.0))
    )


def keep_main_component(mask: np.ndarray) -> tuple[np.ndarray, list[np.ndarray]]:
    """Keep only the largest external component in the final mask."""

    contours = external_contours(mask)
    main_contour = select_main_contour(contours)
    if main_contour is None:
        return np.zeros(mask.shape, dtype=np.uint8), contours
    return filled_mask_from_contour(mask.shape, main_contour), contours


def refine_with_grabcut(
    image_bgr: np.ndarray,
    initial_mask: np.ndarray,
    config: PipelineConfig,
) -> np.ndarray:
    """Use GrabCut initialized by the classical mask to improve boundaries."""

    if not config.use_grabcut or np.count_nonzero(initial_mask) == 0:
        return initial_mask

    height, width = initial_mask.shape[:2]
    kernel_size = odd_kernel_size(initial_mask.shape, config.morph_kernel_fraction * 1.8)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (kernel_size, kernel_size))

    probable_fg = cv2.dilate(initial_mask, kernel, iterations=2) > 0
    sure_fg = cv2.erode(initial_mask, kernel, iterations=1) > 0
    if np.count_nonzero(sure_fg) < 50:
        sure_fg = initial_mask > 0

    grabcut_mask = np.full((height, width), cv2.GC_PR_BGD, dtype=np.uint8)
    grabcut_mask[probable_fg] = cv2.GC_PR_FGD
    grabcut_mask[sure_fg] = cv2.GC_FGD

    border = max(2, int(round(min(height, width) * config.grabcut_border_fraction)))
    grabcut_mask[:border, :] = cv2.GC_BGD
    grabcut_mask[-border:, :] = cv2.GC_BGD
    grabcut_mask[:, :border] = cv2.GC_BGD
    grabcut_mask[:, -border:] = cv2.GC_BGD

    bgd_model = np.zeros((1, 65), dtype=np.float64)
    fgd_model = np.zeros((1, 65), dtype=np.float64)
    try:
        cv2.grabCut(
            image_bgr,
            grabcut_mask,
            None,
            bgd_model,
            fgd_model,
            config.grabcut_iterations,
            cv2.GC_INIT_WITH_MASK,
        )
    except cv2.error:
        return initial_mask

    refined = np.where(
        (grabcut_mask == cv2.GC_FGD) | (grabcut_mask == cv2.GC_PR_FGD),
        255,
        0,
    ).astype(np.uint8)
    # GrabCut is useful at the edge, but with textured cloth/backgrounds it can
    # occasionally reclassify distant probable background as foreground. Keep the
    # refinement local to the classical proposal so the first-stage contract
    # remains conservative and reviewable.
    allowed_region = cv2.dilate(initial_mask, kernel, iterations=4)
    refined = cv2.bitwise_and(refined, allowed_region)
    return clean_mask(refined, config)


def suppress_shadow_regions(
    mask: np.ndarray,
    image_bgr: np.ndarray,
    config: PipelineConfig,
) -> np.ndarray:
    """Remove background-like dark shadow fringes from a warm-material mask."""

    if not config.use_shadow_suppression or np.count_nonzero(mask) == 0:
        return mask

    warm_score = warm_material_score(image_bgr)
    inside = mask > 0
    inside_count = max(int(np.count_nonzero(inside)), 1)
    warm_core = inside & (warm_score >= 0.32)
    warm_core_fraction = float(np.count_nonzero(warm_core)) / inside_count

    # Only use the warm-material shadow cleanup when the current mask clearly
    # contains a warm part. This prevents gray/metal/plastic product photos from
    # being damaged by terracotta-specific assumptions.
    if warm_core_fraction < config.shadow_min_material_core_fraction:
        return mask

    lab = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2LAB).astype(np.float32)
    hsv = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2HSV).astype(np.float32)
    samples = border_mask(mask.shape[:2], config.border_sample_fraction)

    bg_luma = float(np.median(lab[..., 0][samples]))
    bg_ab = np.median(lab[..., 1:3][samples], axis=0)
    bg_sat = float(np.median(hsv[..., 1][samples]))
    ab_distance = np.sqrt(np.sum(((lab[..., 1:3] - bg_ab) / 8.0) ** 2, axis=2))

    shadow_like = (
        inside
        & (warm_score <= config.shadow_low_material_score)
        & (lab[..., 0] <= bg_luma - config.shadow_min_luma_drop)
        & (ab_distance <= config.shadow_chroma_distance)
        & (hsv[..., 1] <= bg_sat + config.shadow_saturation_margin)
    )

    removed_fraction = float(np.count_nonzero(shadow_like)) / inside_count
    if removed_fraction <= 0.002 or removed_fraction > config.shadow_max_removed_fraction:
        return mask

    candidate = mask.copy()
    candidate[shadow_like] = 0
    candidate = clean_mask(candidate, config)
    main_only, _contours = keep_main_component(candidate)
    if np.count_nonzero(main_only) < inside_count * 0.70:
        return mask
    return main_only


def segment_part(image_bgr: np.ndarray, config: PipelineConfig) -> SegmentationResult:
    """Segment the main part using background modeling, clustering, and refinement."""

    score = foreground_distance_score(image_bgr, config)
    chroma_score = foreground_chroma_score(image_bgr, config)
    distance_mask = mask_from_foreground_score(score, config)
    chroma_mask = mask_from_foreground_score(chroma_score, config)
    cluster_mask = mask_from_kmeans(image_bgr, score, config)
    union_mask = clean_mask(cv2.bitwise_or(distance_mask, cluster_mask), config)
    edge_mask = edge_supported_mask(union_mask, image_bgr, config)

    candidates = {
        "background_distance": distance_mask,
        "background_chroma_distance": chroma_mask,
        "lab_hsv_xy_kmeans": cluster_mask,
        "combined": union_mask,
        "edge_supported_combined": edge_mask,
    }
    if config.use_warm_material_prior:
        warm_mask = mask_from_warm_prior(image_bgr, config)
        candidates["warm_material_prior"] = warm_mask
        candidates["distance_plus_warm_prior"] = clean_mask(
            cv2.bitwise_or(distance_mask, warm_mask),
            config,
        )

    candidate_scores = {
        method: mask_candidate_score(mask, score, config)
        for method, mask in candidates.items()
    }
    selected_method = max(candidate_scores, key=candidate_scores.get)
    selected_mask = candidates[selected_method]

    main_only, pre_refine_contours = keep_main_component(selected_mask)
    refined = refine_with_grabcut(image_bgr, main_only, config)
    shadow_suppressed = suppress_shadow_regions(refined, image_bgr, config)
    candidates["post_shadow_suppressed"] = shadow_suppressed
    final_mask, final_contours = keep_main_component(refined)
    if np.count_nonzero(shadow_suppressed) > 0:
        final_mask, final_contours = keep_main_component(shadow_suppressed)

    if np.count_nonzero(final_mask) == 0:
        final_mask = main_only
        final_contours = pre_refine_contours

    return SegmentationResult(
        mask=final_mask,
        foreground_score=score,
        method=selected_method,
        candidate_contours=pre_refine_contours or final_contours,
        intermediate_masks=candidates,
        candidate_scores={key: round(float(value), 4) for key, value in candidate_scores.items()},
    )
