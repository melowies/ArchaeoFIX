"""Part record loading and default record generation."""

from __future__ import annotations

import csv
import json
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from .config import PipelineConfig
from .io_utils import iter_image_paths, safe_stem


@dataclass(frozen=True)
class PartRecord:
    """A single image-bearing part record for first-stage processing."""

    part_id: str
    image_path: Path
    source_type: str = "real_cached"
    source_url: str | None = None
    display_name: str | None = None
    product_category: str | None = None
    ground_truth_mask_path: Path | None = None
    attributes: dict[str, Any] = field(default_factory=dict)

    def to_jsonable(self, project_root: Path) -> dict[str, Any]:
        payload = asdict(self)
        payload["image_path"] = _path_to_string(self.image_path, project_root)
        payload["ground_truth_mask_path"] = (
            _path_to_string(self.ground_truth_mask_path, project_root)
            if self.ground_truth_mask_path
            else None
        )
        return payload


def _path_to_string(path: Path | None, project_root: Path) -> str | None:
    if path is None:
        return None
    try:
        return str(path.resolve().relative_to(project_root.resolve()))
    except ValueError:
        return str(path.resolve())


def _resolve_path(value: str | None, base_dir: Path, project_root: Path) -> Path | None:
    if not value:
        return None
    path = Path(value)
    if path.is_absolute():
        return path
    candidate = base_dir / path
    if candidate.exists():
        return candidate
    return project_root / path


def records_from_folder(
    input_dir: Path,
    config: PipelineConfig | None = None,
    source_type: str = "real_cached",
) -> list[PartRecord]:
    """Create records from a folder of cached real or synthetic images."""

    config = config or PipelineConfig()
    records: list[PartRecord] = []
    for image_path in iter_image_paths(input_dir, config.input_extensions):
        records.append(
            PartRecord(
                part_id=safe_stem(image_path),
                image_path=image_path,
                source_type=source_type,
                display_name=image_path.name,
            )
        )
    return records


def read_part_records(path: Path, project_root: Path | None = None) -> list[PartRecord]:
    """Read part records from JSON, JSONL, or CSV.

    Expected fields are ``part_id`` and ``image_path``. Optional fields include
    ``source_type``, ``source_url``, ``display_name``, ``product_category``, and
    ``ground_truth_mask_path``. Any additional fields are preserved under
    ``attributes``.
    """

    project_root = project_root or Path.cwd()
    suffix = path.suffix.lower()
    raw_records: list[dict[str, Any]]
    if suffix == ".jsonl":
        raw_records = [
            json.loads(line)
            for line in path.read_text(encoding="utf-8").splitlines()
            if line.strip()
        ]
    elif suffix == ".json":
        payload = json.loads(path.read_text(encoding="utf-8"))
        if isinstance(payload, dict):
            raw_records = list(payload.get("records", []))
        else:
            raw_records = list(payload)
    elif suffix == ".csv":
        with path.open("r", encoding="utf-8-sig", newline="") as handle:
            raw_records = list(csv.DictReader(handle))
    else:
        raise ValueError(f"Unsupported record file type: {path.suffix}")

    records: list[PartRecord] = []
    known_fields = {
        "part_id",
        "image_path",
        "source_type",
        "source_url",
        "display_name",
        "product_category",
        "ground_truth_mask_path",
    }
    for index, raw in enumerate(raw_records, start=1):
        image_path = _resolve_path(str(raw.get("image_path", "")), path.parent, project_root)
        if image_path is None:
            raise ValueError(f"Record {index} is missing image_path")
        part_id = str(raw.get("part_id") or safe_stem(image_path))
        gt_mask = _resolve_path(
            str(raw.get("ground_truth_mask_path", "")),
            path.parent,
            project_root,
        )
        attributes = {
            key: value
            for key, value in raw.items()
            if key not in known_fields and value not in ("", None)
        }
        records.append(
            PartRecord(
                part_id=part_id,
                image_path=image_path,
                source_type=str(raw.get("source_type") or "real_cached"),
                source_url=raw.get("source_url") or None,
                display_name=raw.get("display_name") or image_path.name,
                product_category=raw.get("product_category") or None,
                ground_truth_mask_path=gt_mask,
                attributes=attributes,
            )
        )
    return records
