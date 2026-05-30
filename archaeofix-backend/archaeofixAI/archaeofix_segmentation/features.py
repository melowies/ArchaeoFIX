"""Reusable fragment-level feature extraction for segmented ceramic sherds."""

from __future__ import annotations

import argparse
import csv
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
import json
from pathlib import Path
import sys
from typing import Any

import cv2
import numpy as np

if __package__ in (None, ""):
    package_root = Path(__file__).resolve().parents[1]
    if str(package_root) not in sys.path:
        sys.path.insert(0, str(package_root))
    from archaeofix_segmentation.io_utils import read_image, relative_or_absolute, write_json
    from archaeofix_segmentation.matching import (
        FragmentProfile,
        MatchingConfig,
        load_fragments_from_output_root,
        polyline_length,
        resample_polyline,
    )
else:
    from .io_utils import read_image, relative_or_absolute, write_json
    from .matching import (
        FragmentProfile,
        MatchingConfig,
        load_fragments_from_output_root,
        polyline_length,
        resample_polyline,
    )


FEATURE_VECTOR_FIELDS: tuple[str, ...] = (
    "shape.area_fraction",
    "shape.perimeter_over_diagonal",
    "shape.bbox_width_fraction",
    "shape.bbox_height_fraction",
    "shape.aspect_ratio_log",
    "shape.circularity",
    "shape.solidity",
    "shape.bbox_fill_ratio",
    "edges.count_fraction",
    "edges.length_mean_over_perimeter",
    "edges.length_max_over_perimeter",
    "edges.length_min_over_perimeter",
    "edges.length_std_over_perimeter",
    "edges.curvature_abs_mean_over_pi",
    "edges.curvature_abs_std_over_pi",
    "edges.curvature_abs_max_over_pi",
    "edges.corner_keypoint_count_fraction",
    "color.mean_rgb_r",
    "color.mean_rgb_g",
    "color.mean_rgb_b",
    "color.std_rgb_r",
    "color.std_rgb_g",
    "color.std_rgb_b",
    "color.mean_lab_l",
    "color.mean_lab_a_centered",
    "color.mean_lab_b_centered",
    "color.std_lab_l",
    "color.std_lab_a",
    "color.std_lab_b",
    "color.dominant_coverage_1",
    "texture.gradient_hist_00",
    "texture.gradient_hist_01",
    "texture.gradient_hist_02",
    "texture.gradient_hist_03",
    "texture.gradient_hist_04",
    "texture.gradient_hist_05",
    "texture.gradient_hist_06",
    "texture.gradient_hist_07",
    "texture.lbp_uniform_hist_00",
    "texture.lbp_uniform_hist_01",
    "texture.lbp_uniform_hist_02",
    "texture.lbp_uniform_hist_03",
    "texture.lbp_uniform_hist_04",
    "texture.lbp_uniform_hist_05",
    "texture.lbp_uniform_hist_06",
    "texture.lbp_uniform_hist_07",
    "texture.lbp_uniform_hist_08",
    "texture.lbp_uniform_hist_09",
)

_UNIFORM_LBP_LOOKUP = np.asarray(
    [
        (
            bin(code).count("1")
            if sum(
                ((code >> bit) & 1) != ((code >> ((bit + 1) % 8)) & 1)
                for bit in range(8)
            )
            <= 2
            else 9
        )
        for code in range(256)
    ],
    dtype=np.uint8,
)


@dataclass(frozen=True)
class FeatureExtractionConfig:
    """Settings for fragment feature extraction."""

    max_edge_candidates_per_fragment: int = MatchingConfig.max_edge_candidates_per_fragment
    max_color_pixels: int = 20000
    dominant_color_bins: int = 4
    dominant_color_count: int = 5
    gradient_histogram_bins: int = 8
    lbp_histogram_bins: int = 10
    include_visual_embedding: bool = False


