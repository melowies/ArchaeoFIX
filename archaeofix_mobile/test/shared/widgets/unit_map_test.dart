import 'package:archaeofix_mobile/shared/widgets/unit_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('initial unit map zoom leaves room around dense unit clusters', () {
    final zoom = unitMapInitialZoomForTesting(const [
      LatLng(39.9251, 32.8364),
      LatLng(39.9257, 32.8369),
      LatLng(39.9263, 32.8373),
    ]);

    expect(zoom, lessThanOrEqualTo(14.7));
  });

  test('initial unit map zoom still fits wider unit spreads', () {
    final zoom = unitMapInitialZoomForTesting(const [
      LatLng(39.90, 32.80),
      LatLng(39.98, 32.91),
    ]);

    expect(zoom, lessThanOrEqualTo(12.4));
  });
}
