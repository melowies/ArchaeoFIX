import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../shared/widgets/unit_map.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../../providers/supervisor_refresh_notifier.dart';
import '../widgets/supervisor_ui.dart';
import 'edit_unit_screen.dart';

class UnitDetailPage extends StatefulWidget {
  const UnitDetailPage({super.key, required this.unitId});

  final int unitId;

  @override
  State<UnitDetailPage> createState() => _UnitDetailPageState();
}

class _UnitDetailPageState extends State<UnitDetailPage> {
  late Future<UnitDetailData> _future;
  UnitDetailRecord? _changedUnit;
  bool _isMutating = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<UnitDetailData> _load() {
    return context.read<SupervisorRepository>().fetchUnitDetail(widget.unitId);
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _future = future);
    await future;
  }

  Future<void> _mutate(
    Future<UnitDetailData> Function() action,
    String message,
  ) async {
    setState(() => _isMutating = true);

    try {
      final updated = await action();
      if (!mounted) {
        return;
      }

      setState(() {
        _future = Future<UnitDetailData>.value(updated);
        _changedUnit = updated.unit;
      });
      context.read<SupervisorRefreshNotifier>().markUnitsChanged();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  void _showMutationInProgressNotice() {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Please wait while the unit update finishes.'),
        ),
      );
  }

  void _handleBack() {
    if (_isMutating) {
      _showMutationInProgressNotice();
      return;
    }

    Navigator.of(context).pop(_changedUnit);
  }

  Future<void> _editUnit(UnitDetailRecord unit) async {
    List<UnitSummaryItem> referenceUnits = const [];
    try {
      final directory = await context
          .read<SupervisorRepository>()
          .fetchUnits();
      referenceUnits = directory.units;
    } catch (_) {}
    if (!mounted) {
      return;
    }

    final draft = await Navigator.of(context).push<UnitEditDraft>(
      MaterialPageRoute(
        builder: (context) =>
            EditUnitPage(unit: unit, referenceUnits: referenceUnits),
      ),
    );
    if (draft == null || !mounted) {
      return;
    }

    await _mutate(
      () => context.read<SupervisorRepository>().updateUnit(
        widget.unitId,
        unitCode: draft.unitCode,
        sector: draft.sector,
        trench: draft.trench,
        layer: draft.layer,
        contextCode: draft.contextCode,
        qrValue: draft.qrValue,
        title: draft.title,
        description: draft.description,
        geometry: draft.geometry,
      ),
      'Unit details updated.',
    );
  }

  Future<void> _changeStatus(UnitDetailRecord unit) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _StatusSheet(currentStatus: unit.status),
    );
    if (selected == null || !mounted || selected == unit.status) {
      return;
    }

    await _mutate(
      () => context.read<SupervisorRepository>().updateUnit(
        widget.unitId,
        status: selected,
      ),
      'Unit status updated.',
    );
  }

  Future<void> _assignMembers(UnitDetailData detail) async {
    final selectedIds = await showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          _AssignSheet(availableMembers: detail.availableMembers),
    );
    if (selectedIds == null || !mounted) {
      return;
    }

    await _mutate(
      () => context.read<SupervisorRepository>().assignUnitMembers(
        widget.unitId,
        selectedIds,
      ),
      'Unit assignments updated.',
    );
  }

  Future<void> _unassign(UnitAssignedTeamMember member) async {
    final membershipId = member.membershipId;
    if (membershipId == null) {
      return;
    }

    await _mutate(
      () => context.read<SupervisorRepository>().unassignUnitMember(
        widget.unitId,
        membershipId,
      ),
      'Member removed from unit.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        backgroundColor: SupervisorPalette.background,
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              const Positioned.fill(child: SupervisorBackdrop()),
              FutureBuilder<UnitDetailData>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: SupervisorAsyncLoading(
                        label: 'Loading unit detail...',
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

                  final detail = snapshot.data;
                  if (detail == null) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: SupervisorAsyncError(
                        message: 'No unit detail was returned by the server.',
                        onRetry: _refresh,
                      ),
                    );
                  }

                  final canMutate =
                      !_isMutating &&
                      detail.site.status.toLowerCase() == 'active';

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

                        return ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            compact ? 12 : 16,
                            horizontalPadding,
                            30 + MediaQuery.paddingOf(context).bottom,
                          ),
                          children: [
                            Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 560,
                                ),
                                child: _UnitDetailContent(
                                  detail: detail,
                                  canMutate: canMutate,
                                  onBack: _handleBack,
                                  onEdit: () => _editUnit(detail.unit),
                                  onStatus: () => _changeStatus(detail.unit),
                                  onAssign: () => _assignMembers(detail),
                                  onUnassign: _unassign,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
              if (_isMutating) const Positioned.fill(child: _MutationOverlay()),
            ],
          ),
        ),
      ),
    );
  }
}