def extract_features_from_output_root(
    input_root: Path,
    output_dir: Path | None = None,
    config: FeatureExtractionConfig | None = None,
    project_root: Path | None = None,
    limit: int | None = None,
) -> tuple[Path, Path, dict[str, Any]]:
    """Extract fragment features from a pipeline output root and save JSON/CSV."""

    config = config or FeatureExtractionConfig()
    project_root = project_root or Path.cwd()
    input_root = input_root.resolve()
    output_dir = (output_dir or input_root / "features").resolve()
    output_dir.mkdir(parents=True, exist_ok=True)

    matching_config = MatchingConfig(
        max_edge_candidates_per_fragment=config.max_edge_candidates_per_fragment
    )
    fragments = load_fragments_from_output_root(
        output_root=input_root,
        config=matching_config,
        project_root=project_root,
        limit=limit,
    )
    records = [
        extract_fragment_features(
            fragment=fragment,
            config=config,
            project_root=project_root,
        )
        for fragment in fragments
    ]

    payload: dict[str, Any] = {
        "schema_version": "1.0",
        "task": "fragment_feature_extraction",
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "source_output_root": relative_or_absolute(input_root, project_root),
        "fragment_count": len(records),
        "feature_vector_schema": list(FEATURE_VECTOR_FIELDS),
        "parameters": asdict(config),
        "fragments": records,
    }

    json_path = output_dir / "fragment_features.json"
    csv_path = output_dir / "fragment_features.csv"
    write_json(json_path, payload)
    _write_features_csv(csv_path, records)
    return json_path, csv_path, payload


def extract_fragment_features(
    fragment: FragmentProfile,
    config: FeatureExtractionConfig | None = None,
    project_root: Path | None = None,
) -> dict[str, Any]:
    """Compute feature groups and a fixed-order numeric vector for one fragment."""

    config = config or FeatureExtractionConfig()
    project_root = project_root or Path.cwd()
    image = _fragment_image(fragment)
    mask = fragment.mask > 0
    shape = _shape_features(fragment)
    edges = _edge_features(fragment)
    color = _color_features(image, mask, config)
    texture = _texture_features(image, mask, config)
    vector_values = _feature_vector_values(fragment, shape, edges, color, texture)
    visual_embedding = (
        _visual_embedding(image, fragment.mask, shape)
        if config.include_visual_embedding
        else {"status": "disabled", "model": None, "vector": None}
    )

    return {
        "fragment_id": fragment.fragment_id,
        "output_stem": fragment.output_stem,
        "paths": {
            "mask": relative_or_absolute(fragment.mask_path, project_root),
            "contour": relative_or_absolute(fragment.contour_path, project_root),
            "image": (
                relative_or_absolute(fragment.image_path, project_root)
                if fragment.image_path
                else None
            ),
        },
        "image_size": {
            "width": int(fragment.mask.shape[1]),
            "height": int(fragment.mask.shape[0]),
        },
        "shape": shape,
        "edges": edges,
        "color": color,
        "texture": texture,
        "visual_embedding": visual_embedding,
        "feature_vector": [round(float(value), 6) for value in vector_values],
    }


def load_feature_records(features_path: Path) -> dict[str, dict[str, Any]]:
    """Load cached feature records keyed by fragment id and output stem."""

    payload = json.loads(features_path.read_text(encoding="utf-8"))
    records: dict[str, dict[str, Any]] = {}
    for record in payload.get("fragments", []):
        if not isinstance(record, dict):
            continue
        for key_name in ("fragment_id", "output_stem"):
            key = record.get(key_name)
            if key not in ("", None):
                records[str(key)] = record
    return records


def _shape_features(fragment: FragmentProfile) -> dict[str, Any]:
    contour = np.asarray(fragment.contour_points, dtype=np.float32).reshape(-1, 2)
    area = int(np.count_nonzero(fragment.mask > 0))
    perimeter = float(polyline_length(contour, closed=True)) if len(contour) >= 2 else 0.0
    bbox_xyxy = fragment.bbox_xyxy
    width = float(fragment.bbox_width_px)
    height = float(fragment.bbox_height_px)
    bbox_area = width * height
    aspect_ratio = width / max(height, 1.0)
    circularity = 0.0
    if perimeter > 1e-6:
        circularity = float(np.clip((4.0 * np.pi * area) / (perimeter * perimeter), 0.0, 1.5))
    solidity = 0.0
    if len(contour) >= 3 and area > 0:
        contour_cv = contour.astype(np.float32).reshape(-1, 1, 2)
        hull = cv2.convexHull(contour_cv)
        hull_area = float(cv2.contourArea(hull))
        if hull_area > 1e-6:
            solidity = float(np.clip(area / hull_area, 0.0, 1.5))

    return {
        "area_px": area,
        "perimeter_px": round(perimeter, 3),
        "bounding_box": {
            "x_min": round(float(bbox_xyxy[0]), 3),
            "y_min": round(float(bbox_xyxy[1]), 3),
            "x_max": round(float(bbox_xyxy[2]), 3),
            "y_max": round(float(bbox_xyxy[3]), 3),
            "width_px": round(width, 3),
            "height_px": round(height, 3),
        },
        "aspect_ratio": round(aspect_ratio, 6),
        "circularity": round(circularity, 6),
        "solidity": round(solidity, 6),
        "bbox_fill_ratio": round(float(area / max(bbox_area, 1.0)), 6),
    }


