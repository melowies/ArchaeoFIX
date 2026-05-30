"""Small IO helpers with Windows-friendly image read/write behavior."""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Iterable

import cv2
import numpy as np


def iter_image_paths(input_dir: Path, extensions: Iterable[str]) -> list[Path]:
    """Return supported images in deterministic order."""

    exts = {ext.lower() for ext in extensions}
    return sorted(
        path
        for path in input_dir.rglob("*")
        if path.is_file() and path.suffix.lower() in exts
    )


def safe_stem(value: str | Path) -> str:
    """Create a filesystem-safe stem while preserving human readability."""

    raw = value.stem if isinstance(value, Path) else str(value)
    stem = re.sub(r"[^A-Za-z0-9._-]+", "_", raw).strip("._-")
    return stem or "part"


def unique_stem(base_value: str | Path, used: set[str]) -> str:
    """Return a collision-free output stem."""

    base = safe_stem(base_value)
    candidate = base
    counter = 2
    while candidate in used:
        candidate = f"{base}_{counter}"
        counter += 1
    used.add(candidate)
    return candidate


def read_image(path: Path) -> np.ndarray:
    """Read an image as BGR uint8."""

    data = np.fromfile(str(path), dtype=np.uint8)
    image = cv2.imdecode(data, cv2.IMREAD_COLOR)
    if image is None:
        raise ValueError(f"Could not decode image: {path}")
    return image


def read_mask(path: Path) -> np.ndarray:
    """Read a binary mask as uint8."""

    data = np.fromfile(str(path), dtype=np.uint8)
    mask = cv2.imdecode(data, cv2.IMREAD_GRAYSCALE)
    if mask is None:
        raise ValueError(f"Could not decode mask: {path}")
    return (mask > 0).astype(np.uint8) * 255


def write_image(path: Path, image: np.ndarray) -> None:
    """Write a BGR/grayscale image using OpenCV encoding."""

    path.parent.mkdir(parents=True, exist_ok=True)
    success, encoded = cv2.imencode(path.suffix, image)
    if not success:
        raise ValueError(f"Could not encode image for output: {path}")
    encoded.tofile(str(path))


def write_json(path: Path, payload: dict) -> None:
    """Write a UTF-8 JSON file with stable formatting."""

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")


def read_json(path: Path) -> dict:
    """Read a UTF-8 JSON file."""

    return json.loads(path.read_text(encoding="utf-8"))


def write_jsonl(path: Path, records: Iterable[dict]) -> None:
    """Write newline-delimited JSON records."""

    path.parent.mkdir(parents=True, exist_ok=True)
    lines = [json.dumps(record, ensure_ascii=False, sort_keys=True) for record in records]
    path.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")


def relative_or_absolute(path: Path, base: Path) -> str:
    """Use readable relative paths when possible."""

    try:
        return str(path.resolve().relative_to(base.resolve()))
    except ValueError:
        return str(path.resolve())
