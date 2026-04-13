import 'package:archaeofix_mobile/features/field_staff/data/models/field_staff_models.dart';
import 'package:archaeofix_mobile/features/fragments/presentation/screens/field_staff_location_logic.dart';
import 'package:archaeofix_mobile/shared/models/unit_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final site = FieldSiteSummary(
    id: 1,
    siteCode: 'SITE-1',
    name: 'Active Site',
    status: 'ACTIVE',
    statusLabel: 'Active',
  );
  final unitA = LocationUnitOption(
    id: 10,
    unitCode: 'A1',
    title: 'North Unit',
    status: 'ACTIVE',
    statusLabel: 'Active',
    contextCode: 'CTX-A1',
    recentFragmentCount: 3,
    operationalNote: 'North trench',
    geometry: const UnitGeometry(),
  );
  final unitB = LocationUnitOption(
    id: 11,
    unitCode: 'B2',
    title: 'West Unit',
    status: 'ACTIVE',
    statusLabel: 'Active',
    contextCode: 'CTX-B2',
    recentFragmentCount: 1,
    operationalNote: 'West trench',
    geometry: const UnitGeometry(),
  );
  final contextA1 = LocationContextOption(
    id: 20,
    unitId: unitA.id,
    code: 'CTX-A1',
    title: 'Context A1',
    description: 'Primary context',
  );
  final contextA2 = LocationContextOption(
    id: 21,
    unitId: unitA.id,
    code: 'CTX-A2',
    title: 'Context A2',
    description: 'Secondary context',
  );
  final spotA1 = LocationFindSpotOption(
    id: 30,
    unitId: unitA.id,
    contextLocusId: contextA1.id,
    spotCode: 'SP-A1',
    title: 'Spot A1',
    operationalNote: 'Spot one',
    inputMethod: 'MANUAL',
    inputMethodLabel: 'Manual',
  );
  final spotA2 = LocationFindSpotOption(
    id: 31,
    unitId: unitA.id,
    contextLocusId: contextA2.id,
    spotCode: 'SP-A2',
    title: 'Spot A2',
    operationalNote: 'Spot two',
    inputMethod: 'MANUAL',
    inputMethodLabel: 'Manual',
  );
  final options = LocationOptionsData(
    site: site,
    units: [unitA, unitB],
    contextsLoci: [contextA1, contextA2],
    findSpots: [spotA1, spotA2],
  );

  test('unit selection does not auto-select downstream location fields', () {
    final draft = applyUnitSelection(
      draft: const FieldFragmentDraft(),
      options: options,
      unitId: unitA.id,
    );

    expect(draft.unit?.id, unitA.id);
    expect(draft.contextLocus, isNull);
    expect(draft.findSpot, isNull);
    expect(draft.hasResolvedLocation, isFalse);
  });

  test('context selection keeps find spot explicit', () {
    final withUnit = applyUnitSelection(
      draft: const FieldFragmentDraft(),
      options: options,
      unitId: unitA.id,
    );

    final withContext = applyContextSelection(
      draft: withUnit,
      options: options,
      contextId: contextA1.id,
    );

    expect(withContext.unit?.id, unitA.id);
    expect(withContext.contextLocus?.id, contextA1.id);
    expect(withContext.findSpot, isNull);
    expect(withContext.hasResolvedLocation, isFalse);
  });

  test('changing upstream selections clears downstream values', () {
    final draft = FieldFragmentDraft(
      site: site,
      unit: FieldLocationUnitSummary(
        id: unitA.id,
        unitCode: unitA.unitCode,
        title: unitA.title,
        contextCode: unitA.contextCode,
        status: unitA.status,
        statusLabel: unitA.statusLabel,
        geometry: unitA.geometry,
      ),
      contextLocus: FieldLocationContextSummary(
        id: contextA1.id,
        code: contextA1.code,
        title: contextA1.title,
      ),
      findSpot: FieldLocationFindSpotSummary(
        id: spotA1.id,
        spotCode: spotA1.spotCode,
        title: spotA1.title,
        operationalNote: spotA1.operationalNote,
        inputMethod: spotA1.inputMethod,
        inputMethodLabel: spotA1.inputMethodLabel,
      ),
    );

    final afterUnitChange = applyUnitSelection(
      draft: draft,
      options: options,
      unitId: unitB.id,
    );
    expect(afterUnitChange.contextLocus, isNull);
    expect(afterUnitChange.findSpot, isNull);

    final afterContextChange = applyContextSelection(
      draft: draft,
      options: options,
      contextId: contextA2.id,
    );
    expect(afterContextChange.contextLocus?.id, contextA2.id);
    expect(afterContextChange.findSpot, isNull);
  });

  test(
    'unit QR resolution stays partial until downstream selections are explicit',
    () {
      final resolved = ResolvedQrLocationData(
        resolvedLocation: FieldResolvedLocation(
          captureSource: 'QR',
          captureSourceLabel: 'QR',
          pathLabel: 'Active Site / A1',
          qrValue: 'qr-unit',
          site: site,
          unit: FieldLocationUnitSummary(
            id: unitA.id,
            unitCode: unitA.unitCode,
            title: unitA.title,
            contextCode: unitA.contextCode,
            status: unitA.status,
            statusLabel: unitA.statusLabel,
            geometry: unitA.geometry,
          ),
        ),
        tagLabel: 'Unit Tag',
        tagType: 'UNIT',
        tagTypeLabel: 'Unit',
        tagDescription: 'Unit QR',
      );

      final draft = applyQrResolution(
        draft: const FieldFragmentDraft(),
        resolved: resolved,
      );

      expect(draft.captureSource, 'QR');
      expect(draft.qrValue, 'qr-unit');
      expect(draft.qrTagTargetType, 'UNIT');
      expect(draft.unit?.id, unitA.id);
      expect(draft.contextLocus, isNull);
      expect(draft.findSpot, isNull);
      expect(draft.hasResolvedLocation, isFalse);
    },
  );

  test('changing a QR-anchored field downgrades provenance to manual', () {
    final qrDraft = FieldFragmentDraft(
      captureSource: 'QR',
      qrValue: 'qr-context',
      qrTagTargetType: 'CONTEXT_LOCUS',
      site: site,
      unit: FieldLocationUnitSummary(
        id: unitA.id,
        unitCode: unitA.unitCode,
        title: unitA.title,
        contextCode: unitA.contextCode,
        status: unitA.status,
        statusLabel: unitA.statusLabel,
        geometry: unitA.geometry,
      ),
      contextLocus: FieldLocationContextSummary(
        id: contextA1.id,
        code: contextA1.code,
        title: contextA1.title,
      ),
    );

    final updated = applyContextSelection(
      draft: qrDraft,
      options: options,
      contextId: contextA2.id,
    );

    expect(updated.captureSource, 'MANUAL');
    expect(updated.qrValue, isNull);
    expect(updated.qrTagTargetType, isNull);
    expect(updated.contextLocus?.id, contextA2.id);
  });
}