def _edge_features(fragment: FragmentProfile) -> dict[str, Any]:
    lengths = [float(edge.length_px) for edge in fragment.edge_candidates]
    curvature_profiles: list[np.ndarray] = []
    keypoint_count = 0
    corner_count = 0
    for edge in fragment.edge_candidates:
        keypoint_count += len(edge.keypoints)
        corner_count += sum(1 for keypoint in edge.keypoints if keypoint.get("kind") == "corner")
        if len(edge.points) >= 3:
            sample_count = int(np.clip(edge.length_px / 3.0, 24, 160))
            samples = resample_polyline(edge.points, sample_count)
            curvature_profiles.append(_turning_angle_profile(samples))

    curvature_values = (
        np.abs(np.concatenate(curvature_profiles)).astype(np.float32)
        if curvature_profiles
        else np.zeros(0, dtype=np.float32)
    )
    length_stats = _basic_stats(np.asarray(lengths, dtype=np.float32))
    curvature_stats = _basic_stats(curvature_values)
    return {
        "edge_candidate_count": len(fragment.edge_candidates),
        "edge_lengths_px": [round(length, 3) for length in lengths],
        "edge_length_stats_px": length_stats,
        "curvature_abs_stats_radians": curvature_stats,
        "keypoint_count": int(keypoint_count),
        "corner_keypoint_count": int(corner_count),
    }


def _color_features(
    image: np.ndarray | None,
    mask: np.ndarray,
    config: FeatureExtractionConfig,
) -> dict[str, Any]:
    if image is None or not np.any(mask):
        return _empty_color_features()

    rgb_image = cv2.cvtColor(image, cv2.COLOR_BGR2RGB)
    lab_image = cv2.cvtColor(image, cv2.COLOR_BGR2LAB)
    rgb_pixels = _bounded_pixel_sample(rgb_image[mask].astype(np.float32), config.max_color_pixels)
    lab_pixels = _bounded_pixel_sample(lab_image[mask].astype(np.float32), config.max_color_pixels)
    mean_rgb = rgb_pixels.mean(axis=0)
    std_rgb = rgb_pixels.std(axis=0)
    mean_lab = lab_pixels.mean(axis=0)
    std_lab = lab_pixels.std(axis=0)
    return {
        "mean_rgb": _round_vector(mean_rgb),
        "mean_lab": _round_vector(mean_lab),
        "std_rgb": _round_vector(std_rgb),
        "std_lab": _round_vector(std_lab),
        "dominant_colors": _dominant_colors(rgb_pixels, config),
    }


def _texture_features(
    image: np.ndarray | None,
    mask: np.ndarray,
    config: FeatureExtractionConfig,
) -> dict[str, Any]:
    if image is None or not np.any(mask):
        return {
            "gradient_histogram": [0.0] * config.gradient_histogram_bins,
            "lbp_uniform_histogram": [0.0] * config.lbp_histogram_bins,
        }

    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    gradient_hist = _gradient_histogram(gray, mask, config.gradient_histogram_bins)
    lbp_hist = _lbp_uniform_histogram(gray, mask)
    return {
        "gradient_histogram": _round_vector(gradient_hist),
        "lbp_uniform_histogram": _round_vector(lbp_hist),
    }


