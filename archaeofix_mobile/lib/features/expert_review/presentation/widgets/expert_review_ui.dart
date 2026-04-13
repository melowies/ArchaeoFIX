import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/router/app_routes.dart';
import '../../../home/presentation/widgets/supervisor_ui.dart';

class ExpertReviewPalette {
  static const canvas = Color(0xFFF5F0E9);
  static const surface = Color(0xFFFFFCF8);
  static const surfaceMuted = Color(0xFFF6EFE7);
  static const line = Color(0xFFE5D8CB);
  static const ink = Color(0xFF2F241D);
  static const inkMuted = Color(0xFF6E6156);
  static const sand = Color(0xFFEADCCF);
  static const sage = Color(0xFF7B8463);
  static const sageSurface = Color(0xFFE3E7D8);
  static const claySurface = Color(0xFFF2E1D5);
  static const terracottaSoft = Color(0xFFD88159);
  static const brick = Color(0xFFBC6C63);
  static const slate = Color(0xFF6E645B);
}

enum ExpertReviewRootTab { dashboard, queue, activity }

const kExpertReviewRootNavItems = <SupervisorBottomNavItemData>[
  SupervisorBottomNavItemData(
    label: 'Dashboard',
    icon: Icons.space_dashboard_rounded,
  ),
  SupervisorBottomNavItemData(label: 'Queue', icon: Icons.fact_check_rounded),
  SupervisorBottomNavItemData(
    label: 'Activity',
    icon: Icons.local_activity_outlined,
  ),
];

void navigateExpertReviewRoot(BuildContext context, ExpertReviewRootTab tab) {
  switch (tab) {
    case ExpertReviewRootTab.dashboard:
      context.go(AppRoutes.expertDashboard);
      return;
    case ExpertReviewRootTab.queue:
      context.go(AppRoutes.expertQueue);
      return;
    case ExpertReviewRootTab.activity:
      context.go(AppRoutes.expertActivity);
      return;
  }
}

class ExpertReviewBrandHeader extends StatelessWidget {
  const ExpertReviewBrandHeader({
    super.key,
    this.showSettingsButton = true,
    this.settingsRoute = AppRoutes.expertSettings,
  });

  static const _brandLogoAssetPath = 'assets/images/logo.png';

  final bool showSettingsButton;
  final String settingsRoute;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 24,
                  height: 30,
                  child: ClipRect(
                    child: Transform.scale(
                      scale: 1.8,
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
                ),
                const SizedBox(width: 8),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Archaeo',
                        style: GoogleFonts.poppins(
                          color: ExpertReviewPalette.ink,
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
          ),
          if (showSettingsButton)
            Positioned(
              right: 0,
              top: 4,
              bottom: 4,
              child: _ExpertReviewHeaderButton(settingsRoute: settingsRoute),
            ),
        ],
      ),
    );
  }
}

void handleExpertReviewClose(
  BuildContext context, {
  String fallbackRoute = AppRoutes.expertQueue,
}) {
  if (Navigator.of(context).canPop()) {
    context.pop();
    return;
  }

  context.go(fallbackRoute);
}

class ExpertReviewRootPageScaffold extends StatelessWidget {
  const ExpertReviewRootPageScaffold({
    super.key,
    required this.activeTab,
    required this.headerBuilder,
    required this.bodyBuilder,
    this.scrollable = true,
  });

