import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/router/app_routes.dart';
import 'supervisor_ui.dart';

enum FieldStaffRootTab { home, records, units }

const kFieldStaffRootNavItems = <SupervisorBottomNavItemData>[
  SupervisorBottomNavItemData(label: 'Home', icon: Icons.home_rounded),
  SupervisorBottomNavItemData(
    label: 'Records',
    icon: Icons.inventory_2_rounded,
  ),
  SupervisorBottomNavItemData(label: 'Units', icon: Icons.grid_view_rounded),
];

void navigateFieldStaffRoot(BuildContext context, FieldStaffRootTab tab) {
  switch (tab) {
    case FieldStaffRootTab.home:
      context.go(AppRoutes.home);
      return;
    case FieldStaffRootTab.records:
      context.go(AppRoutes.fieldRecords);
      return;
    case FieldStaffRootTab.units:
      context.go(AppRoutes.fieldUnits);
      return;
  }
}

class FieldStaffRootPageScaffold extends StatelessWidget {
  const FieldStaffRootPageScaffold({
    super.key,
    required this.activeTab,
    required this.headerBuilder,
    required this.bodyBuilder,
    this.scrollable = true,
  });

  final FieldStaffRootTab activeTab;
  final Widget Function(BuildContext context, bool compact) headerBuilder;
  final Widget Function(BuildContext context, bool compact) bodyBuilder;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SupervisorPalette.background,
      extendBody: true,
      bottomNavigationBar: Container(
        color: Colors.transparent,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: SupervisorBottomNav(
            items: kFieldStaffRootNavItems,
            activeIndex: activeTab.index,
            onSelected: (index) {
              navigateFieldStaffRoot(context, FieldStaffRootTab.values[index]);
            },
          ),
        ),
      ),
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

                final headerSpacing = compact ? 14.0 : 16.0;
                final topPadding = compact ? 14.0 : 18.0;
                final bottomPadding = scrollable
                    ? (compact ? 18.0 : 22.0)
                    : (compact ? 102.0 : 110.0);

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

class FieldStaffDetailScaffold extends StatelessWidget {
  const FieldStaffDetailScaffold({
    super.key,
    required this.title,
    required this.childrenBuilder,
    this.fallbackRoute = AppRoutes.home,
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
      backgroundColor: SupervisorPalette.background,
      body: SafeArea(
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
                final topPadding = compact ? 16.0 : 18.0;
                final bottomPadding = compact ? 18.0 : 24.0;

                if (footerBuilder != null) {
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
                        child: SizedBox(
                          height:
                              constraints.maxHeight -
                              topPadding -
                              bottomPadding,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SupervisorHeaderBar(
                                title: title,
                                onBackPressed: () {
                                  handleFieldStaffClose(
                                    context,
                                    fallbackRoute: fallbackRoute,
                                  );
                                },
                              ),
                              SizedBox(height: compact ? 14 : 16),
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: childrenBuilder(context, compact),
                                  ),
                                ),
                              ),
                              SizedBox(height: compact ? 10 : 12),
                              footerBuilder!(context, compact),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    topPadding,
                    horizontalPadding,
                    bottomPadding,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SupervisorHeaderBar(
                            title: title,
                            onBackPressed: () {
                              handleFieldStaffClose(
                                context,
                                fallbackRoute: fallbackRoute,
                              );
                            },
                          ),
                          SizedBox(height: compact ? 14 : 16),
                          ...childrenBuilder(context, compact),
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

class FieldStaffBrandHeader extends StatelessWidget {
  const FieldStaffBrandHeader({
    super.key,
    this.showSettingsButton = true,
    this.settingsRoute = AppRoutes.settingsAccount,
  });

  static const _brandLogoAssetPath = 'assets/images/logo.png';
  final bool showSettingsButton;
  final String settingsRoute;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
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
                  ),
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
            ),
          ),
          if (showSettingsButton)
            Positioned(
              right: 0,
              top: 4,
              bottom: 4,
              child: FieldStaffSettingsButton(settingsRoute: settingsRoute),
            ),
        ],
      ),
    );
  }
}

class FieldStaffPageHeader extends StatelessWidget {
  const FieldStaffPageHeader({
    super.key,
    required this.title,
    this.showSettingsButton = true,
    this.settingsRoute = AppRoutes.settingsAccount,
  });

  final String title;
  final bool showSettingsButton;
  final String settingsRoute;

  @override
  Widget build(BuildContext context) {
    return SupervisorHeaderBar(
      title: title,
      trailing: showSettingsButton
          ? FieldStaffSettingsButton(settingsRoute: settingsRoute)
          : null,
    );
  }
}

class FieldStaffSettingsButton extends StatelessWidget {
  const FieldStaffSettingsButton({
    super.key,
    this.settingsRoute = AppRoutes.settingsAccount,
  });

  final String settingsRoute;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(settingsRoute),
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
    );
  }
}

class FieldStaffInfoPill extends StatelessWidget {
  const FieldStaffInfoPill({
    super.key,
    required this.icon,
    required this.label,
  });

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

class FieldStaffStatPill extends StatelessWidget {
  const FieldStaffStatPill({
    super.key,
    required this.label,
    required this.value,
  });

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

class FieldStaffMetricCard extends StatelessWidget {
  const FieldStaffMetricCard({
    super.key,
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
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 84),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 30,
              width: 30,
              decoration: BoxDecoration(
                color: SupervisorPalette.border.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 17, color: SupervisorPalette.primary),
            ),
            const SizedBox(height: 10),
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
                color: SupervisorPalette.textPrimary,
                fontSize: 11.4,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FieldStaffActionCard extends StatelessWidget {
  const FieldStaffActionCard({
    super.key,
    required this.icon,
    required this.label,
    this.note,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasNote = note != null && note!.trim().isNotEmpty;
    return SupervisorSurfaceCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: hasNote ? 116 : 88),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: hasNote
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Container(
                        height: 34,
                        width: 34,
                        decoration: BoxDecoration(
                          color: SupervisorPalette.border.withValues(
                            alpha: 0.95,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          icon,
                          size: 18,
                          color: SupervisorPalette.primary,
                        ),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: SupervisorPalette.textMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 12.6,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  if (hasNote) ...[
                    const SizedBox(height: 5),
                    Text(
                      note!.trim(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textMuted,
                        fontSize: 11.4,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FieldStaffUnitCard extends StatelessWidget {
  const FieldStaffUnitCard({
    super.key,
    required this.unitCode,
    required this.unitLabel,
    required this.status,
    required this.note,
    this.meta,
    required this.onTap,
  });

  final String unitCode;
  final String unitLabel;
  final String status;
  final String note;
  final String? meta;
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
                            unitCode,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.primary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            unitLabel,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 14.4,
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
                        SupervisorStatusChip(status: status),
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
                Text(
                  note,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    height: 1.45,
                  ),
                ),
                if (meta != null && meta!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  FieldStaffInfoPill(
                    icon: Icons.inventory_2_outlined,
                    label: meta!.trim(),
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

class FieldStaffActivityRow extends StatelessWidget {
  const FieldStaffActivityRow({
    super.key,
    required this.icon,
    required this.label,
    required this.timestamp,
  });

  final IconData icon;
  final String label;
  final String timestamp;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: SupervisorPalette.border.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: SupervisorPalette.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  timestamp,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.4,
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

void handleFieldStaffClose(
  BuildContext context, {
  String fallbackRoute = AppRoutes.home,
}) {
  if (Navigator.of(context).canPop()) {
    context.pop();
    return;
  }

  context.go(fallbackRoute);
}
