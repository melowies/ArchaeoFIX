import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/env.dart';
import '../../features/home/presentation/widgets/supervisor_ui.dart';
import '../models/unit_geometry.dart';

const _fallbackTileUrlTemplate =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _tileUserAgent = 'ArchaeoFIX/1.0 (com.archaeofix.mobile)';
const _baseTileLoadTimeout = Duration(seconds: 6);
const _mapMinimumZoom = 5.6;
const _mapInitialMaximumZoom = 14.7;
const _mapMaximumZoom = 19.0;
const _mapViewportPaddingFactor = 1.75;

String get _baseTileUrlTemplate {
  final apiBaseUrl = Env.apiBaseUrl.replaceFirst(RegExp(r'/$'), '');
  return '$apiBaseUrl/map/tiles/{z}/{x}/{y}.png';
}

class UnitMapItem {
  const UnitMapItem({
    required this.id,
    required this.code,
    required this.title,
    required this.geometry,
    this.contextCode = '',
    this.statusLabel = '',
    this.note = '',
  });

  final String id;
  final String code;
  final String title;
  final UnitGeometry geometry;
  final String contextCode;
  final String statusLabel;
  final String note;

  bool get isVisibleOnMap => geometry.hasAnyGeometry;
  String get mapLabel {
    final resolved = contextCode.trim();
    if (resolved.isNotEmpty) {
      return resolved;
    }
    return _extractContextCode(code);
  }

  MapCoordinate? get focusPoint {
    if (geometry.center != null) {
      return geometry.center;
    }
    if (geometry.boundaryPoints.isEmpty) {
      return null;
    }

    final latitudes = geometry.boundaryPoints
        .map((point) => point.latitude)
        .toList(growable: false);
    final longitudes = geometry.boundaryPoints
        .map((point) => point.longitude)
        .toList(growable: false);

    return MapCoordinate(
      latitude:
          (latitudes.reduce((left, right) => left + right)) / latitudes.length,
      longitude:
          (longitudes.reduce((left, right) => left + right)) /
          longitudes.length,
    );
  }
}

enum UnitGeometryEditMode { center, boundary }

class UnitMapBrowser extends StatefulWidget {
  const UnitMapBrowser({
    super.key,
    required this.units,
    this.selectedUnitId,
    this.onUnitSelected,
    this.height = 260,
    this.emptyMessage = 'Units with map geometry will appear here.',
    this.focusOnSelectedUnit = false,
  });

  final List<UnitMapItem> units;
  final String? selectedUnitId;
  final ValueChanged<UnitMapItem>? onUnitSelected;
  final double height;
  final String emptyMessage;
  final bool focusOnSelectedUnit;

  @override
  State<UnitMapBrowser> createState() => _UnitMapBrowserState();
}

class _UnitMapBrowserState extends State<UnitMapBrowser> {
  late final MapController _mapController = MapController();