def _feature_vector_values(
    fragment: FragmentProfile,
    shape: dict[str, Any],
    edges: dict[str, Any],
    color: dict[str, Any],
    texture: dict[str, Any],
) -> list[float]:
    image_area = max(float(fragment.mask.shape[0] * fragment.mask.shape[1]), 1.0)
    image_diag = max(float(np.hypot(fragment.mask.shape[1], fragment.mask.shape[0])), 1.0)
    perimeter = max(float(shape.get("perimeter_px", 0.0)), 1.0)
    bbox = shape.get("bounding_box", {})
    length_stats = edges.get("edge_length_stats_px", {})
    curvature_stats = edges.get("curvature_abs_stats_radians", {})
    mean_rgb = color.get("mean_rgb") or [0.0, 0.0, 0.0]
    std_rgb = color.get("std_rgb") or [0.0, 0.0, 0.0]
    mean_lab = color.get("mean_lab") or [0.0, 128.0, 128.0]
    std_lab = color.get("std_lab") or [0.0, 0.0, 0.0]
    dominant_colors = color.get("dominant_colors") or []
    dominant_coverage = float(dominant_colors[0]["fraction"]) if dominant_colors else 0.0
    gradient_hist = _fixed_length(texture.get("gradient_histogram", []), 8)
    lbp_hist = _fixed_length(texture.get("lbp_uniform_histogram", []), 10)

    values = [
        float(shape.get("area_px", 0.0)) / image_area,
        float(shape.get("perimeter_px", 0.0)) / image_diag,
        float(bbox.get("width_px", 0.0)) / max(float(fragment.mask.shape[1]), 1.0),
        float(bbox.get("height_px", 0.0)) / max(float(fragment.mask.shape[0]), 1.0),
        float(np.log(max(float(shape.get("aspect_ratio", 1.0)), 1e-6))),
        float(shape.get("circularity", 0.0)),
        float(shape.get("solidity", 0.0)),
        float(shape.get("bbox_fill_ratio", 0.0)),
        min(float(edges.get("edge_candidate_count", 0)) / 8.0, 1.0),
        float(length_stats.get("mean", 0.0)) / perimeter,
        float(length_stats.get("max", 0.0)) / perimeter,
        float(length_stats.get("min", 0.0)) / perimeter,
        float(length_stats.get("std", 0.0)) / perimeter,
        float(curvature_stats.get("mean", 0.0)) / np.pi,
        float(curvature_stats.get("std", 0.0)) / np.pi,
        float(curvature_stats.get("max", 0.0)) / np.pi,
        min(float(edges.get("corner_keypoint_count", 0)) / 24.0, 1.0),
        float(mean_rgb[0]) / 255.0,
        float(mean_rgb[1]) / 255.0,
        float(mean_rgb[2]) / 255.0,
        float(std_rgb[0]) / 128.0,
        float(std_rgb[1]) / 128.0,
        float(std_rgb[2]) / 128.0,
        float(mean_lab[0]) / 255.0,
        (float(mean_lab[1]) - 128.0) / 128.0,
        (float(mean_lab[2]) - 128.0) / 128.0,
        float(std_lab[0]) / 128.0,
        float(std_lab[1]) / 128.0,
        float(std_lab[2]) / 128.0,
        dominant_coverage,
    ]
    values.extend(float(value) for value in gradient_hist)
    values.extend(float(value) for value in lbp_hist)
    return [float(np.nan_to_num(value, nan=0.0, posinf=0.0, neginf=0.0)) for value in values]


def _fragment_image(fragment: FragmentProfile) -> np.ndarray | None:
    if fragment.image_path is None or not fragment.image_path.exists():
        return None
    image = read_image(fragment.image_path)
    if image.shape[:2] != fragment.mask.shape[:2]:
        image = cv2.resize(
            image,
            (fragment.mask.shape[1], fragment.mask.shape[0]),
            interpolation=cv2.INTER_AREA,
        )
    return image


