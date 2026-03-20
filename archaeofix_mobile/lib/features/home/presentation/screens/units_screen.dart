import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../../providers/supervisor_refresh_notifier.dart';
import '../widgets/supervisor_ui.dart';
import 'unit_detail_screen.dart';

class UnitsPage extends StatefulWidget {
  const UnitsPage({super.key});

  @override
  State<UnitsPage> createState() => _UnitsPageState();
}

class _UnitsPageState extends State<UnitsPage> with WidgetsBindingObserver {
  late Future<UnitDirectoryData> _future;
  final _searchController = TextEditingController();
  String _query = '';
  _UnitFilter _selectedFilter = _UnitFilter.all;
  SupervisorRefreshNotifier? _refreshNotifier;
  int _unitsRevision = 0;
  int _siteContextRevision = 0;

  static const _navItems = <SupervisorBottomNavItemData>[
    SupervisorBottomNavItemData(label: 'Home', icon: Icons.home_rounded),
    SupervisorBottomNavItemData(label: 'Team', icon: Icons.groups_rounded),
    SupervisorBottomNavItemData(label: 'Units', icon: Icons.grid_view_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = context.read<SupervisorRefreshNotifier>();
    if (identical(_refreshNotifier, notifier)) {
      return;
    }

    _refreshNotifier?.removeListener(_handleRefreshRevisionChanged);
    _refreshNotifier = notifier;
    _unitsRevision = notifier.unitsRevision;
    _siteContextRevision = notifier.siteContextRevision;
    notifier.addListener(_handleRefreshRevisionChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshNotifier?.removeListener(_handleRefreshRevisionChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_refresh(errorMessage: 'Could not reload units right now.'));
    }
  }

  void _handleRefreshRevisionChanged() {
    final notifier = _refreshNotifier;
    if (!mounted ||
        notifier == null ||
        (notifier.unitsRevision == _unitsRevision &&
            notifier.siteContextRevision == _siteContextRevision)) {
      return;
    }

    _unitsRevision = notifier.unitsRevision;
    _siteContextRevision = notifier.siteContextRevision;
    unawaited(
      _refresh(errorMessage: 'Could not reload the latest unit updates.'),
    );
  }

  Future<UnitDirectoryData> _load() {
    return context.read<SupervisorRepository>().fetchUnits();
  }

  Future<void> _refresh({
    String? errorMessage = 'Could not reload units right now.',
  }) async {
    try {
      final data = await _load();
      if (!mounted) {
        return;
      }
      setState(() => _future = Future<UnitDirectoryData>.value(data));
    } catch (_) {
      if (errorMessage != null && errorMessage.isNotEmpty) {
        _showRefreshError(errorMessage);
      }
    }
  }

  Future<void> _applyUnitUpdate(UnitDetailRecord updatedUnit) async {
    final current = await _future;
    if (!mounted) {
      return;
    }

    final updatedUnits = current.units
        .map(
          (unit) => unit.id == updatedUnit.id
              ? UnitSummaryItem(
                  id: updatedUnit.id,
                  unitCode: updatedUnit.unitCode,
                  title: updatedUnit.title,
                  description: updatedUnit.description,
                  status: updatedUnit.status,
                  statusLabel: updatedUnit.statusLabel,
                  teamName: updatedUnit.teamName,
                  fragmentCount: updatedUnit.fragmentCount,
                  assignedMemberCount: updatedUnit.assignedMemberCount,
                  sector: updatedUnit.sector,
                  trench: updatedUnit.trench,
                  layer: updatedUnit.layer,
                  contextCode: updatedUnit.contextCode,
                  locationLabel: '',
                )
              : unit,
        )
        .toList(growable: false);

    setState(() {
      _future = Future<UnitDirectoryData>.value(
        UnitDirectoryData(
          site: current.site,
          summary: _buildSummary(updatedUnits),
          units: updatedUnits,
        ),
      );
    });
  }

  void _showRefreshError(String message) {
    if (!mounted) {
      return;
    }

    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  UnitSummaryCounts _buildSummary(List<UnitSummaryItem> units) {
    final active = units
        .where((unit) => unit.status.toLowerCase() == 'active')
        .length;
    final inReview = units
        .where((unit) => unit.status.toLowerCase() == 'in_review')
        .length;
    final archived = units
        .where((unit) => unit.status.toLowerCase() == 'archived')
        .length;
    final assigned = units.where((unit) => unit.assignedMemberCount > 0).length;

    return UnitSummaryCounts(
      total: units.length,
      active: active,
      inReview: inReview,
      archived: archived,
      assigned: assigned,
    );
  }

  Future<void> _openUnitDetail(UnitSummaryItem unit) async {
    final updatedUnit = await Navigator.of(context).push<UnitDetailRecord>(
      MaterialPageRoute(builder: (context) => UnitDetailPage(unitId: unit.id)),
    );

    if (mounted) {
      if (updatedUnit != null) {
        try {
          await _applyUnitUpdate(updatedUnit);
        } catch (_) {
          _showRefreshError(
            'The unit was updated, but the list could not refresh locally.',
          );
        }
        unawaited(_refresh(errorMessage: null));
      } else {
        await _refresh(errorMessage: 'Could not reload units right now.');
      }
    }
  }

  void _handleBottomNavSelection(int index) {
    switch (index) {
      case 0:
        context.go(AppRoutes.supervisorDashboard);
        return;
      case 1:
        context.go(AppRoutes.team);
        return;
      case 2:
        return;
    }
  }

  List<UnitSummaryItem> _filteredUnits(List<UnitSummaryItem> units) {
    final normalizedQuery = _query.trim().toLowerCase();

    return units
        .where((unit) {
          final matchesFilter = switch (_selectedFilter) {
            _UnitFilter.all => true,
            _UnitFilter.active => unit.status.toLowerCase() == 'active',
            _UnitFilter.inReview => unit.status.toLowerCase() == 'in_review',
            _UnitFilter.archived => unit.status.toLowerCase() == 'archived',
          };

          if (!matchesFilter) {
            return false;
          }

          if (normalizedQuery.isEmpty) {
            return true;
          }

          return unit.unitCode.toLowerCase().contains(normalizedQuery) ||
              unit.title.toLowerCase().contains(normalizedQuery) ||
              unit.locationLabel.toLowerCase().contains(normalizedQuery);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SupervisorPalette.background,
      extendBody: true,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: SupervisorBottomNav(
          items: _navItems,
          activeIndex: 2,
          onSelected: _handleBottomNavSelection,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            const Positioned.fill(child: SupervisorBackdrop()),
            FutureBuilder<UnitDirectoryData>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: SupervisorAsyncLoading(
                      label: 'Loading excavation units...',
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message: snapshot.error.toString(),
                      onRetry: _refresh,
                    ),
                  );
                }

                final data = snapshot.data;
                if (data == null) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message: 'No unit data was returned by the server.',
                      onRetry: _refresh,
                    ),
                  );
                }

                final filteredUnits = _filteredUnits(data.units);

                return RefreshIndicator(
                  color: SupervisorPalette.primary,
                  onRefresh: _refresh,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 390;
                      final horizontalPadding = constraints.maxWidth < 360
                          ? 18.0
                          : constraints.maxWidth < 430
                          ? 22.0
                          : 28.0;

                      return SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          compact ? 14 : 18,
                          horizontalPadding,
                          compact ? 108 : 116,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SupervisorHeaderBar(title: 'Units'),
                                SizedBox(height: compact ? 14 : 16),
                                Text(
                                  'Browse excavation units and continue live site operations.',
                                  style: GoogleFonts.poppins(
                                    color: SupervisorPalette.textMuted,
                                    fontSize: compact ? 12.3 : 12.8,
                                    fontWeight: FontWeight.w500,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Center(child: _SummaryCard(data: data)),
                                const SizedBox(height: 12),
                                _SearchField(
                                  controller: _searchController,
                                  onChanged: (value) {
                                    setState(() => _query = value);
                                  },
                                  onClear: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                                const SizedBox(height: 12),
                                _FilterBar(
                                  selectedFilter: _selectedFilter,
                                  onSelected: (filter) {
                                    setState(() => _selectedFilter = filter);
                                  },
                                ),
                                const SizedBox(height: 12),
                                if (data.units.isEmpty)
                                  const SupervisorEmptyState(
                                    title: 'No excavation units available',
                                    message:
                                        'Units will appear here once they are created on the backend.',
                                  )
                                else if (filteredUnits.isEmpty)
                                  const SupervisorEmptyState(
                                    title: 'No units match the current filters',
                                    message:
                                        'Adjust the search or status filters to see more results.',
                                    icon: Icons.search_off_rounded,
                                  )
                                else
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: filteredUnits.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (context, index) {
                                      final unit = filteredUnits[index];
                                      return _UnitCard(
                                        unit: unit,
                                        onTap: () => _openUnitDetail(unit),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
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

enum _UnitFilter { all, active, inReview, archived }

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data});

  final UnitDirectoryData data;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.site.name,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SupervisorStatusChip(
                status: data.site.status,
                label: data.site.statusLabel,
              ),
              _MiniStat(label: 'Total', value: '${data.summary.total}'),
              _MiniStat(label: 'Active', value: '${data.summary.active}'),
              _MiniStat(label: 'In Review', value: '${data.summary.inReview}'),
              _MiniStat(label: 'Assigned', value: '${data.summary.assigned}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
      ),
      child: Text(
        '$label: $value',
        style: GoogleFonts.poppins(
          color: SupervisorPalette.textPrimary,
          fontSize: 11.8,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(
        children: [
          Container(
            height: 40,
            width: 40,
            decoration: BoxDecoration(
              color: SupervisorPalette.border.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.search_rounded,
              size: 20,
              color: SupervisorPalette.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              cursorColor: SupervisorPalette.primary,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textPrimary,
                fontSize: 13.8,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'Search by code, title, or location',
                hintStyle: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted.withValues(alpha: 0.78),
                  fontSize: 13.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onClear,
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: SupervisorPalette.textMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.selectedFilter, required this.onSelected});

  final _UnitFilter selectedFilter;
  final ValueChanged<_UnitFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in _UnitFilter.values) ...[
            _FilterChip(
              label: _labelFor(filter),
              selected: selectedFilter == filter,
              onTap: () => onSelected(filter),
            ),
            if (filter != _UnitFilter.values.last) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  String _labelFor(_UnitFilter filter) => switch (filter) {
    _UnitFilter.all => 'All',
    _UnitFilter.active => 'Active',
    _UnitFilter.inReview => 'In Review',
    _UnitFilter.archived => 'Archived',
  };
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? SupervisorPalette.primary.withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.34),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? SupervisorPalette.primary.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.9),
            ),
          ),
          child: Text(
            label,
            style: GoogleFonts.poppins(
              color: selected
                  ? SupervisorPalette.textPrimary
                  : SupervisorPalette.textMuted,
              fontSize: 12.2,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({required this.unit, required this.onTap});

  final UnitSummaryItem unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            unit.unitCode,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.primary,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            unit.title,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 15.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SupervisorStatusChip(
                          status: unit.status,
                          label: unit.statusLabel,
                        ),
                        const SizedBox(height: 18),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: SupervisorPalette.textMuted,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MiniStat(
                      label: 'Assigned',
                      value: '${unit.assignedMemberCount}',
                    ),
                    _MiniStat(
                      label: 'Fragments',
                      value: '${unit.fragmentCount}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  unit.description,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  unit.locationLabel,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.6,
                    fontWeight: FontWeight.w500,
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
