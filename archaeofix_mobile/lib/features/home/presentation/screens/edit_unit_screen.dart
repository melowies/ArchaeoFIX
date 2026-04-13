import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../shared/models/unit_geometry.dart';
import '../../../../shared/widgets/unit_map.dart';
import '../../data/models/supervisor_models.dart';
import '../widgets/supervisor_ui.dart';

class UnitEditDraft {
  const UnitEditDraft({
    required this.unitCode,
    required this.sector,
    required this.trench,
    required this.layer,
    required this.contextCode,
    required this.qrValue,
    required this.title,
    required this.description,
    required this.geometry,
  });

  final String unitCode;
  final String sector;
  final String trench;
  final String layer;
  final String contextCode;
  final String qrValue;
  final String title;
  final String description;
  final UnitGeometry geometry;
}

class EditUnitPage extends StatefulWidget {
  const EditUnitPage({
    super.key,
    required this.unit,
    this.referenceUnits = const <UnitSummaryItem>[],
  });

  final UnitDetailRecord unit;
  final List<UnitSummaryItem> referenceUnits;

  @override
  State<EditUnitPage> createState() => _EditUnitPageState();
}

class _EditUnitPageState extends State<EditUnitPage> {
  late final TextEditingController _codeController = TextEditingController(
    text: widget.unit.unitCode,
  );
  late final TextEditingController _sectorController = TextEditingController(
    text: widget.unit.sector,
  );
  late final TextEditingController _trenchController = TextEditingController(
    text: widget.unit.trench,
  );
  late final TextEditingController _layerController = TextEditingController(
    text: widget.unit.layer,
  );
  late final TextEditingController _contextCodeController =
      TextEditingController(text: widget.unit.contextCode);
  late final TextEditingController _qrValueController = TextEditingController(
    text: widget.unit.qrValue,
  );
  late final TextEditingController _titleController = TextEditingController(
    text: widget.unit.title,
  );
  late final TextEditingController _descriptionController =
      TextEditingController(text: widget.unit.description);
  MapCoordinate? _selectedCenter;
  List<MapCoordinate> _boundaryPoints = const <MapCoordinate>[];
  String? _mapError;

  UnitGeometry get _geometry =>
      UnitGeometry(center: _selectedCenter, boundaryPoints: _boundaryPoints);

  List<UnitMapItem> get _mappedReferenceUnits => widget.referenceUnits
      .where(
        (unit) =>
            unit.id != widget.unit.id &&
            unit.hasMapGeometry &&
            unit.status.toLowerCase() == 'active',
      )
      .map(
        (unit) => UnitMapItem(
          id: '${unit.id}',
          code: unit.unitCode,
          title: unit.title,
          geometry: unit.geometry,
          contextCode: unit.contextCode,
          statusLabel: unit.statusLabel,
          note: unit.description,
        ),
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _selectedCenter = widget.unit.geometry.center;
    _boundaryPoints = widget.unit.geometry.boundaryPoints;
  }

