import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/providers/auth_provider.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../../providers/supervisor_refresh_notifier.dart';
import '../widgets/supervisor_ui.dart';

class SupervisorDashboardPage extends StatefulWidget {
  const SupervisorDashboardPage({super.key});

  @override
  State<SupervisorDashboardPage> createState() =>
      _SupervisorDashboardPageState();
}

class _SupervisorDashboardPageState extends State<SupervisorDashboardPage> {
  late Future<SupervisorDashboardData> _future;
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

  Future<SupervisorDashboardData> _load() {
    return context.read<SupervisorRepository>().fetchDashboard();
  }

  Future<void> _refresh() async {
    try {
      final data = await _load();
      if (!mounted) {
        return;
      }
      setState(() => _future = Future<SupervisorDashboardData>.value(data));
    } catch (_) {
      _showRefreshError('Could not reload the dashboard right now.');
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
    unawaited(_refresh());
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

  Future<void> _openInviteMember() async {
    final created = await context.push<bool>(AppRoutes.inviteMember);
    if (created == true && mounted) {
      await _refresh();
    }
  }

  Future<void> _openSwitchSite() async {
    final switched = await context.push<bool>(AppRoutes.switchSite);
    if (switched == true && mounted) {
      await _refresh();
    }
  }

  Future<void> _logout() async {
    await context.read<AuthProvider>().logout();
    if (mounted) {
      context.go(AppRoutes.login);
    }
  }

  void _handleBottomNavSelection(int index) {
    switch (index) {
      case 0:
        return;
      case 1:
        context.go(AppRoutes.team);
        return;
      case 2:
        context.go(AppRoutes.units);
        return;
    }
  }

  @override
  void dispose() {
    _refreshNotifier?.removeListener(_handleRefreshRevisionChanged);
    super.dispose();
  }

  Future<void> _showMenuSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.16),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SupervisorSurfaceCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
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
                  const SizedBox(height: 12),
                  Text(
                    'Supervisor Menu',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _MenuAction(
                    icon: Icons.badge_outlined,
                    label: 'Supervisor Account',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push(AppRoutes.supervisorAccount);
                    },
                  ),
                  _MenuAction(
                    icon: Icons.settings_outlined,
                    label: 'Site Settings',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push(AppRoutes.siteSettings);
                    },
                  ),
                  _MenuAction(
                    icon: Icons.sync_alt_rounded,
                    label: 'Switch Site',
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await _openSwitchSite();
                    },
                  ),
                  _MenuAction(
                    icon: Icons.logout_rounded,
                    label: 'Log Out',
                    destructive: true,
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await _logout();
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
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
          activeIndex: 0,
          onSelected: _handleBottomNavSelection,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            const Positioned.fill(child: SupervisorBackdrop()),
            FutureBuilder<SupervisorDashboardData>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: SupervisorAsyncLoading(
                      label: 'Loading supervisor dashboard...',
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
                      message: 'No dashboard data was returned by the server.',
                      onRetry: _refresh,
                    ),
                  );
                }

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
                          compact ? 12 : 16,
                          horizontalPadding,
                          compact ? 110 : 118,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _DashboardHeader(onMenuPressed: _showMenuSheet),
                                SizedBox(height: compact ? 14 : 16),
                                _HeroCard(data: data),
                                SizedBox(height: compact ? 14 : 16),
                                const SupervisorSectionLabel(
                                  title: 'Site Snapshot',
                                ),
                                const SizedBox(height: 8),
                                _SnapshotGrid(data: data),
                                SizedBox(height: compact ? 14 : 16),
                                const SupervisorSectionLabel(
                                  title: 'Primary Actions',
                                ),
                                const SizedBox(height: 8),
                                _ActionGrid(
                                  data: data,
                                  onOpenInviteMember: _openInviteMember,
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

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.onMenuPressed});

  final VoidCallback onMenuPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          const Center(child: _DashboardBrand()),
          Positioned(
            right: 0,
            top: 4,
            bottom: 4,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onMenuPressed,
                borderRadius: BorderRadius.circular(16),
                child: Ink(
                  height: 38,
                  width: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.46),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: SupervisorPalette.border.withValues(alpha: 0.9),
                    ),
                  ),
                  child: const Icon(
                    Icons.settings_outlined,
                    color: SupervisorPalette.textMuted,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardBrand extends StatelessWidget {
  const _DashboardBrand();

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _DashboardBrandMark(),
          const SizedBox(width: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Archaeo',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.8,
                  ),
                ),
                TextSpan(
                  text: 'FIX',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.primary,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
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

class _DashboardBrandMark extends StatelessWidget {
  const _DashboardBrandMark();

  static const _brandLogoAssetPath = 'assets/images/logo.png';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 34,
      child: ClipRect(
        child: Transform.scale(
          scale: 1.9,
          child: Image.asset(
            _brandLogoAssetPath,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            errorBuilder: (context, error, stackTrace) {
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.data});

  final SupervisorDashboardData data;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Welcome back',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.4,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            data.activeSite.name,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 26,
              fontWeight: FontWeight.w700,
              height: 1.06,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoPill(
                icon: Icons.qr_code_rounded,
                label: data.activeSite.siteCode,
              ),
              SupervisorStatusChip(
                status: data.activeSite.status,
                label: data.activeSite.statusLabel,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: SupervisorPalette.border.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
            ),
            child: Row(
              children: [
                Container(
                  height: 30,
                  width: 30,
                  decoration: BoxDecoration(
                    color: SupervisorPalette.successSurface.withValues(
                      alpha: 0.92,
                    ),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.verified_outlined,
                    size: 16,
                    color: SupervisorPalette.success,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    data.activeMembership.permitInfo,
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            data.quickOverviewText,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.4,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _SnapshotGrid extends StatelessWidget {
  const _SnapshotGrid({required this.data});

  final SupervisorDashboardData data;

  @override
  Widget build(BuildContext context) {
    final items = <({String label, String value, IconData icon})>[
      (
        label: 'Team Members',
        value: '${data.snapshot.teamMembers}',
        icon: Icons.groups_2_outlined,
      ),
      (
        label: 'Pending Invitations',
        value: '${data.snapshot.pendingInvitations}',
        icon: Icons.mark_email_unread_outlined,
      ),
      (
        label: 'Excavation Units',
        value: '${data.snapshot.unitsTotal}',
        icon: Icons.grid_view_rounded,
      ),
      (
        label: 'Assigned Units',
        value: '${data.snapshot.assignedUnits}',
        icon: Icons.fact_check_outlined,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final cardWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map(
                (item) => SizedBox(
                  width: cardWidth,
                  child: SupervisorSurfaceCard(
                    padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 96),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 32,
                            width: 32,
                            decoration: BoxDecoration(
                              color: SupervisorPalette.border.withValues(
                                alpha: 0.95,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              item.icon,
                              color: SupervisorPalette.primary,
                              size: 17,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            item.value,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.label,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        );
      },
    );
  }
}

class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.data, required this.onOpenInviteMember});

  final SupervisorDashboardData data;
  final Future<void> Function() onOpenInviteMember;

  @override
  Widget build(BuildContext context) {
    final actions = <({String label, String note, IconData icon, VoidCallback onTap})>[
      (
        label: 'Invite Team Members',
        note: data.activeSite.status.toLowerCase() == 'active'
            ? 'Send invitations and expand the active field crew.'
            : 'Current site status limits invitation actions until the permit becomes active.',
        icon: Icons.person_add_alt_1_rounded,
        onTap: () {
          onOpenInviteMember();
        },
      ),
      (
        label: 'Manage Excavation Units',
        note:
            'Review unit coverage, assignments, and recent fragment activity.',
        icon: Icons.account_tree_outlined,
        onTap: () => context.go(AppRoutes.units),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final cardWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: actions
              .map(
                (action) => SizedBox(
                  width: cardWidth,
                  child: SupervisorSurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: action.onTap,
                        borderRadius: BorderRadius.circular(28),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 110),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      height: 32,
                                      width: 32,
                                      decoration: BoxDecoration(
                                        color: SupervisorPalette.border
                                            .withValues(alpha: 0.95),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        action.icon,
                                        color: SupervisorPalette.primary,
                                        size: 17,
                                      ),
                                    ),
                                    const Spacer(),
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      color: SupervisorPalette.textMuted,
                                      size: 16,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  action.label,
                                  style: GoogleFonts.poppins(
                                    color: SupervisorPalette.textPrimary,
                                    fontSize: 12.6,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  action.note,
                                  style: GoogleFonts.poppins(
                                    color: SupervisorPalette.textMuted,
                                    fontSize: 11.2,
                                    fontWeight: FontWeight.w500,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        );
      },
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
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

class _MenuAction extends StatelessWidget {
  const _MenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? SupervisorPalette.primaryDark
        : SupervisorPalette.textPrimary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                height: 36,
                width: 36,
                decoration: BoxDecoration(
                  color: SupervisorPalette.border.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.poppins(
                    color: color,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w600,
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
    );
  }
}
