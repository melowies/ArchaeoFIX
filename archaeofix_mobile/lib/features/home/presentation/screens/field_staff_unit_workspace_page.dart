import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/unit_map.dart';
import '../../../field_staff/data/models/field_staff_models.dart';
import '../../../field_staff/providers/field_staff_provider.dart';
import '../widgets/field_staff_ui.dart';
import '../widgets/supervisor_ui.dart';

class FieldStaffUnitWorkspacePage extends StatefulWidget {
  const FieldStaffUnitWorkspacePage({super.key, required this.unitCode});

  final String unitCode;

  @override
  State<FieldStaffUnitWorkspacePage> createState() =>
      _FieldStaffUnitWorkspacePageState();
}

class _FieldStaffUnitWorkspacePageState
    extends State<FieldStaffUnitWorkspacePage> {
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
      provider.loadLocationOptions();
    });
  }

  Future<void> _refresh() async {
    final provider = context.read<FieldStaffProvider>();
    await Future.wait([
      provider.loadAssignedUnits(forceRefresh: true),
      provider.loadMyFragments(forceRefresh: true, search: '', status: ''),
      provider.loadLocationOptions(forceRefresh: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FieldStaffProvider>();
    final unitsData = provider.assignedUnitsData;
    final unit = _findUnit(
      unitsData?.assignedUnits ?? const [],
      widget.unitCode,
    );

    return FieldStaffDetailScaffold(
      title: 'Unit Workspace',
      fallbackRoute: AppRoutes.fieldUnits,
      childrenBuilder: (context, compact) {
        if (provider.isAssignedUnitsLoading && unitsData == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading unit workspace...'),
          ];
        }

        if (provider.errorMessage != null && unitsData == null) {
          return [
            SupervisorAsyncError(
              message: provider.errorMessage!,
              onRetry: _refresh,
            ),
          ];
        }

        if (unitsData == null || unit == null) {
          return [
            SupervisorAsyncError(
              message:
                  'This assigned unit could not be found in the active site.',
              onRetry: _refresh,
            ),
          ];
        }

        final locationOptions = provider.locationOptionsData;
        final contexts = locationOptions == null
            ? const <LocationContextOption>[]
            : locationOptions.contextsLoci
                  .where((item) => item.unitId == unit.id)
                  .toList(growable: false);
        final findSpots = locationOptions == null
            ? const <LocationFindSpotOption>[]
            : locationOptions.findSpots
                  .where((item) => item.unitId == unit.id)
                  .toList(growable: false);
        final fragments =
            provider.myFragmentsData?.fragments
                .where((item) => item.unitSummary?.unitCode == unit.unitCode)
                .toList(growable: false) ??
            const <FieldFragmentListItem>[];
        final draftCount = fragments
            .where((item) => item.status == 'DRAFT')
            .length;
        final inReviewCount = fragments
            .where((item) => item.status == 'IN_REVIEW')
            .length;

        return [
          SizedBox(
            width: double.infinity,
            child: _UnitWorkspaceHero(
              siteName: unitsData.site.name,
              unit: unit,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: _UnitWorkspaceContextCard(
              contexts: contexts,
              findSpots: findSpots,
              operationalNote: unit.operationalNote,
              isLoadingMetadata:
                  provider.isLocationOptionsLoading && locationOptions == null,
            ),
          ),
          const SizedBox(height: 12),
          if (unit.hasMapGeometry) ...[
            SizedBox(
              width: double.infinity,
              child: SupervisorSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SupervisorSectionLabel(title: 'Map Overview'),
                    const SizedBox(height: 8),
                    Text(
                      'Mapped unit location and boundary overview.',
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textMuted,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    UnitMapBrowser(
                      units: [
                        UnitMapItem(
                          id: '${unit.id}',
                          code: unit.unitCode,
                          title: unit.title,
                          geometry: unit.geometry,
                          contextCode: unit.contextCode,
                          statusLabel: unit.statusLabel,
                          note: unit.operationalNote,
                        ),
                      ],
                      selectedUnitId: '${unit.id}',
                      focusOnSelectedUnit: true,
                      emptyMessage:
                          'No map geometry is available for this unit.',
                      height: 220,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            child: _UnitWorkspaceStats(
              draftCount: draftCount,
              inReviewCount: inReviewCount,
              recentFragmentsCount: unit.recentFragmentCount,
            ),
          ),
          const SizedBox(height: 14),
          SupervisorPrimaryButton(
            label: 'New Fragment',
            icon: Icons.post_add_rounded,
            onPressed: () => context.push(
              _withUnitQuery(AppRoutes.fieldAddFragment, unit.unitCode),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FieldStaffActionCard(
                  icon: Icons.inventory_2_rounded,
                  label: 'View This Unit\'s Fragments',
                  onTap: () => context.go(
                    _withUnitQuery(AppRoutes.fieldRecords, unit.unitCode),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FieldStaffActionCard(
                  icon: Icons.qr_code_scanner_rounded,
                  label: 'Scan QR for This Unit',
                  onTap: () => context.push(
                    _withUnitQuery(AppRoutes.fieldQrScan, unit.unitCode),
                  ),
                ),
              ),
            ],
          ),
        ];
      },
    );
  }
}

class _UnitWorkspaceHero extends StatelessWidget {
  const _UnitWorkspaceHero({required this.siteName, required this.unit});

  final String siteName;
  final AssignedUnit unit;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            unit.unitCode,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.primary,
              fontSize: 23,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            unit.title,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FieldStaffInfoPill(icon: Icons.public_outlined, label: siteName),
              SupervisorStatusChip(
                status: unit.status,
                label: unit.statusLabel,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UnitWorkspaceContextCard extends StatelessWidget {
  const _UnitWorkspaceContextCard({
    required this.contexts,
    required this.findSpots,
    required this.operationalNote,
    required this.isLoadingMetadata,
  });

  final List<LocationContextOption> contexts;
  final List<LocationFindSpotOption> findSpots;
  final String operationalNote;
  final bool isLoadingMetadata;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SupervisorSectionLabel(title: 'Operational Context'),
          const SizedBox(height: 10),
          if (isLoadingMetadata)
            Text(
              'Loading unit metadata...',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
              ),
            )
          else ...[
            _WorkspaceMetaRow(
              icon: Icons.layers_outlined,
              label: 'Context / Locus',
              value: _summarizeContexts(contexts),
            ),
            const SizedBox(height: 10),
            _WorkspaceMetaRow(
              icon: Icons.place_outlined,
              label: 'Find Spot',
              value: _summarizeFindSpots(findSpots),
            ),
            if (operationalNote.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              _WorkspaceMetaRow(
                icon: Icons.sticky_note_2_outlined,
                label: 'Operational Note',
                value: operationalNote.trim(),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _UnitWorkspaceStats extends StatelessWidget {
  const _UnitWorkspaceStats({
    required this.draftCount,
    required this.inReviewCount,
    required this.recentFragmentsCount,
  });

  final int draftCount;
  final int inReviewCount;
  final int recentFragmentsCount;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SupervisorSectionLabel(title: 'Unit Summary'),
          const SizedBox(height: 10),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                FieldStaffStatPill(label: 'My Drafts', value: '$draftCount'),
                FieldStaffStatPill(label: 'In Review', value: '$inReviewCount'),
                FieldStaffStatPill(
                  label: 'Recent Fragments',
                  value: '$recentFragmentsCount',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceMetaRow extends StatelessWidget {
  const _WorkspaceMetaRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 34,
          width: 34,
          decoration: BoxDecoration(
            color: SupervisorPalette.border.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 18, color: SupervisorPalette.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 11.6,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

AssignedUnit? _findUnit(List<AssignedUnit> units, String unitCode) {
  final normalized = unitCode.trim().toUpperCase();
  for (final unit in units) {
    if (unit.unitCode.trim().toUpperCase() == normalized) {
      return unit;
    }
  }
  return null;
}

String _summarizeContexts(List<LocationContextOption> contexts) {
  if (contexts.isEmpty) {
    return 'No contexts linked yet';
  }

  final first = '${contexts.first.code} | ${contexts.first.title}';
  if (contexts.length == 1) {
    return first;
  }

  return '$first + ${contexts.length - 1} more';
}

String _summarizeFindSpots(List<LocationFindSpotOption> findSpots) {
  if (findSpots.isEmpty) {
    return 'No find spots linked yet';
  }

  final first = '${findSpots.first.spotCode} | ${findSpots.first.title}';
  if (findSpots.length == 1) {
    return first;
  }

  return '$first + ${findSpots.length - 1} more';
}

String _withUnitQuery(String route, String unitCode) {
  return '$route?unit=${Uri.encodeComponent(unitCode)}';
}