class _MutationOverlay extends StatelessWidget {
  const _MutationOverlay();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Color(0x5CF8F1E6),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SupervisorSurfaceCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  height: 28,
                  width: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: SupervisorPalette.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Saving unit changes...',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 15.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Please stay on this screen until the update completes.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12.6,
                    fontWeight: FontWeight.w500,
                    height: 1.45,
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

class _UnitDetailContent extends StatelessWidget {
  const _UnitDetailContent({
    required this.detail,
    required this.canMutate,
    required this.onBack,
    required this.onEdit,
    required this.onStatus,
    required this.onAssign,
    required this.onUnassign,
  });

  final UnitDetailData detail;
  final bool canMutate;
  final VoidCallback onBack;
  final VoidCallback onEdit;
  final VoidCallback onStatus;
  final VoidCallback onAssign;
  final ValueChanged<UnitAssignedTeamMember> onUnassign;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SupervisorHeaderBar(title: 'Unit Detail', onBackPressed: onBack),
        const SizedBox(height: 16),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 68,
                    width: 68,
                    decoration: BoxDecoration(
                      color: SupervisorPalette.border.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      detail.unit.unitCode,
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.primary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detail.unit.title,
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: canMutate ? onStatus : null,
                            borderRadius: BorderRadius.circular(999),
                            child: IgnorePointer(
                              child: SupervisorStatusChip(
                                status: detail.unit.status,
                                label: detail.unit.statusLabel,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                detail.unit.description,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Pill(
                    icon: Icons.groups_rounded,
                    label: detail.unit.teamName,
                  ),
                  _Pill(
                    icon: Icons.place_outlined,
                    label:
                        '${detail.unit.sector} - ${detail.unit.trench} - ${detail.unit.layer}',
                  ),
                  _Pill(
                    icon: Icons.qr_code_rounded,
                    label: detail.unit.contextCode,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                icon: Icons.groups_2_outlined,
                label: 'Assigned Staff',
                value: '${detail.unit.assignedMemberCount}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                icon: Icons.inventory_2_outlined,
                label: 'Fragments',
                value: '${detail.unit.fragmentCount}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const SupervisorSectionLabel(title: 'Map Location'),
        const SizedBox(height: 8),
        if (!detail.unit.hasMapGeometry)
          const SupervisorEmptyState(
            title: 'No mapped unit location yet',
            message:
                'This unit does not have a saved map center or boundary polygon.',
            icon: Icons.map_outlined,
          )
        else
          SupervisorSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saved center point and boundary overview.',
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
                      id: '${detail.unit.id}',
                      code: detail.unit.unitCode,
                      title: detail.unit.title,
                      geometry: detail.unit.geometry,
                      contextCode: detail.unit.contextCode,
                      statusLabel: detail.unit.statusLabel,
                      note: detail.unit.description,
                    ),
                  ],
                  selectedUnitId: '${detail.unit.id}',
                  focusOnSelectedUnit: true,
                  emptyMessage: 'No map geometry is available for this unit.',
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        const SupervisorSectionLabel(title: 'Management Actions'),
        const SizedBox(height: 8),
        SupervisorSurfaceCard(
          child: Column(
            children: [
              _ActionRow(
                title: 'Edit Unit',
                icon: Icons.edit_outlined,
                onTap: canMutate ? onEdit : null,
              ),
              const SizedBox(height: 10),
              _ActionRow(
                title: 'Change Status',
                icon: Icons.sync_alt_rounded,
                onTap: canMutate ? onStatus : null,
              ),
              const SizedBox(height: 10),
              _ActionRow(
                title: 'Assign Team Members',
                icon: Icons.person_add_alt_1_rounded,
                onTap: canMutate ? onAssign : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const SupervisorSectionLabel(title: 'Assigned Team'),
        const SizedBox(height: 8),
        if (detail.unit.assignedTeam.isEmpty)
          const SupervisorEmptyState(
            title: 'No team members assigned yet',
            message: 'Assign site members to start unit operations.',
            icon: Icons.groups_2_outlined,
          )
        else
          SupervisorSurfaceCard(
            child: Column(
              children: detail.unit.assignedTeam
                  .map(
                    (member) => _AssignedMemberTile(
                      member: member,
                      canRemove: canMutate,
                      onRemove: () => onUnassign(member),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        const SizedBox(height: 14),
        const SupervisorSectionLabel(title: 'Recent Fragment Records'),
        const SizedBox(height: 8),
        if (detail.unit.recentFragments.isEmpty)
          const SupervisorEmptyState(
            title: 'No recent fragment activity',
            message: 'Fragment activity linked to this unit will appear here.',
          )
        else
          SupervisorSurfaceCard(
            child: Column(
              children: detail.unit.recentFragments
                  .map((fragment) => _FragmentTile(fragment: fragment))
                  .toList(growable: false),
            ),
          ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: SupervisorPalette.primary),
          const SizedBox(height: 12),
          Text(
            value,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.title, required this.icon, this.onTap});

  final String title;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.56,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.86)),
            ),
            child: Row(
              children: [
                Container(
                  height: 38,
                  width: 38,
                  decoration: BoxDecoration(
                    color: SupervisorPalette.border.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 18, color: SupervisorPalette.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 13.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: SupervisorPalette.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AssignedMemberTile extends StatelessWidget {
  const _AssignedMemberTile({
    required this.member,
    required this.canRemove,
    required this.onRemove,
  });

  final UnitAssignedTeamMember member;
  final bool canRemove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InitialBadge(label: member.user.initials),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.user.fullName,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${member.roleLabel} - ${member.assignmentRoleLabel}',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  member.assignmentNote,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (canRemove && member.membershipId != null)
            IconButton(
              onPressed: onRemove,
              icon: const Icon(
                Icons.close_rounded,
                color: SupervisorPalette.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

class _FragmentTile extends StatelessWidget {
  const _FragmentTile({required this.fragment});

  final FragmentActivitySummary fragment;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 40,
            width: 40,
            decoration: BoxDecoration(
              color: SupervisorPalette.border.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.inventory_2_outlined,
              size: 18,
              color: SupervisorPalette.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fragment.summary,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  fragment.detail,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12,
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

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: SupervisorPalette.primary),
          const SizedBox(width: 8),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 11.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InitialBadge extends StatelessWidget {
  const _InitialBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      width: 42,
      decoration: BoxDecoration(
        color: SupervisorPalette.border.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: GoogleFonts.poppins(
          color: SupervisorPalette.primary,
          fontSize: 13.2,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _StatusSheet extends StatelessWidget {
  const _StatusSheet({required this.currentStatus});

  final String currentStatus;

  @override
  Widget build(BuildContext context) {
    const options = <(String value, String label)>[
      ('ACTIVE', 'Active'),
      ('IN_REVIEW', 'In Review'),
      ('ARCHIVED', 'Archived'),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SupervisorSurfaceCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SupervisorPalette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Change Unit Status',
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textPrimary,
                  fontSize: 18.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ...options.map(
                (option) => Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    tileColor: option.$1 == currentStatus
                        ? SupervisorPalette.primary.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.34),
                    title: Text(option.$2),
                    trailing: SupervisorStatusChip(
                      status: option.$1,
                      label: option.$2,
                    ),
                    onTap: () => Navigator.of(context).pop(option.$1),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssignSheet extends StatefulWidget {
  const _AssignSheet({required this.availableMembers});

  final List<UnitAvailableMember> availableMembers;

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  late final Set<int> _selectedIds;

  @override
  void initState() {
    super.initState();
    _selectedIds = widget.availableMembers
        .where((member) => member.isAssignedHere)
        .map((member) => member.membershipId)
        .toSet();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: FractionallySizedBox(
          heightFactor: 0.86,
          child: SupervisorSurfaceCard(
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SupervisorPalette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Assign Team Members',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 18.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.separated(
                    itemCount: widget.availableMembers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final member = widget.availableMembers[index];
                      final isSelected = _selectedIds.contains(
                        member.membershipId,
                      );
                      return CheckboxListTile(
                        value: isSelected,
                        onChanged: (_) {
                          setState(() {
                            if (isSelected) {
                              _selectedIds.remove(member.membershipId);
                            } else {
                              _selectedIds.add(member.membershipId);
                            }
                          });
                        },
                        activeColor: SupervisorPalette.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        tileColor: isSelected
                            ? SupervisorPalette.primary.withValues(alpha: 0.08)
                            : Colors.white.withValues(alpha: 0.34),
                        title: Text(
                          member.user.fullName,
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textPrimary,
                            fontSize: 13.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          member.roleLabel,
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textMuted,
                            fontSize: 11.9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                SupervisorPrimaryButton(
                  label: 'Save Assignments',
                  icon: Icons.save_outlined,
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(_selectedIds.toList(growable: false)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
