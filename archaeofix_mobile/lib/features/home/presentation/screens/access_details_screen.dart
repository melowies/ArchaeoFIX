import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../auth/providers/auth_provider.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class AccessDetailsPage extends StatefulWidget {
  const AccessDetailsPage({super.key});

  @override
  State<AccessDetailsPage> createState() => _AccessDetailsPageState();
}

class _AccessDetailsPageState extends State<AccessDetailsPage> {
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
    final currentUser = context.watch<AuthProvider>().currentUser;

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
                      label: 'Loading access details...',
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
                      message: 'No access details were returned by the server.',
                      onRetry: _refresh,
                    ),
                  );
                }

                final permissions = _permissionLabels(settings.permissions);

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
                                    title: 'Access Details',
                                    onBackPressed: () => context.pop(),
                                  ),
                                  SizedBox(height: compact ? 18 : 20),
                                  Text(
                                    'Review the authenticated site context, permit status, and the permissions currently granted by your supervisor membership.',
                                    style: GoogleFonts.poppins(
                                      color: SupervisorPalette.textMuted,
                                      fontSize: compact ? 12.4 : 12.9,
                                      fontWeight: FontWeight.w500,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  SupervisorSurfaceCard(
                                    child: Column(
                                      children: [
                                        _AccessRow(
                                          icon: Icons
                                              .admin_panel_settings_outlined,
                                          label: 'Role',
                                          value: settings
                                              .activeMembership
                                              .roleLabel,
                                        ),
                                        const _CardDivider(),
                                        _AccessRow(
                                          icon: Icons.mail_outline_rounded,
                                          label: 'Signed In As',
                                          value:
                                              currentUser?.email ??
                                              'Authenticated user',
                                        ),
                                        const _CardDivider(),
                                        _AccessRow(
                                          icon: Icons.place_outlined,
                                          label: 'Active Site',
                                          value: settings.site.name,
                                        ),
                                        const _CardDivider(),
                                        _AccessRow(
                                          icon: Icons.verified_outlined,
                                          label: 'Membership Status',
                                          badgeStatus: settings.site.status,
                                          badgeLabel: settings.site.statusLabel,
                                        ),
                                        const _CardDivider(),
                                        _AccessRow(
                                          icon: Icons.description_outlined,
                                          label: 'Permit Status',
                                          badgeStatus: settings.permit.status,
                                          badgeLabel:
                                              settings.permit.statusLabel,
                                        ),
                                        const _CardDivider(),
                                        _AccessRow(
                                          icon: Icons.event_available_outlined,
                                          label: 'Permit Valid Until',
                                          value: formatSupervisorDate(
                                            settings.permit.permitEndDate,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const SupervisorSectionLabel(
                                    title: 'Current Permissions',
                                  ),
                                  const SizedBox(height: 8),
                                  SupervisorSurfaceCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _accessScopeSummary(settings),
                                          style: GoogleFonts.poppins(
                                            color: SupervisorPalette.textMuted,
                                            fontSize: 12.4,
                                            fontWeight: FontWeight.w500,
                                            height: 1.45,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        if (permissions.isEmpty)
                                          const SupervisorEmptyState(
                                            title: 'No active permissions',
                                            message:
                                                'This site context is currently read-only.',
                                            icon: Icons.lock_outline_rounded,
                                          )
                                        else
                                          ...permissions.map(
                                            (label) => Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 10,
                                              ),
                                              child: _PermissionTile(
                                                label: label,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  SupervisorSurfaceCard(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 38,
                                          width: 38,
                                          decoration: BoxDecoration(
                                            color: SupervisorPalette.border
                                                .withValues(alpha: 0.95),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Icon(
                                            Icons.info_outline_rounded,
                                            size: 18,
                                            color: SupervisorPalette.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            'Access changes automatically with your active site membership and permit state. Switching sites or updating permit status refreshes this context.',
                                            style: GoogleFonts.poppins(
                                              color:
                                                  SupervisorPalette.textMuted,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                              height: 1.5,
                                            ),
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

class _AccessRow extends StatelessWidget {
  const _AccessRow({
    required this.icon,
    required this.label,
    this.value,
    this.badgeStatus,
    this.badgeLabel,
  });

  final IconData icon;
  final String label;
  final String? value;
  final String? badgeStatus;
  final String? badgeLabel;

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
                if (badgeStatus != null && badgeLabel != null)
                  SupervisorStatusChip(status: badgeStatus!, label: badgeLabel!)
                else
                  Text(
                    value ?? 'Not available',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 13.2,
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

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.36),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.84)),
      ),
      child: Row(
        children: [
          Container(
            height: 28,
            width: 28,
            decoration: BoxDecoration(
              color: SupervisorPalette.border.withValues(alpha: 0.95),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.check_rounded,
              size: 16,
              color: SupervisorPalette.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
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

List<String> _permissionLabels(SitePermissions permissions) {
  final labels = <String>[];
  if (permissions.canSwitchSite) {
    labels.add('Switch active excavation site');
  }
  if (permissions.canManageTeam) {
    labels.add('Manage live team memberships');
  }
  if (permissions.canInviteMembers) {
    labels.add('Create site invitations for staff and experts');
  }
  if (permissions.canManageUnits) {
    labels.add('Update excavation units and member assignments');
  }
  if (permissions.canUploadPermit) {
    labels.add('Upload updated permit documents');
  }
  if (permissions.canRequestPermitRenewal) {
    labels.add('Request permit renewal through the backend workflow');
  }
  return labels;
}

String _accessScopeSummary(SiteSettingsData settings) {
  final role = settings.activeMembership.roleLabel;
  final site = settings.site.name;
  final permitStatus = settings.permit.statusLabel.toLowerCase();
  return '$role access is currently scoped to $site, with permit context marked as $permitStatus.';
}
