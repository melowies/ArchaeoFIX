import '../../../field_staff/data/models/field_staff_models.dart';

const _unitQrTagType = 'UNIT';
const _contextQrTagType = 'CONTEXT_LOCUS';
const _findSpotQrTagType = 'FIND_SPOT';

FieldFragmentDraft applyQrResolution({
  required FieldFragmentDraft draft,
  required ResolvedQrLocationData resolved,
}) {
  final location = resolved.resolvedLocation;
  return draft.copyWith(
    captureSource: 'QR',
    qrValue: location.qrValue ?? draft.qrValue ?? '',
    qrTagTargetType: resolved.tagType,
    site: location.site ?? draft.site,
    unit: location.unit,
    clearUnit: location.unit == null,
    contextLocus: location.contextLocus,
    clearContextLocus: location.contextLocus == null,
    findSpot: location.findSpot,
    clearFindSpot: location.findSpot == null,
  );
}

FieldFragmentDraft applyUnitSelection({
  required FieldFragmentDraft draft,
  required LocationOptionsData options,
  required int? unitId,
}) {
  final nextDraft = _shouldClearQrForUnitChange(draft, unitId)
      ? _clearQrProvenance(draft)
      : draft;
  if (unitId == null) {
    return nextDraft.copyWith(
      site: options.site,
      clearUnit: true,
      clearContextLocus: true,
      clearFindSpot: true,
    );
  }

  final unit = options.units.firstWhere((item) => item.id == unitId);
  final unitChanged = nextDraft.unit?.id != unitId;
  return nextDraft.copyWith(
    site: options.site,
    unit: FieldLocationUnitSummary(
      id: unit.id,
      unitCode: unit.unitCode,
      title: unit.title,
      status: unit.status,
      statusLabel: unit.statusLabel,
      geometry: unit.geometry,
    ),
    clearContextLocus: unitChanged,
    clearFindSpot: unitChanged,
  );
}

FieldFragmentDraft applyContextSelection({
  required FieldFragmentDraft draft,
  required LocationOptionsData options,
  required int? contextId,
}) {
  final nextDraft = _shouldClearQrForContextChange(draft, contextId)
      ? _clearQrProvenance(draft)
      : draft;
  if (contextId == null) {
    return nextDraft.copyWith(clearContextLocus: true, clearFindSpot: true);
  }

  final contextItem = options.contextsLoci.firstWhere(
    (item) => item.id == contextId,
  );
  final contextChanged = nextDraft.contextLocus?.id != contextId;
  return nextDraft.copyWith(
    contextLocus: FieldLocationContextSummary(
      id: contextItem.id,
      code: contextItem.code,
      title: contextItem.title,
    ),
    clearFindSpot: contextChanged,
  );
}

FieldFragmentDraft applyFindSpotSelection({
  required FieldFragmentDraft draft,
  required LocationOptionsData options,
  required int? findSpotId,
}) {
  final nextDraft = _shouldClearQrForFindSpotChange(draft, findSpotId)
      ? _clearQrProvenance(draft)
      : draft;
  if (findSpotId == null) {
    return nextDraft.copyWith(clearFindSpot: true);
  }

  final spot = options.findSpots.firstWhere((item) => item.id == findSpotId);
  return nextDraft.copyWith(
    findSpot: FieldLocationFindSpotSummary(
      id: spot.id,
      spotCode: spot.spotCode,
      title: spot.title,
      operationalNote: spot.operationalNote,
      inputMethod: spot.inputMethod,
      inputMethodLabel: spot.inputMethodLabel,
    ),
  );
}

FieldFragmentDraft _clearQrProvenance(FieldFragmentDraft draft) {
  return draft.copyWith(
    captureSource: 'MANUAL',
    clearQrValue: true,
    clearQrTagTargetType: true,
  );
}

bool _shouldClearQrForUnitChange(FieldFragmentDraft draft, int? unitId) {
  if (draft.captureSource != 'QR' || (draft.qrValue?.trim().isEmpty ?? true)) {
    return false;
  }
  if (draft.qrTagTargetType
      case _unitQrTagType || _contextQrTagType || _findSpotQrTagType) {
    return draft.unit?.id != unitId;
  }
  return false;
}

bool _shouldClearQrForContextChange(FieldFragmentDraft draft, int? contextId) {
  if (draft.captureSource != 'QR' || (draft.qrValue?.trim().isEmpty ?? true)) {
    return false;
  }
  if (draft.qrTagTargetType case _contextQrTagType || _findSpotQrTagType) {
    return draft.contextLocus?.id != contextId;
  }
  return false;
}

bool _shouldClearQrForFindSpotChange(
  FieldFragmentDraft draft,
  int? findSpotId,
) {
  if (draft.captureSource != 'QR' || (draft.qrValue?.trim().isEmpty ?? true)) {
    return false;
  }
  if (draft.qrTagTargetType == _findSpotQrTagType) {
    return draft.findSpot?.id != findSpotId;
  }
  return false;
}
