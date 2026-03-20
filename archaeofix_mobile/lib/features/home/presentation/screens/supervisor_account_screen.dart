import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/providers/auth_provider.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class SupervisorAccountPage extends StatefulWidget {
  const SupervisorAccountPage({super.key});

  @override
  State<SupervisorAccountPage> createState() => _SupervisorAccountPageState();
}

class _SupervisorAccountPageState extends State<SupervisorAccountPage> {
  late Future<SiteSettingsData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<SiteSettingsData> _load() {
    return context.read<SupervisorRepository>().fetchSettings();
  }

  Future<void> _refresh() async {
    await context.read<AuthProvider>().refreshCurrentUser();
    if (!mounted) {
      return;
    }

    final future = _load();
    setState(() => _future = future);
    await future;
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;

    return Scaffold(
      backgroundColor: SupervisorPalette.background,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: SupervisorBackdrop()),
            FutureBuilder<SiteSettingsData>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: SupervisorAsyncLoading(
                      label: 'Loading account details...',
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

                final settings = snapshot.data;
                if (settings == null) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message:
                          'No account details were returned by the server.',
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
                      final displayName = user?.displayName ?? 'Supervisor';
                      final displayEmail = user?.email ?? 'Not available';

                      return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          compact ? 12 : 16,
                          horizontalPadding,
                          24,
                        ),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SupervisorHeaderBar(
                                    title: 'Supervisor Account',
                                    onBackPressed: () => context.pop(),
                                  ),
                                  SizedBox(height: compact ? 18 : 20),
                                  Text(
                                    'Review your current identity, site membership, and supervisor access from the authenticated session.',
                                    style: GoogleFonts.poppins(
                                      color: SupervisorPalette.textMuted,
                                      fontSize: compact ? 12.4 : 12.9,
                                      fontWeight: FontWeight.w500,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  _HeroCard(
                                    displayName: displayName,
                                    roleLabel:
                                        settings.activeMembership.roleLabel,
                                    activeSiteName: settings.site.name,
                                    siteStatus: settings.site.status,
                                    siteStatusLabel: settings.site.statusLabel,
                                  ),
                                  const SizedBox(height: 14),
                                  const SupervisorSectionLabel(
                                    title: 'Account Overview',
                                  ),
                                  const SizedBox(height: 8),
                                  SupervisorSurfaceCard(
                                    child: Column(
                                      children: [
                                        _InfoRow(
                                          icon: Icons.mail_outline_rounded,
                                          label: 'Email',
                                          value: displayEmail,
                                        ),
                                        const _CardDivider(),
                                        _InfoRow(
                                          icon: Icons.place_outlined,
                                          label: 'Active Site',
                                          value: settings.site.name,
                                        ),
                                        const _CardDivider(),
                                        _InfoRow(
                                          icon: Icons.badge_outlined,
                                          label: 'Current Role',
                                          value: settings
                                              .activeMembership
                                              .roleLabel,
                                        ),
                                        const _CardDivider(),
                                        _InfoRow(
                                          icon: Icons.assignment_outlined,
                                          label: 'Assignment',
                                          value: _fallback(
                                            settings
                                                .activeMembership
                                                .assignmentLabel,
                                          ),
                                        ),
                                        const _CardDivider(),
                                        _InfoRow(
                                          icon: Icons.info_outline_rounded,
                                          label: 'Permit Context',
                                          value: settings
                                              .activeMembership
                                              .permitInfo,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const SupervisorSectionLabel(
                                    title: 'Account Actions',
                                  ),
                                  const SizedBox(height: 8),
                                  SupervisorSurfaceCard(
                                    child: Column(
                                      children: [
                                        _ActionTile(
                                          icon: Icons.lock_outline_rounded,
                                          label: 'Change Password',
                                          onTap: () => context.push(
                                            AppRoutes.changePassword,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        _ActionTile(
                                          icon: Icons.verified_user_outlined,
                                          label: 'View Access Details',
                                          onTap: () => context.push(
                                            AppRoutes.accessDetails,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Center(
                                    child: SupervisorTextButton(
                                      label: 'Back',
                                      onPressed: () => context.pop(),
                                    ),
                                  ),
                                ],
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
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.displayName,
    required this.roleLabel,
    required this.activeSiteName,
    required this.siteStatus,
    required this.siteStatusLabel,
  });

  final String displayName;
  final String roleLabel;
  final String activeSiteName;
  final String siteStatus;
  final String siteStatusLabel;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 74,
                width: 74,
                decoration: BoxDecoration(
                  color: SupervisorPalette.border.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(24),
                ),
                alignment: Alignment.center,
                child: Text(
                  _initialsFor(displayName),
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.primary,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textPrimary,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        height: 1.08,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      roleLabel,
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SupervisorStatusChip(
                      status: siteStatus,
                      label: siteStatusLabel,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.34),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
            ),
            child: Row(
              children: [
                Container(
                  height: 32,
                  width: 32,
                  decoration: BoxDecoration(
                    color: SupervisorPalette.border.withValues(alpha: 0.95),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.place_outlined,
                    size: 16,
                    color: SupervisorPalette.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    activeSiteName,
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 13.1,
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
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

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
              color: SupervisorPalette.border.withValues(alpha: 0.95),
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
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.3,
                    fontWeight: FontWeight.w600,
                    height: 1.38,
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

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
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
                child: Icon(icon, size: 18, color: SupervisorPalette.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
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

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      color: SupervisorPalette.border.withValues(alpha: 0.88),
    );
  }
}

String _fallback(String value, {String fallback = 'Not available'}) {
  return value.trim().isEmpty ? fallback : value;
}

String _initialsFor(String value) {
  final parts = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) {
    return 'AF';
  }
  return parts.take(2).map((part) => part[0].toUpperCase()).join();
}