def _dominant_colors(
    rgb_pixels: np.ndarray,
    config: FeatureExtractionConfig,
) -> list[dict[str, Any]]:
    if len(rgb_pixels) == 0:
        return []
    bins = max(2, int(config.dominant_color_bins))
    quantized = np.floor(rgb_pixels * bins / 256.0).astype(np.int16)
    quantized = np.clip(quantized, 0, bins - 1)
    keys, counts = np.unique(quantized, axis=0, return_counts=True)
    order = np.argsort(counts)[::-1]
    total = float(np.sum(counts))
    summary: list[dict[str, Any]] = []
    for index in order[: max(1, int(config.dominant_color_count))]:
        q = keys[int(index)].astype(np.float32)
        center_rgb = ((q + 0.5) * (256.0 / bins)).clip(0, 255)
        lab = cv2.cvtColor(np.uint8([[center_rgb[::-1]]]), cv2.COLOR_BGR2LAB)[0, 0]
        summary.append(
            {
                "rgb": [int(round(value)) for value in center_rgb.tolist()],
                "lab": [int(value) for value in lab.tolist()],
                "fraction": round(float(counts[int(index)] / max(total, 1.0)), 6),
            }
        )
    return summary


def _gradient_histogram(gray: np.ndarray, mask: np.ndarray, bins: int) -> np.ndarray:
    bins = max(1, int(bins))
    gray_float = gray.astype(np.float32)
    grad_x = cv2.Sobel(gray_float, cv2.CV_32F, 1, 0, ksize=3)
    grad_y = cv2.Sobel(gray_float, cv2.CV_32F, 0, 1, ksize=3)
    magnitude, angle = cv2.cartToPolar(grad_x, grad_y, angleInDegrees=False)
    orientation = np.mod(angle, np.pi)
    valid = mask & (magnitude > 1e-6)
    if not np.any(valid):
        return np.zeros(bins, dtype=np.float32)
    hist, _ = np.histogram(
        orientation[valid],
        bins=bins,
        range=(0.0, float(np.pi)),
        weights=magnitude[valid],
    )
    hist = hist.astype(np.float32)
    total = float(hist.sum())
    return hist / total if total > 1e-6 else hist


def _lbp_uniform_histogram(gray: np.ndarray, mask: np.ndarray) -> np.ndarray:
    if gray.shape[0] < 3 or gray.shape[1] < 3:
        return np.zeros(10, dtype=np.float32)
    center = gray[1:-1, 1:-1]
    code = np.zeros(center.shape, dtype=np.uint8)
    neighbors = (
        gray[:-2, :-2],
        gray[:-2, 1:-1],
        gray[:-2, 2:],
        gray[1:-1, 2:],
        gray[2:, 2:],
        gray[2:, 1:-1],
        gray[2:, :-2],
        gray[1:-1, :-2],
    )
    for bit, neighbor in enumerate(neighbors):
        code |= ((neighbor >= center).astype(np.uint8) << bit)
    valid = mask[1:-1, 1:-1]
    if not np.any(valid):
        return np.zeros(10, dtype=np.float32)
    mapped = _UNIFORM_LBP_LOOKUP[code[valid]]
    hist = np.bincount(mapped, minlength=10).astype(np.float32)
    total = float(hist.sum())
    return hist / total if total > 1e-6 else hist


def _visual_embedding(
    image: np.ndarray | None,
    mask: np.ndarray,
    shape: dict[str, Any],
) -> dict[str, Any]:
    if image is None:
        return {"status": "unavailable", "model": None, "vector": None, "reason": "no_source_image"}
    try:
        import torch
        from torchvision.models import MobileNet_V3_Small_Weights, mobilenet_v3_small
    except Exception as exc:  # pragma: no cover - optional dependency
        return {
            "status": "unavailable",
            "model": "torchvision.mobilenet_v3_small",
            "vector": None,
            "reason": f"import_failed:{type(exc).__name__}",
        }

    try:  # pragma: no cover - optional dependency and local weight cache
        weights = MobileNet_V3_Small_Weights.DEFAULT
        model = mobilenet_v3_small(weights=weights)
        model.classifier = torch.nn.Identity()
        model.eval()
        rgb_crop = _masked_bbox_crop_rgb(image, mask, shape)
        preprocess = weights.transforms()
        tensor = preprocess(rgb_crop).unsqueeze(0)
        with torch.no_grad():
            embedding = model(tensor).detach().cpu().numpy().reshape(-1)
    except Exception as exc:
        return {
            "status": "unavailable",
            "model": "torchvision.mobilenet_v3_small",
            "vector": None,
            "reason": f"model_failed:{type(exc).__name__}",
        }

    return {
        "status": "available",
        "model": "torchvision.mobilenet_v3_small",
        "vector": [round(float(value), 6) for value in embedding.tolist()],
    }


