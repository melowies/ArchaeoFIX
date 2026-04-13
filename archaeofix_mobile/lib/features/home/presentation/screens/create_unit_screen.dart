import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../shared/models/unit_geometry.dart';
import '../../../../shared/widgets/unit_map.dart';
import '../../../../core/utils/error_parser.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class CreateUnitPage extends StatefulWidget {
  const CreateUnitPage({
    super.key,
    required this.site,
    required this.teams,
    required this.existingUnits,
  });

  final SupervisorSite site;
  final List<UnitTeamOption> teams;
  final List<UnitSummaryItem> existingUnits;

  @override
  State<CreateUnitPage> createState() => _CreateUnitPageState();
}

class _CreateUnitPageState extends State<CreateUnitPage> {
  final _formKey = GlobalKey<FormState>();
  final _unitCodeController = TextEditingController();
  final _titleController = TextEditingController();
  final _sectorController = TextEditingController();
  final _trenchController = TextEditingController();
  final _layerController = TextEditingController();
  final _contextCodeController = TextEditingController();
  final _descriptionController = TextEditingController();

  late final int? _initialTeamId = widget.teams.isNotEmpty
      ? widget.teams.first.id
      : null;
  int? _selectedTeamId;
  String _selectedStatus = 'ACTIVE';
  MapCoordinate? _selectedCenter;
  List<MapCoordinate> _boundaryPoints = const <MapCoordinate>[];
  bool _isSubmitting = false;
  bool _allowPop = false;
  String? _submissionError;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _selectedTeamId = _initialTeamId;
  }

  @override
  void dispose() {
    _unitCodeController.dispose();
    _titleController.dispose();
    _sectorController.dispose();
    _trenchController.dispose();
    _layerController.dispose();
    _contextCodeController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      _unitCodeController.text.trim().isNotEmpty ||
      _titleController.text.trim().isNotEmpty ||
      _sectorController.text.trim().isNotEmpty ||
      _trenchController.text.trim().isNotEmpty ||
      _layerController.text.trim().isNotEmpty ||
      _contextCodeController.text.trim().isNotEmpty ||
      _descriptionController.text.trim().isNotEmpty ||
      _selectedTeamId != _initialTeamId ||
      _selectedStatus != 'ACTIVE' ||
      _selectedCenter != null ||
      _boundaryPoints.isNotEmpty;

  bool get _canSubmit => !_isSubmitting && widget.teams.isNotEmpty;

  UnitGeometry get _geometry =>
      UnitGeometry(center: _selectedCenter, boundaryPoints: _boundaryPoints);

  List<UnitMapItem> get _mappedReferenceUnits => widget.existingUnits
      .where(
        (unit) =>
            unit.hasMapGeometry && unit.status.toLowerCase() == 'active',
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

  Future<void> _handleBackNavigation() async {
    if (_isSubmitting) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Please wait while the unit is being created.'),
          ),
        );
      return;
    }

    if (!_isDirty) {
      _close();
      return;
    }

    final shouldDiscard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFFF7EFE6),
        title: Text(
          'Discard Changes?',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Your new unit details have not been saved yet.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Keep Editing',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Discard',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.primaryDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (shouldDiscard == true && mounted) {
      _close();
    }
  }

  void _close([UnitSummaryItem? result]) {
    setState(() => _allowPop = true);
    Navigator.of(context).pop(result);
  }

  String? _requiredTextError(String value, String fieldKey, String message) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return message;
    }
    return _fieldErrors[fieldKey];
  }

  void _clearFieldError(String fieldKey) {
    if (!_fieldErrors.containsKey(fieldKey) && _submissionError == null) {
      return;
    }

    final nextErrors = Map<String, String>.from(_fieldErrors)..remove(fieldKey);
    setState(() {
      _fieldErrors = nextErrors;
      _submissionError = nextErrors.isEmpty ? null : _submissionError;
    });
  }

  void _setCenter(MapCoordinate coordinate) {
    setState(() {
      _selectedCenter = coordinate;
      _fieldErrors = Map<String, String>.from(_fieldErrors)
        ..remove('center_latitude')
        ..remove('center_longitude')
        ..remove('map_center');
      if (_fieldErrors.isEmpty) {
        _submissionError = null;
      }
    });
  }

  void _addBoundaryPoint(MapCoordinate coordinate) {
    setState(() {
      _boundaryPoints = [..._boundaryPoints, coordinate];
      _fieldErrors = Map<String, String>.from(_fieldErrors)
        ..remove('boundary_points');
      if (_fieldErrors.isEmpty) {
        _submissionError = null;
      }
    });
  }

  void _undoBoundaryPoint() {
    if (_boundaryPoints.isEmpty) {
      return;
    }
    setState(() {
      _boundaryPoints = _boundaryPoints.sublist(0, _boundaryPoints.length - 1);
    });
  }

  void _clearBoundary() {
    if (_boundaryPoints.isEmpty) {
      return;
    }
    setState(() {
      _boundaryPoints = const <MapCoordinate>[];
      _fieldErrors = Map<String, String>.from(_fieldErrors)
        ..remove('boundary_points');
      if (_fieldErrors.isEmpty) {
        _submissionError = null;
      }
    });
  }

  void _clearCenter() {
    if (_selectedCenter == null && _boundaryPoints.isEmpty) {
      return;
    }
    setState(() {
      _selectedCenter = null;
      _boundaryPoints = const <MapCoordinate>[];
      _fieldErrors = Map<String, String>.from(_fieldErrors)
        ..remove('center_latitude')
        ..remove('center_longitude')
        ..remove('boundary_points')
        ..remove('map_center');
      if (_fieldErrors.isEmpty) {
        _submissionError = null;
      }
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _submissionError = null;
      _fieldErrors = const {};
    });

    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }

    final teamId = _selectedTeamId;
    if (teamId == null) {
      setState(() {
        _fieldErrors = const {
          'team_id': 'Choose the team that owns this unit.',
        };
      });
      form.validate();
      return;
    }

    if (_selectedCenter == null) {
      setState(() {
        _fieldErrors = Map<String, String>.from(_fieldErrors)
          ..['map_center'] = 'Tap the map to place the unit center.';
      });
      return;
    }
    if (_boundaryPoints.isNotEmpty && _boundaryPoints.length < 3) {
      setState(() {
        _fieldErrors = Map<String, String>.from(_fieldErrors)
          ..['boundary_points'] =
              'Add at least three boundary points to form a polygon.';
      });
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final createdUnit = await context.read<SupervisorRepository>().createUnit(
        unitCode: _unitCodeController.text.trim(),
        title: _titleController.text.trim(),
        teamId: teamId,
        sector: _sectorController.text.trim(),
        trench: _trenchController.text.trim(),
        layer: _layerController.text.trim(),
        contextCode: _contextCodeController.text.trim(),
        geometry: _geometry,
        description: _descriptionController.text.trim(),
        status: _selectedStatus,
      );

      if (!mounted) {
        return;
      }

      _close(createdUnit);
    } catch (error) {
      if (!mounted) {
        return;
      }

      final fieldErrors = _extractFieldErrors(error);
      setState(() {
        _fieldErrors = fieldErrors;
        _submissionError = ApiErrorParser.fromException(
          error,
          fallbackMessage: 'Could not create the unit right now.',
        );
      });
      _formKey.currentState?.validate();
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Map<String, String> _extractFieldErrors(Object error) {
    if (error is! DioException) {
      return const {};
    }

    final data = error.response?.data;
    if (data is! Map<String, dynamic>) {
      return const {};
    }

    final fieldErrors = <String, String>{};
    for (final entry in data.entries) {
      final key = entry.key;
      if (key == 'detail' || key == 'non_field_errors') {
        continue;
      }

      final message = _firstErrorMessage(entry.value);
      if (message != null && message.isNotEmpty) {
        fieldErrors[key] = message;
      }
    }
    return fieldErrors;
  }

  String? _firstErrorMessage(dynamic value) {
    if (value is List && value.isNotEmpty) {
      return value.first.toString();
    }
    if (value is String && value.isNotEmpty) {
      return value;
    }
    return null;
  }

  String? get _mapErrorMessage =>
      _fieldErrors['map_center'] ??
      _fieldErrors['boundary_points'] ??
      _fieldErrors['center_latitude'] ??
      _fieldErrors['center_longitude'];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop || (!_isDirty && !_isSubmitting),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          unawaited(_handleBackNavigation());
        }
      },
      child: Scaffold(
        backgroundColor: SupervisorPalette.background,
        body: SafeArea(
          bottom: false,
          child: Stack(
            fit: StackFit.expand,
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
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      compact ? 12 : 16,
                      horizontalPadding,
                      24 + MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SupervisorHeaderBar(
                              title: 'Create Unit',
                              onBackPressed: _handleBackNavigation,
                            ),
                            SizedBox(height: compact ? 18 : 20),
                            Text(
                              'Create a new excavation unit for the current supervisor site.',
                              style: GoogleFonts.poppins(
                                color: SupervisorPalette.textMuted,
                                fontSize: compact ? 12.3 : 12.8,
                                fontWeight: FontWeight.w500,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),
                            SupervisorSurfaceCard(
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _SiteScopeCard(site: widget.site),
                                    const SizedBox(height: 16),
                                    _FormSectionTitle(title: 'Unit Basics'),
                                    const SizedBox(height: 12),
                                    _UnitTextField(
                                      label: 'Unit Code',
                                      hintText: 'A1-CTX101',
                                      icon: Icons.qr_code_rounded,
                                      controller: _unitCodeController,
                                      autofocus: true,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) =>
                                          _clearFieldError('unit_code'),
                                      validator: (value) => _requiredTextError(
                                        value ?? '',
                                        'unit_code',
                                        'Enter a unit code.',
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _UnitTextField(
                                      label: 'Unit Title',
                                      hintText: 'North Trench Recording',
                                      icon: Icons.title_rounded,
                                      controller: _titleController,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) =>
                                          _clearFieldError('title'),
                                      validator: (value) => _requiredTextError(
                                        value ?? '',
                                        'title',
                                        'Enter a unit title.',
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _UnitDropdownField<int>(
                                      label: 'Owning Team',
                                      value: _selectedTeamId,
                                      hintText: 'Select a site team',
                                      icon: Icons.groups_rounded,
                                      items: widget.teams
                                          .map(
                                            (team) => DropdownMenuItem<int>(
                                              value: team.id,
                                              child: Text(
                                                team.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          )
                                          .toList(growable: false),
                                      onChanged: widget.teams.isEmpty
                                          ? null
                                          : (value) {
                                              setState(() {
                                                _selectedTeamId = value;
                                              });
                                              _clearFieldError('team_id');
                                            },
                                      validator: (value) {
                                        if (widget.teams.isEmpty) {
                                          return 'Create or activate a team before adding units.';
                                        }
                                        if (value == null) {
                                          return 'Choose the team that owns this unit.';
                                        }
                                        return _fieldErrors['team_id'];
                                      },
                                    ),
                                    if (widget.teams.isEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'No active teams are available for this site yet.',
                                        style: GoogleFonts.poppins(
                                          color: SupervisorPalette.primaryDark,
                                          fontSize: 12.2,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 14),
                                    _UnitDropdownField<String>(
                                      label: 'Status',
                                      value: _selectedStatus,
                                      icon: Icons.flag_outlined,
                                      items: const [
                                        DropdownMenuItem(
                                          value: 'ACTIVE',
                                          child: Text(
                                            'Active',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        DropdownMenuItem(
                                          value: 'IN_REVIEW',
                                          child: Text(
                                            'In Review',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        DropdownMenuItem(
                                          value: 'ARCHIVED',
                                          child: Text(
                                            'Archived',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                      onChanged: (value) {
                                        if (value == null) {
                                          return;
                                        }
                                        setState(() => _selectedStatus = value);
                                        _clearFieldError('status');
                                      },
                                      validator: (value) =>
                                          _fieldErrors['status'],
                                    ),
                                    const SizedBox(height: 18),
                                    _FormSectionTitle(
                                      title: 'Location Context',
                                    ),
                                    const SizedBox(height: 12),
                                    _UnitTextField(
                                      label: 'Area / Sector',
                                      hintText: 'North Area',
                                      icon: Icons.map_outlined,
                                      controller: _sectorController,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) =>
                                          _clearFieldError('sector'),
                                      validator: (value) => _requiredTextError(
                                        value ?? '',
                                        'sector',
                                        'Enter an area or sector.',
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _UnitTextField(
                                      label: 'Trench',
                                      hintText: 'A1',
                                      icon: Icons.grid_3x3_rounded,
                                      controller: _trenchController,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) =>
                                          _clearFieldError('trench'),
                                      validator: (value) => _requiredTextError(
                                        value ?? '',
                                        'trench',
                                        'Enter a trench label.',
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _UnitTextField(
                                      label: 'Layer',
                                      hintText: 'L2',
                                      icon: Icons.layers_outlined,
                                      controller: _layerController,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) =>
                                          _clearFieldError('layer'),
                                      validator: (value) => _requiredTextError(
                                        value ?? '',
                                        'layer',
                                        'Enter a layer label.',
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _UnitTextField(
                                      label: 'Context / Locus',
                                      hintText: 'CTX-202',
                                      icon: Icons.pin_outlined,
                                      controller: _contextCodeController,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) =>
                                          _clearFieldError('context_code'),
                                      validator: (value) => _requiredTextError(
                                        value ?? '',
                                        'context_code',
                                        'Enter a context or locus code.',
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    _FormSectionTitle(title: 'Map Placement'),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Place the unit center on the map, then optionally outline the excavation boundary with polygon points.',
                                      style: GoogleFonts.poppins(
                                        color: SupervisorPalette.textMuted,
                                        fontSize: 12.2,
                                        fontWeight: FontWeight.w500,
                                        height: 1.45,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    UnitGeometryEditor(
                                      center: _selectedCenter,
                                      boundaryPoints: _boundaryPoints,
                                      nearbyUnits: _mappedReferenceUnits,
                                      onCenterSelected: _setCenter,
                                      onBoundaryPointAdded: _addBoundaryPoint,
                                      onUndoBoundaryPoint: _undoBoundaryPoint,
                                      onClearBoundary: _clearBoundary,
                                      onClearCenter: _clearCenter,
                                    ),
                                    if (_mapErrorMessage != null) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        _mapErrorMessage!,
                                        style: GoogleFonts.poppins(
                                          color: SupervisorPalette.primaryDark,
                                          fontSize: 12.1,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                    if (_submissionError != null) ...[
                                      const SizedBox(height: 12),
                                      Text(
                                        _submissionError!,
                                        style: GoogleFonts.poppins(
                                          color: SupervisorPalette.primaryDark,
                                          fontSize: 12.3,
                                          fontWeight: FontWeight.w600,
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 18),
                                    _FormSectionTitle(
                                      title: 'Operational Note',
                                    ),
                                    const SizedBox(height: 12),
                                    _UnitTextField(
                                      label: 'Short Description',
                                      hintText:
                                          'Optional note for trench coverage or daily operations',
                                      icon: Icons.description_outlined,
                                      controller: _descriptionController,
                                      maxLines: 4,
                                      textInputAction: TextInputAction.newline,
                                      onChanged: (_) =>
                                          _clearFieldError('description'),
                                      validator: (value) =>
                                          _fieldErrors['description'],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            SupervisorPrimaryButton(
                              label: _isSubmitting
                                  ? 'Creating Unit...'
                                  : 'Create Unit',
                              icon: Icons.add_box_outlined,
                              onPressed: _canSubmit ? _submit : null,
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: SupervisorTextButton(
                                label: 'Cancel',
                                onPressed: _handleBackNavigation,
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
      ),
    );
  }
}

class _FormSectionTitle extends StatelessWidget {
  const _FormSectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textMuted,
        fontSize: 11.2,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.8,
      ),
    );
  }
}

class _SiteScopeCard extends StatelessWidget {
  const _SiteScopeCard({required this.site});

  final SupervisorSite site;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.86)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FormIconBadge(icon: Icons.architecture_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current Site',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  site.name,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 14.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${site.siteCode} • ${site.statusLabel}',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitTextField extends StatelessWidget {
  const _UnitTextField({
    required this.label,
    required this.hintText,
    required this.icon,
    required this.controller,
    required this.onChanged,
    this.validator,
    this.autofocus = false,
    this.maxLines = 1,
    this.textInputAction,
  });

  final String label;
  final String hintText;
  final IconData icon;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String? Function(String?)? validator;
  final bool autofocus;
  final int maxLines;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          autofocus: autofocus,
          maxLines: maxLines,
          textInputAction: textInputAction,
          onChanged: onChanged,
          cursorColor: SupervisorPalette.primary,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.8,
            fontWeight: FontWeight.w600,
          ),
          decoration: _fieldDecoration(hintText: hintText, icon: icon),
          validator: validator,
        ),
      ],
    );
  }
}

class _UnitDropdownField<T> extends StatelessWidget {
  const _UnitDropdownField({
    required this.label,
    required this.value,
    required this.icon,
    required this.items,
    required this.onChanged,
    this.validator,
    this.hintText,
  });

  final String label;
  final T? value;
  final IconData icon;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? Function(T?)? validator;
  final String? hintText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<T>(
          initialValue: value,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
          validator: validator,
          hint: hintText == null
              ? null
              : Text(
                  hintText!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted.withValues(alpha: 0.7),
                    fontSize: 13.6,
                    fontWeight: FontWeight.w500,
                  ),
                ),
          decoration: _fieldDecoration(icon: icon),
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.8,
            fontWeight: FontWeight.w600,
          ),
          iconEnabledColor: SupervisorPalette.primary,
          dropdownColor: const Color(0xFFF8F1E8),
        ),
      ],
    );
  }
}

class _FormIconBadge extends StatelessWidget {
  const _FormIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: SupervisorPalette.border.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: SupervisorPalette.primary),
    );
  }
}

InputDecoration _fieldDecoration({required IconData icon, String? hintText}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: GoogleFonts.poppins(
      color: SupervisorPalette.textMuted.withValues(alpha: 0.66),
      fontSize: 13.6,
      fontWeight: FontWeight.w500,
    ),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.34),
    prefixIcon: Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      child: _FormIconBadge(icon: icon),
    ),
    prefixIconConstraints: const BoxConstraints.tightFor(width: 58, height: 52),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.88)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: const BorderSide(
        color: SupervisorPalette.primary,
        width: 1.3,
      ),
    ),
    errorMaxLines: 2,
  );
}
