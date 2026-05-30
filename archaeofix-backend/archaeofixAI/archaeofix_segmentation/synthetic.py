"""Synthetic support-image generation for first-stage segmentation checks."""

from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np

from .config import SyntheticPartConfig
from .io_utils import relative_or_absolute, write_image, write_jsonl


def _random_background(rng: np.random.Generator, height: int, width: int) -> np.ndarray:
    base = rng.integers(155, 235, size=3, dtype=np.uint8)
    image = np.full((height, width, 3), base, dtype=np.uint8)

    yy, xx = np.mgrid[0:height, 0:width].astype(np.float32)
    gradient = ((xx / max(width - 1, 1)) * rng.uniform(-28, 28)) + (
        (yy / max(height - 1, 1)) * rng.uniform(-28, 28)
    )
    for channel in range(3):
        image[..., channel] = np.clip(
            image[..., channel].astype(np.float32) + gradient,
            0,
            255,
        )

    noise = rng.normal(0, rng.uniform(4, 12), size=(height, width, 1)).astype(np.float32)
    image = np.clip(image.astype(np.float32) + noise, 0, 255).astype(np.uint8)

    if rng.random() < 0.75:
        spacing = int(rng.integers(8, 22))
        line_color = tuple(int(c) for c in np.clip(base.astype(int) - rng.integers(18, 42), 0, 255))
        for y in range(0, height, spacing):
            cv2.line(image, (0, y), (width, y + int(rng.integers(-3, 4))), line_color, 1)
    return image


def _random_part_contour(
    rng: np.random.Generator,
    height: int,
    width: int,
    config: SyntheticPartConfig,
) -> np.ndarray:
    center = np.array(
        [
            rng.uniform(width * 0.38, width * 0.62),
            rng.uniform(height * 0.38, height * 0.62),
        ],
        dtype=np.float32,
    )
    vertices = int(rng.integers(config.min_vertices, config.max_vertices + 1))
    angles = np.sort(rng.uniform(0, 2 * np.pi, size=vertices))
    base_radius = rng.uniform(
        min(height, width) * config.min_radius_fraction,
        min(height, width) * config.max_radius_fraction,
    )
    aspect = rng.uniform(0.55, 1.55)
    radii = base_radius * rng.uniform(0.68, 1.18, size=vertices)
    points = []
    rotation = rng.uniform(0, 2 * np.pi)
    rot = np.array(
        [
            [np.cos(rotation), -np.sin(rotation)],
            [np.sin(rotation), np.cos(rotation)],
        ],
        dtype=np.float32,
    )
    for angle, radius in zip(angles, radii):
        local = np.array([np.cos(angle) * radius * aspect, np.sin(angle) * radius], dtype=np.float32)
        points.append(center + rot @ local)
    points_array = np.array(points, dtype=np.int32)
    points_array[:, 0] = np.clip(points_array[:, 0], 8, width - 8)
    points_array[:, 1] = np.clip(points_array[:, 1], 8, height - 8)
    return points_array.reshape(-1, 1, 2)


def _draw_part_texture(
    rng: np.random.Generator,
    image: np.ndarray,
    mask: np.ndarray,
    contour: np.ndarray,
) -> None:
    material = rng.choice(["terracotta", "stone", "metal", "plastic"])
    colors = {
        "terracotta": np.array([rng.integers(76, 126), rng.integers(104, 158), rng.integers(148, 204)]),
        "stone": np.array([rng.integers(85, 145), rng.integers(88, 150), rng.integers(92, 152)]),
        "metal": np.array([rng.integers(115, 175), rng.integers(120, 182), rng.integers(125, 190)]),
        "plastic": np.array([rng.integers(40, 210), rng.integers(45, 210), rng.integers(45, 210)]),
    }
    base = colors[str(material)].astype(np.float32)
    part_pixels = mask > 0
    texture = rng.normal(0, rng.uniform(5, 18), size=image.shape).astype(np.float32)
    image[part_pixels] = np.clip(base + texture[part_pixels], 0, 255).astype(np.uint8)

    x, y, w, h = cv2.boundingRect(contour)
    line_count = int(rng.integers(8, 26))
    for _ in range(line_count):
        start = (int(rng.integers(x, x + max(w, 1))), int(rng.integers(y, y + max(h, 1))))
        end = (
            int(start[0] + rng.integers(-w // 2 - 1, w // 2 + 2)),
            int(start[1] + rng.integers(-h // 2 - 1, h // 2 + 2)),
        )
        color = tuple(int(c) for c in np.clip(base + rng.integers(-36, 37), 0, 255))
        cv2.line(image, start, end, color, int(rng.integers(1, 3)), cv2.LINE_AA)


def generate_synthetic_parts(
    output_root: Path,
    config: SyntheticPartConfig | None = None,
    project_root: Path | None = None,
) -> Path:
    """Generate synthetic part photos, masks, and a JSONL record manifest."""

    config = config or SyntheticPartConfig()
    project_root = project_root or Path.cwd()
    image_dir = output_root / "images"
    mask_dir = output_root / "masks"
    image_dir.mkdir(parents=True, exist_ok=True)
    mask_dir.mkdir(parents=True, exist_ok=True)

    rng = np.random.default_rng(config.seed)
    records: list[dict] = []
    for index in range(config.count):
        image = _random_background(rng, config.height, config.width)
        contour = _random_part_contour(rng, config.height, config.width, config)
        mask = np.zeros((config.height, config.width), dtype=np.uint8)
        cv2.drawContours(mask, [contour], -1, 255, cv2.FILLED)

        shadow = np.zeros_like(mask)
        offset = (int(rng.integers(-18, 32)), int(rng.integers(18, 52)))
        shifted = contour + np.array(offset, dtype=np.int32).reshape(1, 1, 2)
        cv2.drawContours(shadow, [shifted], -1, 180, cv2.FILLED)
        shadow = cv2.GaussianBlur(shadow, (0, 0), rng.uniform(10, 22))
        image = np.clip(image.astype(np.float32) - shadow[..., None].astype(np.float32) * 0.22, 0, 255)
        image = image.astype(np.uint8)

        _draw_part_texture(rng, image, mask, contour)
        alpha = (mask > 0).astype(np.uint8)
        edge = cv2.Canny(mask, 80, 160)
        image[edge > 0] = np.clip(image[edge > 0].astype(np.int16) - 28, 0, 255).astype(np.uint8)

        part_id = f"synthetic_part_{index + 1:04d}"
        image_path = image_dir / f"{part_id}.png"
        mask_path = mask_dir / f"{part_id}_mask.png"
        write_image(image_path, image)
        write_image(mask_path, alpha * 255)
        records.append(
            {
                "part_id": part_id,
                "image_path": relative_or_absolute(image_path, project_root),
                "ground_truth_mask_path": relative_or_absolute(mask_path, project_root),
                "source_type": "synthetic_support",
                "display_name": part_id,
                "product_category": "generated_part_profile",
            }
        )

    manifest_path = output_root / "records.jsonl"
    write_jsonl(manifest_path, records)
    return manifest_path