def _masked_bbox_crop_rgb(
    image: np.ndarray,
    mask: np.ndarray,
    shape: dict[str, Any],
) -> Any:
    bbox = shape.get("bounding_box", {})
    height, width = mask.shape[:2]
    x0 = int(max(0, np.floor(float(bbox.get("x_min", 0.0)))))
    y0 = int(max(0, np.floor(float(bbox.get("y_min", 0.0)))))
    x1 = int(min(width, np.ceil(float(bbox.get("x_max", width - 1))) + 1))
    y1 = int(min(height, np.ceil(float(bbox.get("y_max", height - 1))) + 1))
    if x0 >= x1 or y0 >= y1:
        crop = image
        crop_mask = mask > 0
    else:
        crop = image[y0:y1, x0:x1]
        crop_mask = mask[y0:y1, x0:x1] > 0
    rgb = cv2.cvtColor(crop, cv2.COLOR_BGR2RGB)
    background = np.full_like(rgb, 245)
    background[crop_mask] = rgb[crop_mask]
    try:
        from PIL import Image
    except Exception as exc:  # pragma: no cover - torchvision normally provides PIL
        raise RuntimeError("PIL is required for torchvision preprocessing") from exc
    return Image.fromarray(background)


def _turning_angle_profile(points: np.ndarray) -> np.ndarray:
    points = np.asarray(points, dtype=np.float32).reshape(-1, 2)
    profile = np.zeros(len(points), dtype=np.float32)
    if len(points) < 3:
        return profile
    previous_vectors = points[1:-1] - points[:-2]
    next_vectors = points[2:] - points[1:-1]
    previous_norms = np.linalg.norm(previous_vectors, axis=1)
    next_norms = np.linalg.norm(next_vectors, axis=1)
    valid = (previous_norms > 1e-6) & (next_norms > 1e-6)
    if np.any(valid):
        previous_unit = previous_vectors[valid] / previous_norms[valid].reshape(-1, 1)
        next_unit = next_vectors[valid] / next_norms[valid].reshape(-1, 1)
        cross = previous_unit[:, 0] * next_unit[:, 1] - previous_unit[:, 1] * next_unit[:, 0]
        dot = np.sum(previous_unit * next_unit, axis=1)
        profile_indices = np.flatnonzero(valid) + 1
        profile[profile_indices] = np.arctan2(cross, dot).astype(np.float32)
    if len(profile) > 2:
        profile[0] = profile[1]
        profile[-1] = profile[-2]
    return profile


def _basic_stats(values: np.ndarray) -> dict[str, float]:
    if len(values) == 0:
        return {"min": 0.0, "max": 0.0, "mean": 0.0, "std": 0.0}
    return {
        "min": round(float(np.min(values)), 6),
        "max": round(float(np.max(values)), 6),
        "mean": round(float(np.mean(values)), 6),
        "std": round(float(np.std(values)), 6),
    }


def _empty_color_features() -> dict[str, Any]:
    return {
        "mean_rgb": [0.0, 0.0, 0.0],
        "mean_lab": [0.0, 128.0, 128.0],
        "std_rgb": [0.0, 0.0, 0.0],
        "std_lab": [0.0, 0.0, 0.0],
        "dominant_colors": [],
    }


def _bounded_pixel_sample(pixels: np.ndarray, max_pixels: int) -> np.ndarray:
    if len(pixels) <= max_pixels:
        return pixels
    indices = np.linspace(0, len(pixels) - 1, max_pixels, dtype=np.int32)
    return pixels[indices]


def _round_vector(values: np.ndarray | list[float]) -> list[float]:
    return [round(float(value), 6) for value in np.asarray(values, dtype=np.float32).reshape(-1)]


def _fixed_length(values: Any, length: int) -> list[float]:
    output = [0.0] * length
    if isinstance(values, (list, tuple)):
        for index, value in enumerate(values[:length]):
            try:
                output[index] = float(value)
            except (TypeError, ValueError):
                output[index] = 0.0
    return output