  final ExpertReviewRootTab activeTab;
  final Widget Function(BuildContext context, bool compact) headerBuilder;
  final Widget Function(BuildContext context, bool compact) bodyBuilder;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Scaffold(
      backgroundColor: ExpertReviewPalette.canvas,
      extendBody: true,
      bottomNavigationBar: Container(
        color: Colors.transparent,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: SupervisorBottomNav(
            items: kExpertReviewRootNavItems,
            activeIndex: activeTab.index,
            onSelected: (index) {
              navigateExpertReviewRoot(
                context,
                ExpertReviewRootTab.values[index],
              );
            },
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            const Positioned.fill(child: _ExpertReviewBackdrop()),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 390;
                final horizontalPadding = constraints.maxWidth < 360
                    ? 18.0
                    : constraints.maxWidth < 430
                    ? 22.0
                    : 28.0;
                final topPadding = compact ? 10.0 : 14.0;
                final bottomPadding =
                    (scrollable
                        ? (compact ? 104.0 : 112.0)
                        : (compact ? 90.0 : 96.0)) +
                    bottomInset;
                final headerSpacing = compact ? 10.0 : 12.0;

                Widget buildContent() {
                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: scrollable
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                headerBuilder(context, compact),
                                SizedBox(height: headerSpacing),
                                bodyBuilder(context, compact),
                              ],
                            )
                          : SizedBox(
                              height:
                                  constraints.maxHeight -
                                  topPadding -
                                  bottomPadding,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  headerBuilder(context, compact),
                                  SizedBox(height: headerSpacing),
                                  Expanded(
                                    child: bodyBuilder(context, compact),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  );
                }

                if (scrollable) {
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      topPadding,
                      horizontalPadding,
                      bottomPadding,
                    ),
                    child: buildContent(),
                  );
                }

                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    topPadding,
                    horizontalPadding,
                    bottomPadding,
                  ),
                  child: buildContent(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class ExpertReviewDetailScaffold extends StatelessWidget {
  const ExpertReviewDetailScaffold({
    super.key,
    required this.title,
    required this.childrenBuilder,
    this.fallbackRoute = AppRoutes.expertQueue,
    this.footerBuilder,
  });

  final String title;
  final List<Widget> Function(BuildContext context, bool compact)
  childrenBuilder;
  final String fallbackRoute;
  final Widget Function(BuildContext context, bool compact)? footerBuilder;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ExpertReviewPalette.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: _ExpertReviewBackdrop()),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 390;
                final horizontalPadding = constraints.maxWidth < 360
                    ? 16.0
                    : constraints.maxWidth < 430
                    ? 24.0
                    : 32.0;
                final topPadding = compact ? 16.0 : 24.0;
                final bottomPadding = compact ? 24.0 : 32.0;

                final body = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SupervisorHeaderBar(
                      title: title,
                      onBackPressed: () {
                        handleExpertReviewClose(
                          context,
                          fallbackRoute: fallbackRoute,
                        );
                      },
                    ),
                    SizedBox(height: compact ? 12 : 14),
                    ...childrenBuilder(context, compact),
                  ],
                );

                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    topPadding,
                    horizontalPadding,
                    bottomPadding,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: footerBuilder == null
                          ? SingleChildScrollView(child: body)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.only(bottom: 14),
                                    child: body,
                                  ),
                                ),
                                SizedBox(height: compact ? 10 : 12),
                                footerBuilder!(context, compact),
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

