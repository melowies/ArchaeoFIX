import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/unit_map.dart';
import '../../../field_staff/data/models/field_staff_models.dart';
import '../../../field_staff/providers/field_staff_provider.dart';
import '../../../fragments/presentation/screens/field_staff_fragment_flow.dart';
import '../widgets/field_staff_ui.dart';
import '../widgets/supervisor_ui.dart';

class FieldStaffHomePage extends StatefulWidget {
  const FieldStaffHomePage({super.key});

  @override
  State<FieldStaffHomePage> createState() => _FieldStaffHomePageState();
}

class _FieldStaffHomePageState extends State<FieldStaffHomePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      context.read<FieldStaffProvider>().loadHome();
    });
  }

  Future<void> _refresh() {
    return context.read<FieldStaffProvider>().loadHome(forceRefresh: true);
  }

  @override
  Widget build(BuildContext context) {
    return FieldStaffRootPageScaffold(
      activeTab: FieldStaffRootTab.home,
      scrollable: false,
      headerBuilder: (context, compact) => const FieldStaffBrandHeader(),
      bodyBuilder: (context, compact) {
        final provider = context.watch<FieldStaffProvider>();
        final data = provider.homeData;

        if (provider.isHomeLoading && data == null) {
          return const Center(
            child: SupervisorAsyncLoading(
              label: 'Loading field staff dashboard...',
            ),
          );
        }

        if (provider.errorMessage != null && data == null) {
          return Center(
            child: SupervisorAsyncError(
              message: provider.errorMessage!,
              onRetry: _refresh,
            ),
          );
        }

        if (data == null) {
          return Center(
            child: SupervisorAsyncError(
              message: 'No field home data was returned by the server.',
              onRetry: _refresh,
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final dense = compact || constraints.maxHeight < 700;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _FieldHomeHeroCard(data: data, compact: dense),
                SizedBox(height: dense ? 10 : 12),
                _MetricDeck(data: data, compact: dense),
                SizedBox(height: dense ? 10 : 12),
                Expanded(
                  child: _QuickActionsSection(
                    canCreateFragment: data.quickActions.canCreateFragment,
                    canSwitchSite: data.quickActions.canSwitchSite,
                    compact: dense,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class FieldStaffRecordsPage extends StatefulWidget {
  const FieldStaffRecordsPage({super.key, this.initialUnitCode});

  final String? initialUnitCode;

  @override
  State<FieldStaffRecordsPage> createState() => _FieldStaffRecordsPageState();
}

class _FieldStaffRecordsPageState extends State<FieldStaffRecordsPage> {
  late final TextEditingController _searchController;
  Timer? _searchDebounce;
  late _RecordsFilterState _filters;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _filters = _RecordsFilterState(
      unitCode: widget.initialUnitCode?.trim() ?? '',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final provider = context.read<FieldStaffProvider>();
      provider.loadMyFragments(
        search: _searchController.text,
        status: _filters.status,
      );
      provider.loadAssignedUnits();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() {
    final provider = context.read<FieldStaffProvider>();
    return Future.wait([
      provider.loadAssignedUnits(forceRefresh: true),
      provider.loadMyFragments(
        forceRefresh: true,
        search: _searchController.text,
        status: _filters.status,
      ),
    ]);
  }

  void _handleSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      context.read<FieldStaffProvider>().loadMyFragments(
        forceRefresh: true,
        search: value,
        status: _filters.status,
      );
    });
  }

  void _handleStatusSelected(String status) {
    setState(() {
      _filters = _filters.copyWith(status: status);
    });
    unawaited(
      context.read<FieldStaffProvider>().loadMyFragments(
        forceRefresh: true,
        search: _searchController.text,
        status: status,
      ),
    );
  }

  Future<void> _openFragment(FieldFragmentListItem item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FragmentDetailPage(
          fragmentId: item.id,
          fallbackRoute: AppRoutes.fieldRecords,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _refresh();
  }

  List<FieldFragmentListItem> _applyLocalFilters(
    List<FieldFragmentListItem> fragments,
  ) {
    final now = DateTime.now();
    return fragments
        .where((item) {
          final matchesUnit =
              _filters.unitCode.isEmpty ||
              item.unitSummary?.unitCode == _filters.unitCode;
          final matchesSource =
              _filters.captureSource.isEmpty ||
              item.captureSource == _filters.captureSource;
          final matchesUpdatedDate = switch (_filters.updatedDateRange) {
            '' => true,
            'TODAY' =>
              item.updatedAt != null && _isSameDay(item.updatedAt!, now),
            'LAST_7_DAYS' =>
              item.updatedAt != null &&
                  !item.updatedAt!.toLocal().isBefore(
                    now.subtract(const Duration(days: 7)),
                  ),
            'LAST_30_DAYS' =>
              item.updatedAt != null &&
                  !item.updatedAt!.toLocal().isBefore(
                    now.subtract(const Duration(days: 30)),
                  ),
            _ => true,
          };
          return matchesUnit && matchesSource && matchesUpdatedDate;
        })
        .toList(growable: false);
  }

  Future<void> _openFilters(FieldFragmentsData? data) async {
    final provider = context.read<FieldStaffProvider>();
    await provider.loadAssignedUnits();
    if (!mounted) {
      return;
    }

    final units = _buildUnitFilterOptions(
      provider.assignedUnitsData,
      data?.fragments ?? const <FieldFragmentListItem>[],
    );
    final result = await showModalBottomSheet<_RecordsFilterState>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        var draftFilters = _filters;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SupervisorSurfaceCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Filters',
                        style: GoogleFonts.poppins(
                          color: SupervisorPalette.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Narrow the fragment list by status, unit, date, or capture method.',
                        style: GoogleFonts.poppins(
                          color: SupervisorPalette.textMuted,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w500,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _RecordsFilterDropdown(
                        label: 'Status',
                        value: draftFilters.status.isEmpty
                            ? null
                            : draftFilters.status,
                        hintText: 'All statuses',
                        items: const [
                          DropdownMenuItem<String>(
                            value: 'DRAFT',
                            child: Text('Draft'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'IN_REVIEW',
                            child: Text('In Review'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'FINAL',
                            child: Text('Final'),
                          ),
                        ],
                        onChanged: (value) {
                          setSheetState(() {
                            draftFilters = draftFilters.copyWith(
                              status: value ?? '',
                            );
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      _RecordsFilterDropdown(
                        label: 'Assigned Unit',
                        value: draftFilters.unitCode.isEmpty
                            ? null
                            : draftFilters.unitCode,
                        hintText: 'All assigned units',
                        items: [
                          for (final option in units)
                            DropdownMenuItem<String>(
                              value: option.unitCode,
                              child: Text(option.label),
                            ),
                        ],
                        onChanged: (value) {
                          setSheetState(() {
                            draftFilters = draftFilters.copyWith(
                              unitCode: value ?? '',
                            );
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      _RecordsFilterDropdown(
                        label: 'Updated Date',
                        value: draftFilters.updatedDateRange.isEmpty
                            ? null
                            : draftFilters.updatedDateRange,
                        hintText: 'Any time',
                        items: const [
                          DropdownMenuItem<String>(
                            value: 'TODAY',
                            child: Text('Updated Today'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'LAST_7_DAYS',
                            child: Text('Last 7 Days'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'LAST_30_DAYS',
                            child: Text('Last 30 Days'),
                          ),
                        ],
                        onChanged: (value) {
                          setSheetState(() {
                            draftFilters = draftFilters.copyWith(
                              updatedDateRange: value ?? '',
                            );
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      _RecordsFilterDropdown(
                        label: 'Capture Method',
                        value: draftFilters.captureSource.isEmpty
                            ? null
                            : draftFilters.captureSource,
                        hintText: 'All methods',
                        items: const [
                          DropdownMenuItem<String>(
                            value: 'QR',
                            child: Text('QR'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'MANUAL',
                            child: Text('Manual'),
                          ),
                        ],
                        onChanged: (value) {
                          setSheetState(() {
                            draftFilters = draftFilters.copyWith(
                              captureSource: value ?? '',
                            );
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SupervisorTextButton(
                          label: 'Clear',
                          onPressed: () {
                            setSheetState(() {
                              draftFilters = draftFilters.clearAll();
                            });
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      SupervisorPrimaryButton(
                        label: 'Apply Changes',
                        icon: Icons.filter_alt_rounded,
                        onPressed: () =>
                            Navigator.of(sheetContext).pop(draftFilters),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (result == null) {
      return;
    }

    final previousStatus = _filters.status;
    setState(() => _filters = result);
    if (result.status != previousStatus) {
      await provider.loadMyFragments(
        forceRefresh: true,
        search: _searchController.text,
        status: result.status,
      );
    }
  }

  void _clearFilters() {
    final nextFilters = _filters.clearAll();
    final needsReload = nextFilters.status != _filters.status;
    setState(() => _filters = nextFilters);
    if (needsReload) {
      unawaited(
        context.read<FieldStaffProvider>().loadMyFragments(
          forceRefresh: true,
          search: _searchController.text,
          status: nextFilters.status,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FieldStaffRootPageScaffold(
      activeTab: FieldStaffRootTab.records,
      headerBuilder: (context, compact) =>
          const FieldStaffPageHeader(title: 'My Fragments'),
      bodyBuilder: (context, compact) {
        final provider = context.watch<FieldStaffProvider>();
        final data = provider.myFragmentsData;
        final visibleFragments = data == null
            ? const <FieldFragmentListItem>[]
            : _applyLocalFilters(data.fragments);
        final activeUnitLabel = _unitLabelForCode(
          provider.assignedUnitsData,
          _filters.unitCode,
        );
        final hasActiveFilters = _filters.hasActiveFilters;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your fragment records for the active excavation site.',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: compact ? 12.2 : 12.8,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
            SizedBox(height: compact ? 12 : 14),
            _SearchCard(
              controller: _searchController,
              onChanged: _handleSearchChanged,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _RecordsFilterButton(
                  activeCount: _filters.activeCount,
                  onTap: () => _openFilters(data),
                ),
                const Spacer(),
                if (hasActiveFilters)
                  SupervisorTextButton(
                    label: 'Clear filters',
                    onPressed: _clearFilters,
                  ),
              ],
            ),
            if (hasActiveFilters) ...[
              const SizedBox(height: 10),
              _ActiveRecordsFiltersWrap(
                filters: _filters,
                unitLabel: activeUnitLabel,
                onRemoveStatus: () => _handleStatusSelected(''),
                onRemoveUnit: () {
                  setState(() {
                    _filters = _filters.copyWith(unitCode: '');
                  });
                },
                onRemoveSource: () {
                  setState(() {
                    _filters = _filters.copyWith(captureSource: '');
                  });
                },
                onRemoveDate: () {
                  setState(() {
                    _filters = _filters.copyWith(updatedDateRange: '');
                  });
                },
              ),
            ],
            const SizedBox(height: 12),
            SupervisorPrimaryButton(
              label: 'New Fragment',
              icon: Icons.post_add_rounded,
              onPressed: () => context.push(AppRoutes.fieldAddFragment),
            ),
            const SizedBox(height: 14),
            if (provider.isFragmentsLoading && data == null)
              const SupervisorAsyncLoading(
                label: 'Loading your fragment records...',
              )
            else if (provider.errorMessage != null && data == null)
              SupervisorAsyncError(
                message: provider.errorMessage!,
                onRetry: _refresh,
              )
            else if (data == null || data.fragments.isEmpty)
              const SupervisorEmptyState(
                title: 'No fragments found',
                message:
                    'Drafts, in-review records, and final records will appear here once they exist.',
                icon: Icons.inventory_2_outlined,
              )
            else if (visibleFragments.isEmpty)
              const SupervisorEmptyState(
                title: 'No matching fragments',
                message:
                    'Try adjusting the current filters or search terms to widen the results.',
                icon: Icons.filter_alt_off_outlined,
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visibleFragments.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = visibleFragments[index];
                  return _FragmentListCard(
                    item: item,
                    onTap: () => _openFragment(item),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class FieldStaffUnitsPage extends StatefulWidget {
  const FieldStaffUnitsPage({super.key});

  @override
  State<FieldStaffUnitsPage> createState() => _FieldStaffUnitsPageState();
}

class _FieldStaffUnitsPageState extends State<FieldStaffUnitsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final provider = context.read<FieldStaffProvider>();
      provider.loadAssignedUnits();
      provider.loadMyFragments(search: '', status: '');
    });
  }

  Future<void> _refresh() {
    final provider = context.read<FieldStaffProvider>();
    return Future.wait([
      provider.loadAssignedUnits(forceRefresh: true),
      provider.loadMyFragments(forceRefresh: true, search: '', status: ''),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return FieldStaffRootPageScaffold(
      activeTab: FieldStaffRootTab.units,
      scrollable: false,
      headerBuilder: (context, compact) =>
          const FieldStaffPageHeader(title: 'Assigned Units'),
      bodyBuilder: (context, compact) {
        final provider = context.watch<FieldStaffProvider>();
        final data = provider.assignedUnitsData;

        if (provider.isAssignedUnitsLoading && data == null) {
          return const Center(
            child: SupervisorAsyncLoading(label: 'Loading assigned units...'),
          );
        }

        if (provider.errorMessage != null && data == null) {
          return Center(
            child: SupervisorAsyncError(
              message: provider.errorMessage!,
              onRetry: _refresh,
            ),
          );
        }

        if (data == null || data.assignedUnits.isEmpty) {
          return const Center(
            child: SupervisorEmptyState(
              title: 'No assigned units',
              message:
                  'Assigned excavation units will appear here when they are linked to your membership.',
              icon: Icons.grid_view_outlined,
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Assigned units for your active site. Tap a unit to open its workspace.',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: compact ? 12.2 : 12.8,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            if (data.assignedUnits.isNotEmpty) ...[
              SupervisorSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SupervisorSectionLabel(title: 'Map Overview'),
                    const SizedBox(height: 8),
                    Text(
                      'Active units with map geometry appear on the overview map.',
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textMuted,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) {
                        final activeUnits = data.assignedUnits
                            .where(
                              (unit) =>
                                  unit.status.toLowerCase() == 'active',
                            )
                            .toList(growable: false);
                        final mappedUnits = activeUnits
                            .where((unit) => unit.hasMapGeometry)
                            .map(
                              (unit) => UnitMapItem(
                                id: '${unit.id}',
                                code: unit.unitCode,
                                title: unit.title,
                                geometry: unit.geometry,
                                contextCode: unit.contextCode,
                                statusLabel: unit.statusLabel,
                                note: unit.operationalNote,
                              ),
                            )
                            .toList(growable: false);

                        return UnitMapBrowser(
                          units: mappedUnits,
                          height: 220,
                          onUnitSelected: (unitItem) {
                            AssignedUnit? tappedUnit;
                            for (final unit in activeUnits) {
                              if (unit.id.toString() == unitItem.id) {
                                tappedUnit = unit;
                                break;
                              }
                            }
                            if (tappedUnit == null) {
                              return;
                            }
                            context.push(
                              '${AppRoutes.fieldUnitWorkspace}?unit=${Uri.encodeComponent(tappedUnit.unitCode)}',
                            );
                          },
                          emptyMessage:
                              'No active assigned units have map geometry yet.',
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 4),
                itemCount: data.assignedUnits.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final unit = data.assignedUnits[index];
                  final draftCount =
                      provider.myFragmentsData?.fragments
                          .where(
                            (item) =>
                                item.unitSummary?.unitCode == unit.unitCode &&
                                item.status == 'DRAFT',
                          )
                          .length ??
                      0;
                  return FieldStaffUnitCard(
                    unitCode: unit.unitCode,
                    unitLabel: unit.title,
                    status: unit.status,
                    note: data.site.name,
                    meta: draftCount > 0
                        ? _unitMetaLine(
                            contextCode: unit.contextCode,
                            recentCount: unit.recentFragmentCount,
                            draftCount: draftCount,
                          )
                        : _unitMetaLine(
                            contextCode: unit.contextCode,
                            recentCount: unit.recentFragmentCount,
                          ),
                    onTap: () => context.push(
                      '${AppRoutes.fieldUnitWorkspace}?unit=${Uri.encodeComponent(unit.unitCode)}',
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FieldHomeHeroCard extends StatelessWidget {
  const _FieldHomeHeroCard({required this.data, required this.compact});

  final FieldHomeData data;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final permitAccent = data.permitSummary.isPermitExpiringSoon
        ? SupervisorPalette.warning
        : data.permitSummary.status == 'ACTIVE'
        ? SupervisorPalette.success
        : SupervisorPalette.primary;

    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: SupervisorPalette.shadow.withValues(alpha: 0.11),
            blurRadius: 22,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: SupervisorSurfaceCard(
        padding: EdgeInsets.zero,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.48),
                const Color(0xFFF2E1D1).withValues(alpha: 0.88),
                const Color(0xFFE9D3BF).withValues(alpha: 0.98),
              ],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -20,
                top: -28,
                child: IgnorePointer(
                  child: Container(
                    height: compact ? 118 : 132,
                    width: compact ? 118 : 132,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: SupervisorPalette.primary.withValues(
                          alpha: 0.11,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: -36,
                bottom: -46,
                child: IgnorePointer(
                  child: Container(
                    height: 132,
                    width: 132,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFFECCCB2).withValues(alpha: 0.28),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 26,
                top: 24,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0.18,
                    child: Icon(
                      Icons.landscape_rounded,
                      size: compact ? 54 : 60,
                      color: SupervisorPalette.primaryDark,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: IgnorePointer(
                  child: Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.42),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 16 : 18,
                  compact ? 16 : 18,
                  compact ? 16 : 18,
                  compact ? 14 : 16,
                ),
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
                                'FIELD OPERATIONS',
                                style: GoogleFonts.poppins(
                                  color: SupervisorPalette.textMuted,
                                  fontSize: compact ? 10.2 : 10.6,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.9,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                data.activeSiteSummary.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  color: SupervisorPalette.textPrimary,
                                  fontSize: compact ? 19.4 : 22,
                                  fontWeight: FontWeight.w700,
                                  height: 1.06,
                                  letterSpacing: -0.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          height: compact ? 54 : 58,
                          width: compact ? 54 : 58,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0xFFE19A67),
                                SupervisorPalette.primary,
                                SupervisorPalette.primaryDark,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: SupervisorPalette.shadow.withValues(
                                  alpha: 0.16,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.terrain_rounded,
                            size: compact ? 24 : 26,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 11 : 13),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        _HeroBadge(
                          icon: Icons.badge_outlined,
                          label: data.currentRoleLabel,
                        ),
                        _HeroBadge(
                          icon: Icons.qr_code_rounded,
                          label: data.activeSiteSummary.siteCode,
                        ),
                        SupervisorStatusChip(
                          status: data.activeSiteSummary.status,
                          label: data.activeSiteSummary.statusLabel,
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 10 : 12),
                    Row(
                      children: [
                        Expanded(
                          child: _HeroSummaryTile(
                            icon: data.permitSummary.isPermitExpiringSoon
                                ? Icons.watch_later_outlined
                                : Icons.assignment_turned_in_outlined,
                            eyebrow: data.permitSummary.statusLabel,
                            value: _formatPermitWindow(data.permitSummary),
                            accentColor: permitAccent,
                            compact: compact,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _HeroSummaryTile(
                            icon: Icons.confirmation_number_outlined,
                            eyebrow: 'Permit Number',
                            value:
                                data.permitSummary.permitNumber.trim().isEmpty
                                ? data.activeSiteSummary.siteCode
                                : data.permitSummary.permitNumber.trim(),
                            accentColor: SupervisorPalette.primaryDark,
                            compact: compact,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricDeck extends StatelessWidget {
  const _MetricDeck({required this.data, required this.compact});

  final FieldHomeData data;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final items = <({IconData icon, String label, String value})>[
      (
        icon: Icons.grid_view_rounded,
        label: 'Assigned Units',
        value: '${data.assignedUnitsCount}',
      ),
      (
        icon: Icons.edit_note_rounded,
        label: 'Draft Fragments',
        value: '${data.draftFragmentsCount}',
      ),
      (
        icon: Icons.rate_review_outlined,
        label: 'In Review',
        value: '${data.inReviewFragmentsCount}',
      ),
    ];

    final accents = <Color>[
      SupervisorPalette.primary,
      const Color(0xFFBF7248),
      SupervisorPalette.success,
    ];

    return SizedBox(
      height: compact ? 92 : 98,
      child: SupervisorSurfaceCard(
        padding: EdgeInsets.zero,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.36),
                const Color(0xFFF4E9DC).withValues(alpha: 0.9),
              ],
            ),
          ),
          child: Row(
            children: [
              for (var index = 0; index < items.length; index++) ...[
                Expanded(
                  child: _HomeMetricCard(
                    icon: items[index].icon,
                    label: items[index].label,
                    value: items[index].value,
                    accentColor: accents[index],
                    compact: compact,
                  ),
                ),
                if (index < items.length - 1)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: _MetricDivider(),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionsSection extends StatelessWidget {
  const _QuickActionsSection({
    required this.canCreateFragment,
    required this.canSwitchSite,
    required this.compact,
  });

  final bool canCreateFragment;
  final bool canSwitchSite;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final actions =
        <
          ({
            IconData icon,
            String label,
            Color accent,
            bool enabled,
            VoidCallback onTap,
          })
        >[
          (
            icon: Icons.post_add_rounded,
            label: 'New Fragment',
            accent: SupervisorPalette.primary,
            enabled: canCreateFragment,
            onTap: canCreateFragment
                ? () => context.push(AppRoutes.fieldAddFragment)
                : () {},
          ),
          (
            icon: Icons.inventory_2_rounded,
            label: 'My Fragments',
            accent: const Color(0xFFB66446),
            enabled: true,
            onTap: () => context.go(AppRoutes.fieldRecords),
          ),
          (
            icon: Icons.grid_view_rounded,
            label: 'Assigned Units',
            accent: const Color(0xFFC27B47),
            enabled: true,
            onTap: () => context.go(AppRoutes.fieldUnits),
          ),
          (
            icon: Icons.sync_alt_rounded,
            label: 'Switch Site',
            accent: SupervisorPalette.primaryDark,
            enabled: canSwitchSite,
            onTap: canSwitchSite
                ? () => context.push(AppRoutes.switchSite)
                : () {},
          ),
        ];

    return SupervisorSurfaceCard(
      padding: EdgeInsets.zero,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          compact ? 12 : 14,
          compact ? 12 : 14,
          compact ? 12 : 14,
          compact ? 12 : 14,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.34),
              const Color(0xFFF1E3D4).withValues(alpha: 0.88),
              const Color(0xFFEAD9C7).withValues(alpha: 0.94),
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: SupervisorSectionLabel(title: 'Quick Actions'),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.34),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  child: Text(
                    'Daily Flow',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textMuted,
                      fontSize: compact ? 10.4 : 10.8,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.55,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 8 : 10),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const spacing = 8.0;
                  final tileWidth = (constraints.maxWidth - spacing) / 2;
                  final tileHeight = (constraints.maxHeight - spacing) / 2;
                  final aspectRatio = tileWidth / tileHeight;

                  return GridView.builder(
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: actions.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: spacing,
                      mainAxisSpacing: spacing,
                      childAspectRatio: aspectRatio,
                    ),
                    itemBuilder: (context, index) {
                      final action = actions[index];
                      return _HomeQuickActionCard(
                        icon: action.icon,
                        label: action.label,
                        accentColor: action.accent,
                        enabled: action.enabled,
                        compact: compact,
                        onTap: action.onTap,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroSummaryTile extends StatelessWidget {
  const _HeroSummaryTile({
    required this.icon,
    required this.eyebrow,
    required this.value,
    required this.accentColor,
    required this.compact,
  });

  final IconData icon;
  final String eyebrow;
  final String value;
  final Color accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 11 : 12,
        compact ? 11 : 12,
        compact ? 11 : 12,
        compact ? 11 : 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
      ),
      child: Row(
        children: [
          Container(
            height: compact ? 32 : 34,
            width: compact ? 32 : 34,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: compact ? 16 : 17, color: accentColor),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: compact ? 10.2 : 10.6,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: compact ? 12 : 12.4,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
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

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: SupervisorPalette.primary),
          const SizedBox(width: 7),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 11.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeMetricCard extends StatelessWidget {
  const _HomeMetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.accentColor,
    required this.compact,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 8 : 10,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            height: compact ? 28 : 30,
            width: compact ? 28 : 30,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: compact ? 15 : 16, color: accentColor),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: compact ? 18.4 : 19.2,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: compact ? 10.6 : 10.9,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeQuickActionCard extends StatelessWidget {
  const _HomeQuickActionCard({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.enabled,
    required this.compact,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accentColor;
  final bool enabled;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.56,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tight =
              compact ||
              constraints.maxHeight < 118 ||
              constraints.maxWidth < 150;
          final borderRadius = BorderRadius.circular(tight ? 24 : 26);

          return DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: SupervisorPalette.shadow.withValues(alpha: 0.09),
                  blurRadius: tight ? 14 : 18,
                  offset: Offset(0, tight ? 8 : 12),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: enabled ? onTap : null,
                borderRadius: borderRadius,
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.48),
                        const Color(0xFFF8EEE2).withValues(alpha: 0.96),
                        accentColor.withValues(alpha: enabled ? 0.11 : 0.05),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: tight ? -10 : -12,
                        bottom: tight ? -12 : -18,
                        child: Container(
                          height: tight ? 64 : 96,
                          width: tight ? 64 : 96,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accentColor.withValues(alpha: 0.08),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          tight ? 11 : 14,
                          tight ? 11 : 14,
                          tight ? 11 : 14,
                          tight ? 12 : 16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  height: tight ? 34 : 40,
                                  width: tight ? 34 : 40,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        accentColor.withValues(alpha: 0.20),
                                        accentColor.withValues(alpha: 0.10),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tight ? 13 : 15,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    icon,
                                    size: tight ? 17 : 18,
                                    color: accentColor,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  height: tight ? 28 : 30,
                                  width: tight ? 28 : 30,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.44),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.9,
                                      ),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    enabled
                                        ? Icons.chevron_right_rounded
                                        : Icons.lock_outline_rounded,
                                    size: tight ? 17 : 18,
                                    color: enabled
                                        ? SupervisorPalette.textMuted
                                        : SupervisorPalette.textMuted
                                              .withValues(alpha: 0.74),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: SupervisorPalette.textPrimary,
                                fontSize: tight ? 13 : 14.2,
                                fontWeight: FontWeight.w700,
                                height: tight ? 1.15 : 1.2,
                                letterSpacing: -0.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            SupervisorPalette.border,
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

String _formatPermitSummary(String rawValue) {
  final trimmed = rawValue.trim();
  final match = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(trimmed);
  if (match == null) {
    return trimmed;
  }

  final parsedDate = DateTime.tryParse(match.group(0)!);
  if (parsedDate == null) {
    return trimmed;
  }

  final formattedDate = DateFormat('dd MMM yyyy').format(parsedDate);
  return trimmed.replaceFirst(match.group(0)!, formattedDate);
}

String _formatPermitWindow(FieldPermitSummary permitSummary) {
  final endDate = permitSummary.permitEndDate;
  if (endDate != null) {
    return 'Valid until ${DateFormat('dd MMM yyyy').format(endDate.toLocal())}';
  }

  final summary = _formatPermitSummary(permitSummary.permitInfo);
  if (summary.isNotEmpty) {
    return summary;
  }

  return 'Permit window on record';
}

class _SearchCard extends StatelessWidget {
  const _SearchCard({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: GoogleFonts.poppins(
          color: SupervisorPalette.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          border: InputBorder.none,
          icon: const Icon(
            Icons.search_rounded,
            color: SupervisorPalette.primary,
          ),
          hintText: 'Search by code or label',
          hintStyle: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _RecordsFilterButton extends StatelessWidget {
  const _RecordsFilterButton({required this.activeCount, required this.onTap});

  final int activeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.34),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.tune_rounded,
                size: 17,
                color: SupervisorPalette.primary,
              ),
              const SizedBox(width: 8),
              Text(
                activeCount > 0 ? 'Filters ($activeCount)' : 'Filters',
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textPrimary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveRecordsFiltersWrap extends StatelessWidget {
  const _ActiveRecordsFiltersWrap({
    required this.filters,
    required this.unitLabel,
    required this.onRemoveStatus,
    required this.onRemoveUnit,
    required this.onRemoveSource,
    required this.onRemoveDate,
  });

  final _RecordsFilterState filters;
  final String unitLabel;
  final VoidCallback onRemoveStatus;
  final VoidCallback onRemoveUnit;
  final VoidCallback onRemoveSource;
  final VoidCallback onRemoveDate;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (filters.status.isNotEmpty)
          _ActiveFilterChip(
            label: _statusFilterLabel(filters.status),
            onRemove: onRemoveStatus,
          ),
        if (filters.unitCode.isNotEmpty)
          _ActiveFilterChip(label: unitLabel, onRemove: onRemoveUnit),
        if (filters.captureSource.isNotEmpty)
          _ActiveFilterChip(
            label: _captureSourceLabel(filters.captureSource),
            onRemove: onRemoveSource,
          ),
        if (filters.updatedDateRange.isNotEmpty)
          _ActiveFilterChip(
            label: _updatedDateLabel(filters.updatedDateRange),
            onRemove: onRemoveDate,
          ),
      ],
    );
  }
}

class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: SupervisorPalette.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: SupervisorPalette.primary.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.primaryDark,
              fontSize: 11.8,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onRemove,
            child: const Icon(
              Icons.close_rounded,
              size: 16,
              color: SupervisorPalette.primaryDark,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordsFilterDropdown extends StatelessWidget {
  const _RecordsFilterDropdown({
    required this.label,
    required this.value,
    required this.hintText,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final String hintText;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 10.8,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.6,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: SupervisorPalette.textMuted,
          ),
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.4,
              fontWeight: FontWeight.w500,
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.54),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(
                color: SupervisorPalette.border.withValues(alpha: 0.95),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(
                color: SupervisorPalette.border.withValues(alpha: 0.95),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(
                color: SupervisorPalette.primary.withValues(alpha: 0.32),
                width: 1.2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _UnitFilterOption {
  const _UnitFilterOption({required this.unitCode, required this.label});

  final String unitCode;
  final String label;
}

class _RecordsFilterState {
  const _RecordsFilterState({
    this.status = '',
    this.unitCode = '',
    this.captureSource = '',
    this.updatedDateRange = '',
  });

  final String status;
  final String unitCode;
  final String captureSource;
  final String updatedDateRange;

  int get activeCount => [
    status,
    unitCode,
    captureSource,
    updatedDateRange,
  ].where((value) => value.trim().isNotEmpty).length;

  bool get hasActiveFilters => activeCount > 0;

  _RecordsFilterState copyWith({
    String? status,
    String? unitCode,
    String? captureSource,
    String? updatedDateRange,
  }) {
    return _RecordsFilterState(
      status: status ?? this.status,
      unitCode: unitCode ?? this.unitCode,
      captureSource: captureSource ?? this.captureSource,
      updatedDateRange: updatedDateRange ?? this.updatedDateRange,
    );
  }

  _RecordsFilterState clearAll() {
    return const _RecordsFilterState();
  }
}

List<_UnitFilterOption> _buildUnitFilterOptions(
  AssignedUnitsData? assignedUnitsData,
  List<FieldFragmentListItem> fragments,
) {
  final options = <_UnitFilterOption>[];
  final seen = <String>{};

  if (assignedUnitsData != null) {
    for (final unit in assignedUnitsData.assignedUnits) {
      if (seen.add(unit.unitCode)) {
        options.add(
          _UnitFilterOption(
            unitCode: unit.unitCode,
            label: '${unit.unitCode} | ${unit.title}',
          ),
        );
      }
    }
  }

  for (final fragment in fragments) {
    final unit = fragment.unitSummary;
    if (unit != null && seen.add(unit.unitCode)) {
      options.add(
        _UnitFilterOption(
          unitCode: unit.unitCode,
          label: '${unit.unitCode} | ${unit.title}',
        ),
      );
    }
  }

  return options;
}

String _unitLabelForCode(AssignedUnitsData? data, String unitCode) {
  if (unitCode.trim().isEmpty) {
    return '';
  }

  if (data != null) {
    for (final unit in data.assignedUnits) {
      if (unit.unitCode == unitCode) {
        return unit.unitCode;
      }
    }
  }

  return unitCode;
}

String _unitMetaLine({
  required String contextCode,
  required int recentCount,
  int draftCount = 0,
}) {
  final parts = <String>[
    if (contextCode.trim().isNotEmpty) 'Context: ${contextCode.trim()}',
    'Recent: $recentCount',
    if (draftCount > 0) 'Drafts: $draftCount',
  ];
  return parts.join(' | ');
}

String _statusFilterLabel(String status) {
  return switch (status) {
    'DRAFT' => 'Draft',
    'IN_REVIEW' => 'In Review',
    'FINAL' => 'Final',
    _ => status,
  };
}

String _captureSourceLabel(String captureSource) {
  return captureSource == 'QR' ? 'QR' : 'Manual';
}

String _updatedDateLabel(String value) {
  return switch (value) {
    'TODAY' => 'Updated Today',
    'LAST_7_DAYS' => 'Last 7 Days',
    'LAST_30_DAYS' => 'Last 30 Days',
    _ => value,
  };
}

bool _isSameDay(DateTime date, DateTime reference) {
  final localDate = date.toLocal();
  return localDate.year == reference.year &&
      localDate.month == reference.month &&
      localDate.day == reference.day;
}

class _FragmentListCard extends StatelessWidget {
  const _FragmentListCard({required this.item, required this.onTap});

  final FieldFragmentListItem item;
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
                            item.code,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.primary,
                              fontSize: 14.4,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.label,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 13.2,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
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
                          status: item.status,
                          label: item.statusLabel,
                        ),
                        const SizedBox(height: 18),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: SupervisorPalette.textMuted,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (item.unitSummary != null)
                      FieldStaffInfoPill(
                        icon: Icons.grid_view_rounded,
                        label: item.unitSummary!.unitCode,
                      ),
                    if (item.contextSummary != null)
                      FieldStaffInfoPill(
                        icon: Icons.place_outlined,
                        label: item.contextSummary!.code,
                      ),
                    FieldStaffInfoPill(
                      icon: item.captureSource == 'QR'
                          ? Icons.qr_code_rounded
                          : Icons.edit_location_alt_outlined,
                      label: item.captureSourceLabel,
                    ),
                  ],
                ),
                if (item.updatedAt != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Updated ${DateFormat('dd MMM yyyy | HH:mm').format(item.updatedAt!.toLocal())}',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textMuted,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
