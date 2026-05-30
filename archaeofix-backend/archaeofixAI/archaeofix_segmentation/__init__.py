"""ArchaeoFIX first-stage image processing package."""

from .config import PipelineConfig, SyntheticPartConfig
from .features import FeatureExtractionConfig, extract_features_from_output_root
from .matching import MatchingConfig, match_output_root
from .pipeline import process_folder, process_part_record, process_records
from .records import PartRecord, records_from_folder, read_part_records

__all__ = [
    "MatchingConfig",
    "PartRecord",
    "FeatureExtractionConfig",
    "PipelineConfig",
    "SyntheticPartConfig",
    "extract_features_from_output_root",
    "match_output_root",
    "process_folder",
    "process_part_record",
    "process_records",
    "read_part_records",
    "records_from_folder",
]
