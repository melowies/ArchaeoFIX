"""Configuration for the first part profile image-processing pipeline."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class PipelineConfig:
    """Tunable parameters for part/background separation.

    The first version stays deliberately classical and inspectable. It combines
    background color modeling, clustering, optional material color cues, mask
    cleanup, GrabCut refinement, and contour QC. These defaults favor useful
    reviewable outputs under varied lighting rather than silently discarding
    difficult records.
    """

    input_extensions: tuple[str, ...] = (".jpg", ".jpeg", ".png", ".bmp", ".webp")

    clahe_clip_limit: float = 2.0
    clahe_tile_grid_size: tuple[int, int] = (8, 8)
    bilateral_diameter: int = 5
    bilateral_sigma_color: float = 45.0
    bilateral_sigma_space: float = 45.0

    border_sample_fraction: float = 0.055
    min_foreground_score: float = 0.18
    kmeans_max_side: int = 640
    kmeans_clusters: int = 5
    use_warm_material_prior: bool = True

    use_grabcut: bool = True
    grabcut_iterations: int = 4
    grabcut_border_fraction: float = 0.018

    morph_kernel_fraction: float = 0.006
    contour_simplify_epsilon_ratio: float = 0.0015
    border_touch_margin_px: int = 3

    min_mask_area_fraction: float = 0.006
    max_mask_area_fraction: float = 0.74
    multiple_object_area_ratio: float = 0.22
    suspicious_border_area_fraction: float = 0.015
    min_contour_length_px: float = 80.0

    use_shadow_suppression: bool = True
    shadow_low_material_score: float = 0.18
    shadow_min_luma_drop: float = 7.0
    shadow_chroma_distance: float = 2.8
    shadow_saturation_margin: float = 18.0
    shadow_min_material_core_fraction: float = 0.22
    shadow_max_removed_fraction: float = 0.30

    save_qc_montage: bool = True
    save_overlay: bool = True
    save_debug_masks: bool = False


@dataclass(frozen=True)
class SyntheticPartConfig:
    """Settings for generated support images with known masks."""

    count: int = 24
    width: int = 1024
    height: int = 1024
    seed: int = 42
    min_vertices: int = 7
    max_vertices: int = 16
    min_radius_fraction: float = 0.18
    max_radius_fraction: float = 0.34