def _write_features_csv(path: Path, records: list[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fieldnames = [
        "fragment_id",
        "output_stem",
        "area_px",
        "perimeter_px",
        "bbox_width_px",
        "bbox_height_px",
        "aspect_ratio",
        "circularity",
        "solidity",
        "edge_candidate_count",
        "edge_lengths_px",
        "corner_keypoint_count",
        "mean_rgb",
        "mean_lab",
        "std_rgb",
        "std_lab",
        "dominant_colors",
        "gradient_histogram",
        "lbp_uniform_histogram",
        "visual_embedding_status",
        "feature_vector",
    ]
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames)
        writer.writeheader()
        for record in records:
            shape = record.get("shape", {})
            bbox = shape.get("bounding_box", {})
            edges = record.get("edges", {})
            color = record.get("color", {})
            texture = record.get("texture", {})
            visual = record.get("visual_embedding", {})
            writer.writerow(
                {
                    "fragment_id": record.get("fragment_id"),
                    "output_stem": record.get("output_stem"),
                    "area_px": shape.get("area_px"),
                    "perimeter_px": shape.get("perimeter_px"),
                    "bbox_width_px": bbox.get("width_px"),
                    "bbox_height_px": bbox.get("height_px"),
                    "aspect_ratio": shape.get("aspect_ratio"),
                    "circularity": shape.get("circularity"),
                    "solidity": shape.get("solidity"),
                    "edge_candidate_count": edges.get("edge_candidate_count"),
                    "edge_lengths_px": json.dumps(edges.get("edge_lengths_px", []), ensure_ascii=False),
                    "corner_keypoint_count": edges.get("corner_keypoint_count"),
                    "mean_rgb": json.dumps(color.get("mean_rgb", []), ensure_ascii=False),
                    "mean_lab": json.dumps(color.get("mean_lab", []), ensure_ascii=False),
                    "std_rgb": json.dumps(color.get("std_rgb", []), ensure_ascii=False),
                    "std_lab": json.dumps(color.get("std_lab", []), ensure_ascii=False),
                    "dominant_colors": json.dumps(color.get("dominant_colors", []), ensure_ascii=False),
                    "gradient_histogram": json.dumps(texture.get("gradient_histogram", []), ensure_ascii=False),
                    "lbp_uniform_histogram": json.dumps(texture.get("lbp_uniform_histogram", []), ensure_ascii=False),
                    "visual_embedding_status": visual.get("status"),
                    "feature_vector": json.dumps(record.get("feature_vector", []), ensure_ascii=False),
                }
            )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Extract reusable fragment shape, edge, color, texture, and vector features."
    )
    parser.add_argument(
        "--input",
        type=Path,
        default=Path("outputs"),
        help="Segmentation output root with masks, contours, and optional metadata.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("outputs") / "features",
        help="Output folder for fragment_features.json and fragment_features.csv.",
    )
    parser.add_argument(
        "--max-fragments",
        type=int,
        default=None,
        help="Load only the first N fragments for a quick feature run.",
    )
    parser.add_argument(
        "--max-edge-candidates",
        type=int,
        default=FeatureExtractionConfig.max_edge_candidates_per_fragment,
        help="Maximum detected edge candidates per fragment.",
    )
    parser.add_argument(
        "--visual-embedding",
        action="store_true",
        help="Try to add an optional pretrained torchvision embedding when available locally.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    project_root = Path(__file__).resolve().parents[2]
    input_root = args.input.resolve()
    if not input_root.exists():
        print(f"Segmentation output root does not exist: {input_root}", file=sys.stderr)
        return 2

    config = FeatureExtractionConfig(
        max_edge_candidates_per_fragment=args.max_edge_candidates,
        include_visual_embedding=args.visual_embedding,
    )
    json_path, csv_path, payload = extract_features_from_output_root(
        input_root=input_root,
        output_dir=args.output.resolve(),
        config=config,
        project_root=project_root,
        limit=args.max_fragments,
    )
    print(f"Input outputs: {input_root}")
    print(f"Feature JSON:  {json_path}")
    print(f"Feature CSV:   {csv_path}")
    print(f"Fragments:     {payload['fragment_count']}")
    print(f"Vector length: {len(FEATURE_VECTOR_FIELDS)}")
    return 0 if payload["fragment_count"] > 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