  @override
  Widget build(BuildContext context) {
    final visibleUnits = widget.units
        .where((unit) => unit.isVisibleOnMap)
        .toList(growable: false);

    if (visibleUnits.isEmpty) {
      return _MapEmptyState(
        message: widget.emptyMessage,
        height: widget.height,
      );
    }

    UnitMapItem? selectedUnit;
    if (widget.selectedUnitId != null) {
      for (final unit in visibleUnits) {
        if (unit.id == widget.selectedUnitId) {
          selectedUnit = unit;
          break;
        }
      }
    }
    final viewportPoints =
        widget.focusOnSelectedUnit &&
            selectedUnit != null &&
            selectedUnit.geometry.mapPoints.isNotEmpty
        ? selectedUnit.geometry.mapPoints
        : visibleUnits
              .expand((unit) => unit.geometry.mapPoints)
              .toList(growable: false);
    final viewport = _MapViewport.fromPoints(viewportPoints);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: widget.height,
            child: _buildMap(
              viewport: viewport,
              units: visibleUnits,
              selectedUnitId: widget.selectedUnitId,
              onUnitSelected: widget.onUnitSelected,
              mapController: _mapController,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Map data (c) OpenStreetMap contributors',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 11.2,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class UnitGeometryEditor extends StatefulWidget {
  const UnitGeometryEditor({
    super.key,
    required this.center,
    required this.boundaryPoints,
    required this.onCenterSelected,
    required this.onBoundaryPointAdded,
    required this.onUndoBoundaryPoint,
    required this.onClearBoundary,
    required this.onClearCenter,
    this.nearbyUnits = const <UnitMapItem>[],
    this.height = 300,
  });

  final MapCoordinate? center;
  final List<MapCoordinate> boundaryPoints;
  final ValueChanged<MapCoordinate> onCenterSelected;
  final ValueChanged<MapCoordinate> onBoundaryPointAdded;
  final VoidCallback onUndoBoundaryPoint;
  final VoidCallback onClearBoundary;
  final VoidCallback onClearCenter;
  final List<UnitMapItem> nearbyUnits;
  final double height;

  @override
  State<UnitGeometryEditor> createState() => _UnitGeometryEditorState();
}

class _UnitGeometryEditorState extends State<UnitGeometryEditor> {
  UnitGeometryEditMode _mode = UnitGeometryEditMode.center;
  late final MapController _mapController = MapController();

  @override
  Widget build(BuildContext context) {
    final draftGeometry = UnitGeometry(
      center: widget.center,
      boundaryPoints: widget.boundaryPoints,
    );
    final viewportPoints = draftGeometry.mapPoints.isNotEmpty
        ? draftGeometry.mapPoints
        : widget.nearbyUnits
              .where((unit) => unit.isVisibleOnMap)
              .expand((unit) => unit.geometry.mapPoints)
              .toList(growable: false);
    final viewport = _MapViewport.fromPoints(viewportPoints);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _EditorModeChip(
              label: 'Set Center',
              icon: Icons.my_location_rounded,
              selected: _mode == UnitGeometryEditMode.center,
              onTap: () => setState(() => _mode = UnitGeometryEditMode.center),
            ),
            _EditorModeChip(
              label: 'Add Boundary',
              icon: Icons.polyline_rounded,
              selected: _mode == UnitGeometryEditMode.boundary,
              enabled: widget.center != null,
              onTap: () =>
                  setState(() => _mode = UnitGeometryEditMode.boundary),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _mode == UnitGeometryEditMode.center
              ? 'Tap the map to place the unit center.'
              : 'Tap the map to add polygon corners around the unit boundary.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 12.2,
            fontWeight: FontWeight.w500,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: widget.height,
            child: _buildMap(
              viewport: viewport,
              units: widget.nearbyUnits
                  .where((unit) => unit.isVisibleOnMap)
                  .toList(growable: false),
              selectedUnitId: null,
              onMapTap: (coordinate) {
                if (_mode == UnitGeometryEditMode.center) {
                  widget.onCenterSelected(coordinate);
                  return;
                }
                if (widget.center == null) {
                  return;
                }
                widget.onBoundaryPointAdded(coordinate);
              },
              draftGeometry: draftGeometry,
              mapController: _mapController,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _EditorStatChip(
              icon: Icons.place_outlined,
              label: widget.center == null
                  ? 'Center not set'
                  : 'Center selected',
            ),
            _EditorStatChip(
              icon: Icons.timeline_rounded,
              label: '${widget.boundaryPoints.length} boundary points',
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _EditorActionChip(
              label: 'Undo Last Point',
              icon: Icons.undo_rounded,
              enabled: widget.boundaryPoints.isNotEmpty,
              onTap: widget.onUndoBoundaryPoint,
            ),
            _EditorActionChip(
              label: 'Clear Boundary',
              icon: Icons.layers_clear_outlined,
              enabled: widget.boundaryPoints.isNotEmpty,
              onTap: widget.onClearBoundary,
            ),
            _EditorActionChip(
              label: 'Clear Center',
              icon: Icons.center_focus_strong_rounded,
              enabled: widget.center != null,
              onTap: widget.onClearCenter,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Existing mapped units stay visible for reference while you place the new one.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 11.4,
            fontWeight: FontWeight.w500,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Map data (c) OpenStreetMap contributors',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 11.2,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

Widget _buildMap({
  required _MapViewport viewport,
  required List<UnitMapItem> units,
  required String? selectedUnitId,
  required MapController mapController,
  ValueChanged<UnitMapItem>? onUnitSelected,
  ValueChanged<MapCoordinate>? onMapTap,
  UnitGeometry? draftGeometry,
}) {
  return _UnitMapCanvas(
    viewport: viewport,
    units: units,
    selectedUnitId: selectedUnitId,
    mapController: mapController,
    onUnitSelected: onUnitSelected,
    onMapTap: onMapTap,
    draftGeometry: draftGeometry,
  );
}

class _UnitMapCanvas extends StatefulWidget {
  const _UnitMapCanvas({
    required this.viewport,
    required this.units,
    required this.selectedUnitId,
    required this.mapController,
    this.onUnitSelected,
    this.onMapTap,
    this.draftGeometry,
  });

  final _MapViewport viewport;
  final List<UnitMapItem> units;
  final String? selectedUnitId;
  final MapController mapController;
  final ValueChanged<UnitMapItem>? onUnitSelected;
  final ValueChanged<MapCoordinate>? onMapTap;
  final UnitGeometry? draftGeometry;

  @override
  State<_UnitMapCanvas> createState() => _UnitMapCanvasState();
}

class _UnitMapCanvasState extends State<_UnitMapCanvas> {
  var _hasTileLoadError = false;
  var _hasLoadedBaseTile = false;
  var _tileLayerVersion = 0;
  Timer? _tileLoadTimer;

  @override
  void initState() {
    super.initState();
    _startTileLoadTimer();
  }

  @override
  void dispose() {
    _tileLoadTimer?.cancel();
    super.dispose();
  }

  void _startTileLoadTimer() {
    _tileLoadTimer?.cancel();
    _tileLoadTimer = Timer(_baseTileLoadTimeout, () {
      if (!mounted || _hasLoadedBaseTile || _hasTileLoadError) {
        return;
      }
      debugPrint(
        'Base map tiles did not finish loading within '
        '${_baseTileLoadTimeout.inSeconds}s.',
      );
      setState(() => _hasTileLoadError = true);
    });
  }

  void _handleTileLoadError(
    TileImage tile,
    Object error,
    StackTrace? stackTrace,
  ) {
    debugPrint('Base map tile failed to load (${tile.coordinates}): $error');
    if (!mounted || _hasTileLoadError) {
      return;
    }
    setState(() => _hasTileLoadError = true);
  }

  void _retryTiles() {
    setState(() {
      _hasTileLoadError = false;
      _hasLoadedBaseTile = false;
      _tileLayerVersion++;
    });
    _startTileLoadTimer();
  }

  Widget _trackTileLoad(BuildContext context, Widget tileWidget, TileImage tile) {
    if (!_hasLoadedBaseTile &&
        !tile.loadError &&
        tile.loadFinishedAt != null) {
      _hasLoadedBaseTile = true;
      _tileLoadTimer?.cancel();
      if (_hasTileLoadError) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _hasTileLoadError = false);
          }
        });
      }
    }
    return tileWidget;
  }

  @override
  Widget build(BuildContext context) {
    final polygons = widget.units
        .where((unit) => unit.geometry.hasBoundary)
        .map(
          (unit) => Polygon(
            points: unit.geometry.boundaryLatLngs,
            color: unit.id == widget.selectedUnitId
                ? SupervisorPalette.primary.withValues(alpha: 0.18)
                : const Color(0xFF315C67).withValues(alpha: 0.12),
            borderColor: unit.id == widget.selectedUnitId
                ? SupervisorPalette.primary
                : const Color(0xFF315C67).withValues(alpha: 0.78),
            borderStrokeWidth: unit.id == widget.selectedUnitId ? 2.4 : 1.6,
          ),
        )
        .toList(growable: false);

    final markers = widget.units
        .map((unit) => MapEntry(unit, unit.focusPoint))
        .where((entry) => entry.value != null)
        .map(
          (entry) => Marker(
            point: entry.value!.latLng,
            width: 92,
            height: 54,
            child: GestureDetector(
              onTap: widget.onUnitSelected == null
                  ? null
                  : () => widget.onUnitSelected!(entry.key),
              child: _UnitMarkerChip(
                label: entry.key.mapLabel,
                selected: entry.key.id == widget.selectedUnitId,
              ),
            ),
          ),
        )
        .toList(growable: false);

    final draftPolygons =
        widget.draftGeometry != null && widget.draftGeometry!.hasBoundary
        ? <Polygon>[
            Polygon(
              points: widget.draftGeometry!.boundaryLatLngs,
              color: SupervisorPalette.primary.withValues(alpha: 0.22),
              borderColor: SupervisorPalette.primaryDark,
              borderStrokeWidth: 2.8,
            ),
          ]
        : const <Polygon>[];

    final draftMarkers = widget.draftGeometry?.center == null
        ? const <Marker>[]
        : <Marker>[
            Marker(
              point: widget.draftGeometry!.center!.latLng,
              width: 88,
              height: 56,
              child: const _DraftCenterMarker(),
            ),
          ];
    final draftPointMarkers = widget.draftGeometry == null
        ? const <Marker>[]
        : widget.draftGeometry!.boundaryPoints
              .map(
                (point) => Marker(
                  point: point.latLng,
                  width: 18,
                  height: 18,
                  child: const _BoundaryPointMarker(),
                ),
              )
              .toList(growable: false);

    return Stack(
      children: [
        RepaintBoundary(
          child: FlutterMap(
            mapController: widget.mapController,
            options: MapOptions(
              initialCenter: widget.viewport.center,
              initialZoom: widget.viewport.zoom,
              minZoom: _mapMinimumZoom,
              maxZoom: _mapMaximumZoom,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onTap: widget.onMapTap == null
                  ? null
                  : (_, point) => widget.onMapTap!(
                      MapCoordinate(
                        latitude: point.latitude,
                        longitude: point.longitude,
                      ),
                    ),
            ),
            children: [
              TileLayer(
                key: ValueKey('site-map-tiles-$_tileLayerVersion'),
                urlTemplate: _baseTileUrlTemplate,
                fallbackUrl: _fallbackTileUrlTemplate,
                tileProvider: NetworkTileProvider(
                  headers: {'User-Agent': _tileUserAgent},
                ),
                userAgentPackageName: 'com.archaeofix.mobile',
                evictErrorTileStrategy: EvictErrorTileStrategy.notVisible,
                errorTileCallback: _handleTileLoadError,
                tileBuilder: _trackTileLoad,
              ),
              if (polygons.isNotEmpty) PolygonLayer(polygons: polygons),
              if (draftPolygons.isNotEmpty)
                PolygonLayer(polygons: draftPolygons),
              if (markers.isNotEmpty) MarkerLayer(markers: markers),
              if (draftPointMarkers.isNotEmpty)
                MarkerLayer(markers: draftPointMarkers),
              if (draftMarkers.isNotEmpty) MarkerLayer(markers: draftMarkers),
            ],
          ),
        ),
        if (_hasTileLoadError)
          Positioned(
            left: 10,
            bottom: 10,
            child: _MapTileErrorBadge(onRetry: _retryTiles),
          ),
        Positioned(
          right: 10,
          top: 10,
          child: _MapZoomControls(
            controller: widget.mapController,
            viewport: widget.viewport,
          ),
        ),
      ],
    );
  }
}

class _MapViewport {
  const _MapViewport({required this.center, required this.zoom});

  final LatLng center;
  final double zoom;

  factory _MapViewport.fromPoints(List<LatLng> points) {
    if (points.isEmpty) {
      return const _MapViewport(center: LatLng(39.0, 35.0), zoom: 5.6);
    }

    double minLatitude = points.first.latitude;
    double maxLatitude = points.first.latitude;
    double minLongitude = points.first.longitude;
    double maxLongitude = points.first.longitude;

    for (final point in points.skip(1)) {
      minLatitude = math.min(minLatitude, point.latitude);
      maxLatitude = math.max(maxLatitude, point.latitude);
      minLongitude = math.min(minLongitude, point.longitude);
      maxLongitude = math.max(maxLongitude, point.longitude);
    }

    final latitudeSpan = maxLatitude - minLatitude;
    final longitudeSpan = maxLongitude - minLongitude;
    final maxSpan = math.max(latitudeSpan, longitudeSpan);
    final paddedSpan = maxSpan * _mapViewportPaddingFactor;

    return _MapViewport(
      center: LatLng(
        (minLatitude + maxLatitude) / 2,
        (minLongitude + maxLongitude) / 2,
      ),
      zoom: _zoomForSpan(
        paddedSpan,
      ).clamp(_mapMinimumZoom, _mapInitialMaximumZoom),
    );
  }
}

@visibleForTesting
double unitMapInitialZoomForTesting(List<LatLng> points) {
  return _MapViewport.fromPoints(points).zoom;
}

double _zoomForSpan(double maxSpan) {
  if (maxSpan <= 0.0015) {
    return 17.0;
  }
  if (maxSpan <= 0.004) {
    return 16.2;
  }
  if (maxSpan <= 0.012) {
    return 15.3;
  }
  if (maxSpan <= 0.04) {
    return 14.2;
  }
  if (maxSpan <= 0.15) {
    return 12.4;
  }
  if (maxSpan <= 0.75) {
    return 10.5;
  }
  if (maxSpan <= 3) {
    return 8.0;
  }
  return 5.6;
}

class _UnitMarkerChip extends StatelessWidget {
  const _UnitMarkerChip({required this.label, required this.selected});

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? SupervisorPalette.primaryDark
              : const Color(0xFFF8F1E8),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? SupervisorPalette.primary
                : Colors.white.withValues(alpha: 0.94),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: selected ? Colors.white : SupervisorPalette.textPrimary,
            fontSize: 11.6,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

String _extractContextCode(String source) {
  final match = RegExp(
    r'(CTX[- ]?\d+)',
    caseSensitive: false,
  ).firstMatch(source);
  if (match != null) {
    return match.group(0)!.toUpperCase().replaceAll(' ', '');
  }
  return '';
}

class _DraftCenterMarker extends StatelessWidget {
  const _DraftCenterMarker();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: SupervisorPalette.primary,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.96)),
          boxShadow: [
            BoxShadow(
              color: SupervisorPalette.primary.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.place_rounded, size: 15, color: Colors.white),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Center',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoundaryPointMarker extends StatelessWidget {
  const _BoundaryPointMarker();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: SupervisorPalette.primaryDark,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorModeChip extends StatelessWidget {
  const _EditorModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(999),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: selected
                  ? SupervisorPalette.primary.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? SupervisorPalette.primary.withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.88),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? SupervisorPalette.primaryDark
                      : SupervisorPalette.textMuted,
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: selected
                          ? SupervisorPalette.textPrimary
                          : SupervisorPalette.textMuted,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorActionChip extends StatelessWidget {
  const _EditorActionChip({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.34),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: SupervisorPalette.primary),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorStatChip extends StatelessWidget {
  const _EditorStatChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: SupervisorPalette.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 11.6,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MapEmptyState extends StatelessWidget {
  const _MapEmptyState({required this.message, required this.height});

  final String message;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
      ),
      padding: const EdgeInsets.all(18),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 12.4,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}

class _MapTileErrorBadge extends StatelessWidget {
  const _MapTileErrorBadge({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 230),
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.96)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              size: 16,
              color: SupervisorPalette.primaryDark,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                'Base map unavailable',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textPrimary,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'Retry base map',
              child: InkWell(
                onTap: onRetry,
                borderRadius: BorderRadius.circular(10),
                child: const SizedBox(
                  width: 28,
                  height: 28,
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 16,
                    color: SupervisorPalette.primary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapZoomControls extends StatelessWidget {
  const _MapZoomControls({required this.controller, required this.viewport});

  final MapController controller;
  final _MapViewport viewport;

  void _zoomBy(double delta) {
    final camera = controller.camera;
    final nextZoom = (camera.zoom + delta).clamp(
      _mapMinimumZoom,
      _mapMaximumZoom,
    );
    controller.move(camera.center, nextZoom);
  }

  void _fitViewport() {
    controller.move(viewport.center, viewport.zoom);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MapZoomButton(
          icon: Icons.center_focus_strong_rounded,
          tooltip: 'Fit units',
          onTap: _fitViewport,
        ),
        const SizedBox(height: 8),
        _MapZoomButton(
          icon: Icons.add,
          tooltip: 'Zoom in',
          onTap: () => _zoomBy(1),
        ),
        const SizedBox(height: 8),
        _MapZoomButton(
          icon: Icons.remove,
          tooltip: 'Zoom out',
          onTap: () => _zoomBy(-1),
        ),
      ],
    );
  }
}

class _MapZoomButton extends StatelessWidget {
  const _MapZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.95)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, size: 18, color: SupervisorPalette.primaryDark),
          ),
        ),
      ),
    );
  }
}