class ExpertSummaryCard extends StatelessWidget {
  const ExpertSummaryCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.supportingText,
    this.dense = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? supportingText;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final iconSize = dense ? 14.0 : 18.0;
    final badgeSize = dense ? 30.0 : 38.0;
    final minHeight = dense ? 108.0 : 122.0;

    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.96),
            ExpertReviewPalette.surface.withValues(alpha: 0.92),
            accent.withValues(alpha: dense ? 0.08 : 0.10),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withValues(alpha: 0.16)),
        boxShadow: [
          BoxShadow(
            color: SupervisorPalette.shadow.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            Positioned(
              right: -22,
              top: -24,
              child: Container(
                width: dense ? 92 : 112,
                height: dense ? 92 : 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(alpha: 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(dense ? 14 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        height: badgeSize,
                        width: badgeSize,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(icon, size: iconSize, color: accent),
                      ),
                      const Spacer(),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: dense ? 10 : 12,
                          vertical: dense ? 6 : 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.76),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: ExpertReviewPalette.ink,
                            fontSize: dense ? 22 : 26,
                            fontWeight: FontWeight.w800,
                            height: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: dense ? 14 : 16),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: ExpertReviewPalette.ink,
                      fontSize: dense ? 12.6 : 13.8,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  if (supportingText != null &&
                      supportingText!.trim().isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      supportingText!,
                      maxLines: dense ? 3 : 4,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: ExpertReviewPalette.inkMuted,
                        fontSize: 10.6,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ExpertStatusChip extends StatelessWidget {
  const ExpertStatusChip({
    super.key,
    required this.status,
    this.compact = false,
  });

  final String status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final visual = expertStatusVisual(status);
    return _ExpertChip(
      label: visual.label,
      icon: visual.icon,
      foreground: visual.foreground,
      background: visual.background,
      compact: compact,
    );
  }
}

class ExpertPriorityChip extends StatelessWidget {
  const ExpertPriorityChip({
    super.key,
    required this.priority,
    this.compact = false,
  });

  final String priority;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final visual = expertPriorityVisual(priority);
    return _ExpertChip(
      label: visual.label,
      icon: visual.icon,
      foreground: visual.foreground,
      background: visual.background,
      compact: compact,
    );
  }
}

class _ExpertChip extends StatelessWidget {
  const _ExpertChip({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
    required this.compact,
  });

  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 6 : 7,
      ),
      decoration: BoxDecoration(
        color: background.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foreground.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 15, color: foreground),
          SizedBox(width: compact ? 5 : 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: foreground,
              fontSize: compact ? 10.8 : 12.0,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class ExpertActivityTile extends StatelessWidget {
  const ExpertActivityTile({
    super.key,
    required this.personName,
    required this.roleLabel,
    required this.relatedCode,
    required this.summary,
    required this.timestamp,
    required this.action,
    this.actionLabel,
    this.compact = false,
  });

  final String personName;
  final String roleLabel;
  final String relatedCode;
  final String summary;
  final String timestamp;
  final String action;
  final String? actionLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final visual = expertActionVisual(action);
    final effectiveRole = roleLabel.trim().isEmpty
        ? 'System'
        : roleLabel.trim();
    final effectivePerson = personName.trim().isEmpty
        ? 'System'
        : personName.trim();
    final effectiveAction = actionLabel?.trim().isNotEmpty == true
        ? actionLabel!.trim()
        : visual.label;
    final showRole = effectiveRole.isNotEmpty;
    final showCode = relatedCode.trim().isNotEmpty;
    final showTimestamp = timestamp.trim().isNotEmpty;
    final nameStyle = GoogleFonts.poppins(
      color: SupervisorPalette.textPrimary,
      fontSize: compact ? 11.4 : 12.8,
      fontWeight: FontWeight.w700,
      height: 1.2,
    );
    final roleStyle = GoogleFonts.poppins(
      color: SupervisorPalette.textMuted,
      fontSize: compact ? 9.8 : 10.6,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );

    if (compact) {
      final headline = showRole
          ? '$effectivePerson • $effectiveRole'
          : effectivePerson;

      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ExpertReviewPalette.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 28,
              width: 28,
              decoration: BoxDecoration(
                color: visual.background.withValues(alpha: 0.98),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(visual.icon, size: 14, color: visual.foreground),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: ExpertReviewPalette.ink,
                            fontSize: 10.8,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                          ),
                        ),
                      ),
                      if (showTimestamp) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            timestamp.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: GoogleFonts.poppins(
                              color: ExpertReviewPalette.inkMuted,
                              fontSize: 9.2,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    effectiveAction,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: visual.foreground,
                      fontSize: 10.0,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  if (summary.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: ExpertReviewPalette.inkMuted,
                        fontSize: 9.8,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                      ),
                    ),
                  ],
                  if (showCode) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.inventory_2_outlined,
                          size: 11,
                          color: ExpertReviewPalette.inkMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            relatedCode.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              color: ExpertReviewPalette.inkMuted,
                              fontSize: 9.6,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ExpertReviewPalette.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: compact ? 32 : 36,
            width: compact ? 32 : 36,
            decoration: BoxDecoration(
              color: visual.background.withValues(alpha: 0.98),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(
              visual.icon,
              size: compact ? 15 : 16,
              color: visual.foreground,
            ),
          ),
          SizedBox(width: compact ? 10 : 12),
          Expanded(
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
                            effectivePerson,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: nameStyle,
                          ),
                          if (showRole) ...[
                            const SizedBox(height: 4),
                            Text(
                              effectiveRole,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: roleStyle,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (showTimestamp) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: _ExpertActivityMetaPill(
                          icon: Icons.schedule_outlined,
                          label: timestamp.trim(),
                          compact: compact,
                          foreground: ExpertReviewPalette.inkMuted,
                          background: ExpertReviewPalette.surfaceMuted,
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: compact ? 8 : 12),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 8 : 10,
                    vertical: compact ? 5 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: visual.background.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    effectiveAction,
                    maxLines: compact ? 2 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: visual.foreground,
                      fontSize: compact ? 10.0 : 10.8,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
                if (summary.trim().isNotEmpty) ...[
                  SizedBox(height: compact ? 6 : 8),
                  Text(
                    summary,
                    maxLines: compact ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: ExpertReviewPalette.inkMuted,
                      fontSize: compact ? 10.4 : 11.2,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ],
                if (showCode) ...[
                  SizedBox(height: compact ? 6 : 8),
                  _ExpertActivityMetaPill(
                    icon: Icons.inventory_2_outlined,
                    label: relatedCode.trim(),
                    compact: compact,
                    foreground: ExpertReviewPalette.inkMuted,
                    background: ExpertReviewPalette.surfaceMuted,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpertActivityMetaPill extends StatelessWidget {
  const _ExpertActivityMetaPill({
    required this.icon,
    required this.label,
    required this.compact,
    this.foreground = SupervisorPalette.textPrimary,
    this.background = Colors.white,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 180 : 220),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 9 : 10,
          vertical: compact ? 6 : 7,
        ),
        decoration: BoxDecoration(
          color: background.withValues(alpha: 0.98),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ExpertReviewPalette.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 12 : 13, color: foreground),
            SizedBox(width: compact ? 5 : 6),
            Flexible(
              child: Text(
                label,
                maxLines: compact ? 2 : 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: foreground,
                  fontSize: compact ? 10.2 : 10.8,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpertReviewHeaderButton extends StatelessWidget {
  const _ExpertReviewHeaderButton({required this.settingsRoute});

  final String settingsRoute;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(settingsRoute),
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          height: 42,
          width: 42,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.96),
                ExpertReviewPalette.surface.withValues(alpha: 0.92),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
            boxShadow: [
              BoxShadow(
                color: SupervisorPalette.shadow.withValues(alpha: 0.08),
                blurRadius: 14,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(
            Icons.settings_outlined,
            color: ExpertReviewPalette.inkMuted,
            size: 18,
          ),
        ),
      ),
    );
  }
}

class _ExpertReviewBackdrop extends StatelessWidget {
  const _ExpertReviewBackdrop();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;

        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFFFFFBF7),
                      ExpertReviewPalette.canvas,
                      const Color(0xFFF0E7DD),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: -36,
              top: height * 0.08,
              child: _BackdropGlow(
                diameter: width < 390 ? 170 : 210,
                colors: [
                  SupervisorPalette.primary.withValues(alpha: 0.16),
                  Colors.transparent,
                ],
              ),
            ),
            Positioned(
              left: -28,
              top: height * 0.34,
              child: _BackdropGlow(
                diameter: width < 390 ? 150 : 188,
                colors: [
                  ExpertReviewPalette.sage.withValues(alpha: 0.14),
                  Colors.transparent,
                ],
              ),
            ),
            Positioned(
              right: width * 0.14,
              bottom: 72,
              child: _BackdropGlow(
                diameter: width < 390 ? 120 : 150,
                colors: [
                  const Color(0xFFE6D3C0).withValues(alpha: 0.46),
                  Colors.transparent,
                ],
              ),
            ),
            Positioned(
              left: 14,
              top: 18,
              child: Opacity(
                opacity: 0.22,
                child: Container(
                  width: 116,
                  height: 138,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: SupervisorPalette.primary.withValues(alpha: 0.28),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 18,
              top: height * 0.26,
              child: Opacity(
                opacity: 0.18,
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: ExpertReviewPalette.sage.withValues(alpha: 0.34),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BackdropGlow extends StatelessWidget {
  const _BackdropGlow({required this.diameter, required this.colors});

  final double diameter;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: colors),
      ),
    );
  }
}

class ExpertVisual {
  const ExpertVisual({
    required this.label,
    required this.foreground,
    required this.background,
    required this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData icon;
}

ExpertVisual expertStatusVisual(String status) {
  switch (status.trim().toLowerCase()) {
    case 'pending':
      return const ExpertVisual(
        label: 'Pending',
        foreground: SupervisorPalette.warning,
        background: SupervisorPalette.warningSurface,
        icon: Icons.schedule_rounded,
      );
    case 'in_review':
    case 'in review':
      return const ExpertVisual(
        label: 'In Review',
        foreground: SupervisorPalette.primary,
        background: ExpertReviewPalette.claySurface,
        icon: Icons.manage_search_rounded,
      );
    case 'matched':
      return const ExpertVisual(
        label: 'Matched',
        foreground: ExpertReviewPalette.sage,
        background: ExpertReviewPalette.sageSurface,
        icon: Icons.check_circle_outline_rounded,
      );
    case 'needs_attention':
    case 'needs attention':
      return const ExpertVisual(
        label: 'Needs Attention',
        foreground: SupervisorPalette.primaryDark,
        background: SupervisorPalette.mutedSurface,
        icon: Icons.priority_high_rounded,
      );
    default:
      return const ExpertVisual(
        label: 'Status',
        foreground: SupervisorPalette.textMuted,
        background: SupervisorPalette.mutedSurface,
        icon: Icons.info_outline_rounded,
      );
  }
}

ExpertVisual expertPriorityVisual(String priority) {
  switch (priority.trim().toLowerCase()) {
    case 'high':
      return const ExpertVisual(
        label: 'High Priority',
        foreground: SupervisorPalette.primaryDark,
        background: ExpertReviewPalette.claySurface,
        icon: Icons.whatshot_rounded,
      );
    case 'medium':
      return const ExpertVisual(
        label: 'Medium Priority',
        foreground: SupervisorPalette.warning,
        background: SupervisorPalette.warningSurface,
        icon: Icons.adjust_rounded,
      );
    default:
      return const ExpertVisual(
        label: 'Low Priority',
        foreground: ExpertReviewPalette.slate,
        background: SupervisorPalette.border,
        icon: Icons.circle_outlined,
      );
  }
}

ExpertVisual expertActionVisual(String action) {
  switch (action.trim().toLowerCase()) {
    case 'fragment_created':
    case 'created':
      return const ExpertVisual(
        label: 'Fragment Created',
        foreground: SupervisorPalette.primary,
        background: SupervisorPalette.border,
        icon: Icons.post_add_rounded,
      );
    case 'fragment_edited':
    case 'basic_info_updated':
    case 'location_updated':
      return const ExpertVisual(
        label: 'Fragment Edited',
        foreground: SupervisorPalette.warning,
        background: SupervisorPalette.warningSurface,
        icon: Icons.edit_outlined,
      );
    case 'draft_saved':
      return const ExpertVisual(
        label: 'Draft Saved',
        foreground: ExpertReviewPalette.slate,
        background: SupervisorPalette.mutedSurface,
        icon: Icons.save_outlined,
      );
    case 'submitted_for_review':
      return const ExpertVisual(
        label: 'Submitted for Review',
        foreground: SupervisorPalette.primary,
        background: ExpertReviewPalette.claySurface,
        icon: Icons.forward_to_inbox_rounded,
      );
    case 'note_added':
    case 'field_note_updated':
    case 'added_note':
      return const ExpertVisual(
        label: 'Added Note',
        foreground: SupervisorPalette.primary,
        background: SupervisorPalette.border,
        icon: Icons.edit_note_rounded,
      );
    case 'photo_uploaded':
    case 'photo_added':
      return const ExpertVisual(
        label: 'Photo Uploaded',
        foreground: SupervisorPalette.warning,
        background: SupervisorPalette.warningSurface,
        icon: Icons.add_a_photo_outlined,
      );
    case 'photo_removed':
      return const ExpertVisual(
        label: 'Photo Removed',
        foreground: SupervisorPalette.primaryDark,
        background: ExpertReviewPalette.claySurface,
        icon: Icons.photo_outlined,
      );
    case 'photos_reordered':
      return const ExpertVisual(
        label: 'Photos Reordered',
        foreground: ExpertReviewPalette.sage,
        background: ExpertReviewPalette.sageSurface,
        icon: Icons.swap_vert_rounded,
      );
    case 'unit_assignment_updated':
      return const ExpertVisual(
        label: 'Unit Work Updated',
        foreground: ExpertReviewPalette.sage,
        background: ExpertReviewPalette.sageSurface,
        icon: Icons.update_rounded,
      );
    case 'approved_match':
    case 'match_approved':
      return const ExpertVisual(
        label: 'Approved Match',
        foreground: ExpertReviewPalette.sage,
        background: ExpertReviewPalette.sageSurface,
        icon: Icons.check_circle_rounded,
      );
    case 'rejected_match':
    case 'match_rejected':
      return const ExpertVisual(
        label: 'Rejected Match',
        foreground: SupervisorPalette.primaryDark,
        background: ExpertReviewPalette.claySurface,
        icon: Icons.cancel_outlined,
      );
    case 'requested_review':
    case 'more_review_requested':
      return const ExpertVisual(
        label: 'Requested Review',
        foreground: SupervisorPalette.warning,
        background: SupervisorPalette.warningSurface,
        icon: Icons.rate_review_outlined,
      );
    case 'expert_surfaced':
      return const ExpertVisual(
        label: 'Expert Surfaced',
        foreground: ExpertReviewPalette.sage,
        background: ExpertReviewPalette.sageSurface,
        icon: Icons.travel_explore_rounded,
      );
    case 'reopened_review':
      return const ExpertVisual(
        label: 'Reopened Review',
        foreground: SupervisorPalette.primaryDark,
        background: ExpertReviewPalette.claySurface,
        icon: Icons.restart_alt_rounded,
      );
    case 'finalized':
      return const ExpertVisual(
        label: 'Finalized',
        foreground: ExpertReviewPalette.sage,
        background: ExpertReviewPalette.sageSurface,
        icon: Icons.task_alt_rounded,
      );
    default:
      return const ExpertVisual(
        label: 'Activity',
        foreground: SupervisorPalette.textMuted,
        background: SupervisorPalette.mutedSurface,
        icon: Icons.local_activity_outlined,
      );
  }
}
