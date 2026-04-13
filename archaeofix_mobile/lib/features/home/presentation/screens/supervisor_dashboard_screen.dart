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
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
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
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.14),
      builder: (dialogContext) {
        return const SupervisorConfirmationDialog(
          title: 'Sign Out',
          message:
              'Sign out of this excavation session on this device? You can sign back in at any time.',
          confirmLabel: 'Sign Out',
          icon: Icons.logout_rounded,
          destructive: true,
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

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
                    label: 'Sign Out',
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

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final compact =
                        constraints.maxWidth < 390 ||
                        constraints.maxHeight < 760;
                    final tight =
                        constraints.maxWidth < 390 ||
                        constraints.maxHeight < 840;
                    final horizontalPadding = constraints.maxWidth < 360
                        ? 18.0
                        : constraints.maxWidth < 430
                        ? 22.0
                        : 28.0;
                    final topPadding = compact ? 10.0 : 12.0;
                    final sectionSpacing = tight
                        ? 6.0
                        : compact
                        ? 8.0
                        : 10.0;
                    final bottomInset = tight
                        ? 96.0
                        : compact
                        ? 100.0
                        : 108.0;

                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        topPadding,
                        horizontalPadding,
                        bottomInset,
                      ),
                      physics: const ClampingScrollPhysics(),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _DashboardHeader(onMenuPressed: _showMenuSheet),
                              SizedBox(height: sectionSpacing),
                              _HeroCard(
                                data: data,
                                compact: compact,
                                tight: tight,
                              ),
                              SizedBox(height: sectionSpacing),
                              _SnapshotPanel(
                                data: data,
                                compact: compact,
                                tight: tight,
                              ),
                              SizedBox(height: sectionSpacing),
                              _ActionPanel(
                                data: data,
                                compact: compact,
                                tight: tight,
                                onOpenInviteMember: _openInviteMember,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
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
  const _HeroCard({
    required this.data,
    required this.compact,
    required this.tight,
  });

  final SupervisorDashboardData data;
  final bool compact;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: tight
            ? 204
            : compact
            ? 216
            : 228,
      ),
      child: SupervisorSurfaceCard(
        padding: EdgeInsets.zero,
        child: Stack(
          children: [
            Positioned(
              right: -26,
              top: -34,
              child: Container(
                width: compact ? 140 : 170,
                height: compact ? 140 : 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      SupervisorPalette.primary.withValues(alpha: 0.18),
                      SupervisorPalette.primary.withValues(alpha: 0.02),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: -18,
              bottom: -36,
              child: Container(
                width: compact ? 120 : 136,
                height: compact ? 120 : 136,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      SupervisorPalette.success.withValues(alpha: 0.13),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: compact ? 6 : 8,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [SupervisorPalette.primary, Color(0xFFE4AF7D)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                tight
                    ? 12
                    : compact
                    ? 14
                    : 16,
                tight
                    ? 12
                    : compact
                    ? 14
                    : 16,
                tight
                    ? 12
                    : compact
                    ? 14
                    : 16,
                tight
                    ? 12
                    : compact
                    ? 14
                    : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        'Welcome back',
                        style: GoogleFonts.poppins(
                          color: SupervisorPalette.textMuted,
                          fontSize: tight
                              ? 11.2
                              : compact
                              ? 11.8
                              : 12.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      _HeroMicroBadge(
                        icon: Icons.badge_outlined,
                        label: data.activeMembership.roleLabel,
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 8 : 10),
                  Text(
                    data.activeSite.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: tight
                          ? 19.5
                          : compact
                          ? 21
                          : 25,
                      fontWeight: FontWeight.w700,
                      height: 1.02,
                      letterSpacing: -0.6,
                    ),
                  ),
                  SizedBox(
                    height: tight
                        ? 8
                        : compact
                        ? 10
                        : 12,
                  ),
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
                  SizedBox(
                    height: tight
                        ? 8
                        : compact
                        ? 10
                        : 12,
                  ),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      horizontal: tight
                          ? 10
                          : compact
                          ? 12
                          : 14,
                      vertical: tight
                          ? 8
                          : compact
                          ? 10
                          : 12,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.72),
                          Colors.white.withValues(alpha: 0.48),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.94),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          height: tight
                              ? 28
                              : compact
                              ? 30
                              : 34,
                          width: tight
                              ? 28
                              : compact
                              ? 30
                              : 34,
                          decoration: BoxDecoration(
                            color: SupervisorPalette.successSurface.withValues(
                              alpha: 0.96,
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.verified_outlined,
                            size: tight
                                ? 14
                                : compact
                                ? 15
                                : 17,
                            color: SupervisorPalette.success,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            data.activeMembership.permitInfo,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: tight
                                  ? 11.1
                                  : compact
                                  ? 11.7
                                  : 12.4,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SnapshotPanel extends StatelessWidget {
  const _SnapshotPanel({
    required this.data,
    required this.compact,
    required this.tight,
  });

  final SupervisorDashboardData data;
  final bool compact;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    final items = <({String label, String value, IconData icon, Color accent})>[
      (
        label: 'Team Members',
        value: '${data.snapshot.teamMembers}',
        icon: Icons.groups_2_outlined,
        accent: SupervisorPalette.primary,
      ),
      (
        label: 'Pending Invitations',
        value: '${data.snapshot.pendingInvitations}',
        icon: Icons.mark_email_unread_outlined,
        accent: SupervisorPalette.warning,
      ),
      (
        label: 'Excavation Units',
        value: '${data.snapshot.unitsTotal}',
        icon: Icons.grid_view_rounded,
        accent: SupervisorPalette.primaryDark,
      ),
      (
        label: 'Assigned Units',
        value: '${data.snapshot.assignedUnits}',
        icon: Icons.fact_check_outlined,
        accent: SupervisorPalette.success,
      ),
    ];

    final panelSpacing = tight ? 4.0 : 5.0;

    return SupervisorSurfaceCard(
      padding: EdgeInsets.fromLTRB(
        tight
            ? 8
            : compact
            ? 10
            : 12,
        tight
            ? 8
            : compact
            ? 9
            : 10,
        tight
            ? 8
            : compact
            ? 10
            : 12,
        tight
            ? 8
            : compact
            ? 10
            : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _PanelHeader(
            title: 'Site Snapshot',
            subtitle: null,
            icon: Icons.analytics_outlined,
            compact: compact,
            tight: tight,
          ),
          SizedBox(
            height: tight
                ? 6
                : compact
                ? 8
                : 10,
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final useTwoColumns =
                  constraints.maxWidth >=
                  ((tight ? 116.0 : 124.0) * 2) + panelSpacing;
              final itemWidth = useTwoColumns
                  ? (constraints.maxWidth - panelSpacing) / 2
                  : constraints.maxWidth;

              return Wrap(
                spacing: panelSpacing,
                runSpacing: panelSpacing,
                children: [
                  for (final item in items)
                    SizedBox(
                      width: itemWidth,
                      child: _SnapshotStatCard(
                        label: item.label,
                        value: item.value,
                        icon: item.icon,
                        accent: item.accent,
                        compact: compact,
                        tight: tight,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.compact,
    required this.tight,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final bool compact;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: tight
              ? 24
              : compact
              ? 28
              : 30,
          width: tight
              ? 24
              : compact
              ? 28
              : 30,
          decoration: BoxDecoration(
            color: SupervisorPalette.border.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: tight
                ? 13
                : compact
                ? 15
                : 16,
            color: SupervisorPalette.primary,
          ),
        ),
        SizedBox(width: tight ? 8 : 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.toUpperCase(),
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: tight
                      ? 9.7
                      : compact
                      ? 10.4
                      : 10.8,
                  fontWeight: FontWeight.w700,
                  letterSpacing: tight ? 1.3 : 1.6,
                ),
              ),
              if (!tight && subtitle != null && subtitle!.isNotEmpty)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: compact ? 11.2 : 11.7,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SnapshotStatCard extends StatelessWidget {
  const _SnapshotStatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    required this.compact,
    required this.tight,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final bool compact;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: tight
            ? 88
            : compact
            ? 94
            : 100,
      ),
      child: Container(
        padding: EdgeInsets.fromLTRB(
          tight
              ? 7
              : compact
              ? 8
              : 10,
          tight
              ? 7
              : compact
              ? 8
              : 10,
          tight
              ? 7
              : compact
              ? 8
              : 10,
          tight
              ? 7
              : compact
              ? 8
              : 10,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.58),
              Colors.white.withValues(alpha: 0.32),
            ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: tight
                  ? 20
                  : compact
                  ? 22
                  : 24,
              width: tight
                  ? 20
                  : compact
                  ? 22
                  : 24,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(tight ? 8 : 10),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                color: accent,
                size: tight
                    ? 11
                    : compact
                    ? 12
                    : 13,
              ),
            ),
            SizedBox(
              height: tight
                  ? 7
                  : compact
                  ? 8
                  : 9,
            ),
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: tight
                        ? 17
                        : compact
                        ? 20
                        : 22,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: tight
                  ? 5
                  : compact
                  ? 5
                  : 6,
            ),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textPrimary,
                fontSize: tight
                    ? 8.8
                    : compact
                    ? 9.8
                    : 10.4,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionPanel extends StatelessWidget {
  const _ActionPanel({
    required this.data,
    required this.compact,
    required this.tight,
    required this.onOpenInviteMember,
  });

  final SupervisorDashboardData data;
  final bool compact;
  final bool tight;
  final Future<void> Function() onOpenInviteMember;

  @override
  Widget build(BuildContext context) {
    final actions =
        <
          ({
            String eyebrow,
            String label,
            IconData icon,
            Color accent,
            VoidCallback onTap,
          })
        >[
          (
            eyebrow: 'Crew',
            label: 'Invite Team Members',
            icon: Icons.person_add_alt_1_rounded,
            accent: SupervisorPalette.primary,
            onTap: () {
              onOpenInviteMember();
            },
          ),
          (
            eyebrow: 'Workspace',
            label: 'Manage Excavation Units',
            icon: Icons.account_tree_outlined,
            accent: SupervisorPalette.warning,
            onTap: () => context.go(AppRoutes.units),
          ),
        ];

    final panelSpacing = tight ? 6.0 : 8.0;

    return SupervisorSurfaceCard(
      padding: EdgeInsets.fromLTRB(
        tight
            ? 10
            : compact
            ? 12
            : 14,
        tight
            ? 9
            : compact
            ? 10
            : 12,
        tight
            ? 10
            : compact
            ? 12
            : 14,
        tight
            ? 10
            : compact
            ? 12
            : 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _PanelHeader(
            title: 'Primary Actions',
            subtitle: null,
            icon: Icons.rocket_launch_outlined,
            compact: compact,
            tight: tight,
          ),
          SizedBox(
            height: tight
                ? 8
                : compact
                ? 10
                : 12,
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final useTwoColumns =
                  constraints.maxWidth >=
                  ((compact ? 138.0 : 144.0) * 2) + panelSpacing;
              final itemWidth = useTwoColumns
                  ? (constraints.maxWidth - panelSpacing) / 2
                  : constraints.maxWidth;

              return Wrap(
                spacing: panelSpacing,
                runSpacing: panelSpacing,
                children: [
                  for (final action in actions)
                    SizedBox(
                      width: itemWidth,
                      child: _ActionShortcutCard(
                        eyebrow: action.eyebrow,
                        label: action.label,
                        icon: action.icon,
                        accent: action.accent,
                        compact: compact,
                        tight: tight,
                        singleColumn: !useTwoColumns,
                        onTap: action.onTap,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ActionShortcutCard extends StatelessWidget {
  const _ActionShortcutCard({
    required this.eyebrow,
    required this.label,
    required this.icon,
    required this.accent,
    required this.compact,
    required this.tight,
    required this.singleColumn,
    required this.onTap,
  });

  final String eyebrow;
  final String label;
  final IconData icon;
  final Color accent;
  final bool compact;
  final bool tight;
  final bool singleColumn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final minHeight = singleColumn
        ? (tight
              ? 92.0
              : compact
              ? 100.0
              : 108.0)
        : (tight
              ? 96.0
              : compact
              ? 104.0
              : 112.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.60),
                accent.withValues(alpha: 0.10),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(22),
                      ),
                      gradient: LinearGradient(
                        colors: [accent, accent.withValues(alpha: 0.40)],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    tight
                        ? 8
                        : compact
                        ? 10
                        : 11,
                    tight
                        ? 8
                        : compact
                        ? 10
                        : 11,
                    tight
                        ? 8
                        : compact
                        ? 10
                        : 11,
                    tight
                        ? 8
                        : compact
                        ? 10
                        : 11,
                  ),
                  child: Center(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              height: tight
                                  ? 24
                                  : compact
                                  ? 26
                                  : 28,
                              width: tight
                                  ? 24
                                  : compact
                                  ? 26
                                  : 28,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  tight ? 10 : 11,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                icon,
                                size: tight
                                    ? 13
                                    : compact
                                    ? 14
                                    : 15,
                                color: accent,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              height: tight
                                  ? 20
                                  : compact
                                  ? 22
                                  : 24,
                              width: tight
                                  ? 20
                                  : compact
                                  ? 22
                                  : 24,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.58),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                color: SupervisorPalette.textMuted,
                                size: tight ? 11 : 12,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: tight ? 6 : 8),
                        Text(
                          eyebrow.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: accent,
                            fontSize: tight
                                ? 8.8
                                : compact
                                ? 9.2
                                : 9.6,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                        ),
                        SizedBox(
                          height: tight
                              ? 3
                              : compact
                              ? 3
                              : 4,
                        ),
                        SizedBox(
                          width: double.infinity,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              style: GoogleFonts.poppins(
                                color: SupervisorPalette.textPrimary,
                                fontSize: tight
                                    ? 10.8
                                    : compact
                                    ? 11.4
                                    : 11.9,
                                fontWeight: FontWeight.w700,
                                height: 1.18,
                              ),
                            ),
                          ),
                        ),
                      ],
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

class _HeroMicroBadge extends StatelessWidget {
  const _HeroMicroBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: SupervisorPalette.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 10.8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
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
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.54),
            Colors.white.withValues(alpha: 0.28),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: SupervisorPalette.primary),
          const SizedBox(width: 8),
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 11.5,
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
