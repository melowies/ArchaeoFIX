import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class SiteSettingsPage extends StatefulWidget {
  const SiteSettingsPage({super.key});

  @override
  State<SiteSettingsPage> createState() => _SiteSettingsPageState();
}

class _SiteSettingsPageState extends State<SiteSettingsPage> {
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
    final future = _load();
    setState(() => _future = future);
    await future;
  }

  Future<void> _openAndRefresh(String route) async {
    await context.push(route);
    if (mounted) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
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
                      label: 'Loading site settings...',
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
                      message: 'No site settings were returned by the server.',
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
                                    title: 'Site Settings',
                                    onBackPressed: () => context.pop(),
                                  ),
                                  SizedBox(height: compact ? 18 : 20),
                                  Text(
                                    'Review live site details, permit status, and administrative actions.',
                                    style: GoogleFonts.poppins(
                                      color: SupervisorPalette.textMuted,
                                      fontSize: compact ? 12.4 : 12.9,
                                      fontWeight: FontWeight.w500,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  _InfoCard(data: data),
                                  const SizedBox(height: 14),
                                  _PermitCard(data: data),
                                  const SizedBox(height: 14),
                                  _ActionsCard(
                                    canUpload: data.permissions.canUploadPermit,
                                    canViewDocument:
                                        data.permit.permitFileUrl != null,
                                    canRenew: data
                                        .permissions
                                        .canRequestPermitRenewal,
                                    onUploadPermit: () => _openAndRefresh(
                                      AppRoutes.uploadNewPermit,
                                    ),
                                    onViewPermitDocument: () => _openAndRefresh(
                                      AppRoutes.viewPermitDocument,
                                    ),
                                    onRequestPermitRenewal: () =>
                                        _openAndRefresh(
                                          AppRoutes.requestPermitRenewal,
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

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.data});

  final SiteSettingsData data;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Site Information',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 15.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          _Row(label: 'Site Name', value: data.site.name),
          _Row(label: 'Site Code', value: data.site.siteCode),
          _Row(
            label: 'Supervisor Role',
            value: data.activeMembership.roleLabel,
          ),
          _Row(label: 'Site Status', value: data.site.statusLabel),
        ],
      ),
    );
  }
}

class _PermitCard extends StatelessWidget {
  const _PermitCard({required this.data});

  final SiteSettingsData data;

  @override
  Widget build(BuildContext context) {
    final renewal = data.permit.latestRenewalRequest;
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current Permit',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 15.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          _Row(label: 'Permit Number', value: data.permit.permitNumber),
          _Row(
            label: 'Permit Start',
            value: formatSupervisorDate(data.permit.permitStartDate),
          ),
          _Row(
            label: 'Permit End',
            value: formatSupervisorDate(data.permit.permitEndDate),
          ),
          _Row(label: 'Permit Status', value: data.permit.statusLabel),
          if (renewal != null)
            _Row(
              label: 'Latest Renewal',
              value:
                  '${renewal.statusLabel} on ${formatSupervisorDate(renewal.createdAt)}',
            ),
        ],
      ),
    );
  }
}

class _ActionsCard extends StatelessWidget {
  const _ActionsCard({
    required this.canUpload,
    required this.canViewDocument,
    required this.canRenew,
    required this.onUploadPermit,
    required this.onViewPermitDocument,
    required this.onRequestPermitRenewal,
  });

  final bool canUpload;
  final bool canViewDocument;
  final bool canRenew;
  final VoidCallback onUploadPermit;
  final VoidCallback onViewPermitDocument;
  final VoidCallback onRequestPermitRenewal;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        children: [
          _ActionRow(
            icon: Icons.upload_file_outlined,
            label: 'Upload New Permit',
            onTap: canUpload ? onUploadPermit : null,
          ),
          const SizedBox(height: 10),
          _ActionRow(
            icon: Icons.description_outlined,
            label: 'View Permit Document',
            onTap: canViewDocument ? onViewPermitDocument : null,
          ),
          const SizedBox(height: 10),
          _ActionRow(
            icon: Icons.update_outlined,
            label: 'Request Permit Renewal',
            onTap: canRenew ? onRequestPermitRenewal : null,
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textPrimary,
                fontSize: 13.2,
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

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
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
      ),
    );
  }
}