  @override
  void dispose() {
    _codeController.dispose();
    _sectorController.dispose();
    _trenchController.dispose();
    _layerController.dispose();
    _contextCodeController.dispose();
    _qrValueController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  bool get _canSave =>
      _codeController.text.trim().isNotEmpty &&
      _sectorController.text.trim().isNotEmpty &&
      _trenchController.text.trim().isNotEmpty &&
      _layerController.text.trim().isNotEmpty &&
      _contextCodeController.text.trim().isNotEmpty &&
      _qrValueController.text.trim().isNotEmpty &&
      _titleController.text.trim().isNotEmpty;

  String? _validateMap() {
    if (_selectedCenter == null) {
      return 'Tap the map to place the unit center.';
    }
    if (_boundaryPoints.isNotEmpty && _boundaryPoints.length < 3) {
      return 'Add at least three boundary points to form a polygon.';
    }
    return null;
  }

  void _save() {
    if (!_canSave) {
      return;
    }

    final mapError = _validateMap();
    if (mapError != null) {
      setState(() => _mapError = mapError);
      return;
    }

    Navigator.of(context).pop(
      UnitEditDraft(
        unitCode: _codeController.text.trim(),
        sector: _sectorController.text.trim(),
        trench: _trenchController.text.trim(),
        layer: _layerController.text.trim(),
        contextCode: _contextCodeController.text.trim(),
        qrValue: _qrValueController.text.trim(),
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        geometry: _geometry,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SupervisorPalette.background,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            const Positioned.fill(child: SupervisorBackdrop()),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 390;
                final horizontalPadding = constraints.maxWidth < 360
                    ? 18.0
                    : constraints.maxWidth < 430
                    ? 22.0
                    : 28.0;

                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    compact ? 14 : 18,
                    horizontalPadding,
                    30 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SupervisorHeaderBar(
                            title: 'Edit Unit',
                            onBackPressed: () => Navigator.of(context).pop(),
                          ),
                          SizedBox(height: compact ? 16 : 18),
                          Text(
                            'Update the live excavation unit record.',
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textMuted,
                              fontSize: compact ? 12.3 : 12.8,
                              fontWeight: FontWeight.w500,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 14),
                          SupervisorSurfaceCard(
                            child: Column(
                              children: [
                                _InputField(
                                  label: 'Unit Code',
                                  controller: _codeController,
                                  icon: Icons.qr_code_rounded,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 14),
                                _InputField(
                                  label: 'Sector',
                                  controller: _sectorController,
                                  icon: Icons.place_outlined,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 14),
                                _InputField(
                                  label: 'Trench',
                                  controller: _trenchController,
                                  icon: Icons.grid_3x3_rounded,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 14),
                                _InputField(
                                  label: 'Layer',
                                  controller: _layerController,
                                  icon: Icons.layers_outlined,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 14),
                                _InputField(
                                  label: 'Context Code',
                                  controller: _contextCodeController,
                                  icon: Icons.pin_outlined,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 14),
                                _InputField(
                                  label: 'QR Value',
                                  controller: _qrValueController,
                                  icon: Icons.qr_code_2_rounded,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 14),
                                _InputField(
                                  label: 'Unit Title',
                                  controller: _titleController,
                                  icon: Icons.title_rounded,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 14),
                                _InputField(
                                  label: 'Description',
                                  controller: _descriptionController,
                                  icon: Icons.description_outlined,
                                  maxLines: 4,
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  'Map Placement',
                                  style: GoogleFonts.poppins(
                                    color: SupervisorPalette.textMuted,
                                    fontSize: 11.2,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.6,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                UnitGeometryEditor(
                                  center: _selectedCenter,
                                  boundaryPoints: _boundaryPoints,
                                  nearbyUnits: _mappedReferenceUnits,
                                  onCenterSelected: (coordinate) {
                                    setState(
                                      () {
                                        _selectedCenter = coordinate;
                                        _mapError = null;
                                      },
                                    );
                                  },
                                  onBoundaryPointAdded: (coordinate) {
                                    setState(() {
                                      _boundaryPoints = [
                                        ..._boundaryPoints,
                                        coordinate,
                                      ];
                                      _mapError = null;
                                    });
                                  },
                                  onUndoBoundaryPoint: () {
                                    if (_boundaryPoints.isEmpty) {
                                      return;
                                    }
                                    setState(() {
                                      _boundaryPoints = _boundaryPoints.sublist(
                                        0,
                                        _boundaryPoints.length - 1,
                                      );
                                      _mapError = null;
                                    });
                                  },
                                  onClearBoundary: () {
                                    if (_boundaryPoints.isEmpty) {
                                      return;
                                    }
                                    setState(
                                      () {
                                        _boundaryPoints =
                                            const <MapCoordinate>[];
                                        _mapError = null;
                                      },
                                    );
                                  },
                                  onClearCenter: () {
                                    setState(() {
                                      _selectedCenter = null;
                                      _boundaryPoints = const <MapCoordinate>[];
                                      _mapError = null;
                                    });
                                  },
                                ),
                                if (_mapError != null) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    _mapError!,
                                    style: GoogleFonts.poppins(
                                      color: SupervisorPalette.primaryDark,
                                      fontSize: 12.1,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          SupervisorPrimaryButton(
                            label: 'Save Unit Changes',
                            icon: Icons.save_outlined,
                            onPressed: _canSave ? _save : null,
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: SupervisorTextButton(
                              label: 'Cancel',
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _InputField extends StatelessWidget {
  const _InputField({
    required this.label,
    required this.controller,
    required this.icon,
    required this.onChanged,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final ValueChanged<String> onChanged;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.4,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          maxLines: maxLines,
          onChanged: onChanged,
          cursorColor: SupervisorPalette.primary,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.8,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.34),
            prefixIcon: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              child: Container(
                decoration: BoxDecoration(
                  color: SupervisorPalette.border.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 18, color: SupervisorPalette.primary),
              ),
            ),
            prefixIconConstraints: const BoxConstraints.tightFor(
              width: 58,
              height: 52,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
