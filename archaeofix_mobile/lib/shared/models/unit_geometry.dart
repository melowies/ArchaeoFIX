import 'package:latlong2/latlong.dart';

class MapCoordinate {
  const MapCoordinate({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  LatLng get latLng => LatLng(latitude, longitude);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{'latitude': latitude, 'longitude': longitude};
  }

  factory MapCoordinate.fromJson(Map<String, dynamic> json) {
    return MapCoordinate(
      latitude: _asDouble(json['latitude'] ?? json['lat']),
      longitude: _asDouble(json['longitude'] ?? json['lng']),
    );
  }
}

class UnitGeometry {
  const UnitGeometry({
    this.center,
    this.boundaryPoints = const <MapCoordinate>[],
  });

  final MapCoordinate? center;
  final List<MapCoordinate> boundaryPoints;

  bool get hasCenter => center != null;
  bool get hasBoundary => boundaryPoints.length >= 3;
  bool get hasAnyGeometry => hasCenter || boundaryPoints.isNotEmpty;

  List<LatLng> get boundaryLatLngs =>
      boundaryPoints.map((point) => point.latLng).toList(growable: false);

  List<LatLng> get mapPoints => <LatLng>[
    if (center != null) center!.latLng,
    ...boundaryLatLngs,
  ];

  UnitGeometry copyWith({
    MapCoordinate? center,
    bool clearCenter = false,
    List<MapCoordinate>? boundaryPoints,
  }) {
    return UnitGeometry(
      center: clearCenter ? null : (center ?? this.center),
      boundaryPoints: boundaryPoints ?? this.boundaryPoints,
    );
  }

  Map<String, dynamic> toRequestPayload() {
    final roundedCenter = center == null
        ? null
        : MapCoordinate(
            latitude: _roundCoordinate(center!.latitude),
            longitude: _roundCoordinate(center!.longitude),
          );
    return <String, dynamic>{
      if (roundedCenter != null) 'center_latitude': roundedCenter.latitude,
      if (roundedCenter != null) 'center_longitude': roundedCenter.longitude,
      'boundary_points': boundaryPoints
          .map(
            (point) => MapCoordinate(
              latitude: _roundCoordinate(point.latitude),
              longitude: _roundCoordinate(point.longitude),
            ).toJson(),
          )
          .toList(growable: false),
    };
  }

  factory UnitGeometry.fromJson(Map<String, dynamic> json) {
    final centerLatitude = _nullableDouble(json['center_latitude']);
    final centerLongitude = _nullableDouble(json['center_longitude']);
    final boundaryPoints = _asList(json['boundary_points'])
        .map((item) => _asMap(item))
        .where((item) => item.isNotEmpty)
        .map(MapCoordinate.fromJson)
        .toList(growable: false);

    return UnitGeometry(
      center: centerLatitude != null && centerLongitude != null
          ? MapCoordinate(latitude: centerLatitude, longitude: centerLongitude)
          : null,
      boundaryPoints: boundaryPoints,
    );
  }
}

List<dynamic> _asList(dynamic value) {
  if (value is List) {
    return value;
  }
  return const <dynamic>[];
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }
  return const <String, dynamic>{};
}

double _asDouble(dynamic value) {
  if (value is double) {
    return value;
  }
  if (value is int) {
    return value.toDouble();
  }
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? 0;
  }
  return 0;
}

double? _nullableDouble(dynamic value) {
  if (value == null || value.toString().trim().isEmpty) {
    return null;
  }
  return _asDouble(value);
}

double _roundCoordinate(double value) {
  return double.parse(value.toStringAsFixed(6));
}
