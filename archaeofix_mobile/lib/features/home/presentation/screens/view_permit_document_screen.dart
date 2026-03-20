import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class ViewPermitDocumentPage extends StatefulWidget {
  const ViewPermitDocumentPage({super.key});

  @override
  State<ViewPermitDocumentPage> createState() => _ViewPermitDocumentPageState();
}

class _ViewPermitDocumentPageState extends State<ViewPermitDocumentPage> {
  late Future<SiteSettingsData> _future;
  bool _isOpening = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<SiteSettingsData> _load() {
    return context.read<SupervisorRepository>().fetchSettings();
  }

  Future<void> _openDocument(String permitFileUrl) async {
    setState(() => _isOpening = true);
    try {
      final uri = Uri.tryParse(permitFileUrl);
      if (uri == null) {
        throw Exception('The permit file URL is invalid.');
      }

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw Exception('Unable to open the permit document on this device.');
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) {
        setState(() => _isOpening = false);
      }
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
                      label: 'Loading permit document...',
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message: snapshot.error.toString(),
                      onRetry: () {
                        final future = _load();
                        setState(() => _future = future);
                      },
                    ),
                  );
                }

                final settings = snapshot.data;
                if (settings == null) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message:
                          'No permit document information was returned by the server.',
                      onRetry: () {
                        final future = _load();
                        setState(() => _future = future);
                      },
                    ),
                  );
                }

                final permitFileUrl = settings.permit.permitFileUrl;
                final fileName = _fileNameForUrl(permitFileUrl);

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 390;
                    final horizontalPadding = constraints.maxWidth < 360
                        ? 18.0
                        : constraints.maxWidth < 430
                        ? 22.0
                        : 28.0;

                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        compact ? 12 : 16,
                        horizontalPadding,
                        24,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SupervisorHeaderBar(
                                title: 'Permit Document',
                                onBackPressed: () => context.pop(),
                              ),
                              SizedBox(height: compact ? 18 : 20),
                              Text(
                                'Current Permit File',
                                style: GoogleFonts.poppins(
                                  color: SupervisorPalette.textPrimary,
                                  fontSize: compact ? 24 : 27,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Review the current permit metadata and open the backend-served document for the active site.',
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
                                    _MetadataRow(
                                      icon: Icons.badge_outlined,
                                      label: 'Permit Number',
                                      value: _fallback(
                                        settings.permit.permitNumber,
                                      ),
                                    ),
                                    const _CardDivider(),
                                    _MetadataRow(
                                      icon: Icons.event_available_outlined,
                                      label: 'Valid Until',
                                      value: formatSupervisorDate(
                                        settings.permit.permitEndDate,
                                      ),
                                    ),
                                    const _CardDivider(),
                                    _MetadataRow(
                                      icon: Icons.verified_outlined,
                                      label: 'Status',
                                      badgeStatus: settings.permit.status,
                                      badgeLabel: settings.permit.statusLabel,
                                    ),
                                    const _CardDivider(),
                                    _MetadataRow(
                                      icon: Icons.link_rounded,
                                      label: 'Document',
                                      value: fileName,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              if (permitFileUrl == null)
                                const SupervisorEmptyState(
                                  title: 'No permit document attached',
                                  message:
                                      'Upload a permit file from site settings to make it available here.',
                                  icon: Icons.description_outlined,
                                )
                              else
                                SupervisorSurfaceCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            height: 40,
                                            width: 40,
                                            decoration: BoxDecoration(
                                              color: SupervisorPalette.border
                                                  .withValues(alpha: 0.95),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            alignment: Alignment.center,
                                            child: const Icon(
                                              Icons.description_outlined,
                                              size: 18,
                                              color: SupervisorPalette.primary,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  fileName,
                                                  style: GoogleFonts.poppins(
                                                    color: SupervisorPalette
                                                        .textPrimary,
                                                    fontSize: 13.8,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  'This file is served by the backend permit endpoint and can be opened in an external viewer.',
                                                  style: GoogleFonts.poppins(
                                                    color: SupervisorPalette
                                                        .textMuted,
                                                    fontSize: 11.8,
                                                    fontWeight: FontWeight.w500,
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.fromLTRB(
                                          18,
                                          20,
                                          18,
                                          20,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.34,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: 0.88,
                                            ),
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            Container(
                                              height: 64,
                                              width: 64,
                                              decoration: BoxDecoration(
                                                color: SupervisorPalette.border
                                                    .withValues(alpha: 0.95),
                                                shape: BoxShape.circle,
                                              ),
                                              alignment: Alignment.center,
                                              child: const Icon(
                                                Icons
                                                    .insert_drive_file_outlined,
                                                size: 32,
                                                color:
                                                    SupervisorPalette.primary,
                                              ),
                                            ),
                                            const SizedBox(height: 14),
                                            Text(
                                              fileName,
                                              textAlign: TextAlign.center,
                                              style: GoogleFonts.poppins(
                                                color: SupervisorPalette
                                                    .textPrimary,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              'Open the live document to inspect the uploaded permit in your device viewer.',
                                              textAlign: TextAlign.center,
                                              style: GoogleFonts.poppins(
                                                color:
                                                    SupervisorPalette.textMuted,
                                                fontSize: 12.1,
                                                fontWeight: FontWeight.w500,
                                                height: 1.45,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      SupervisorPrimaryButton(
                                        label: _isOpening
                                            ? 'Opening Document...'
                                            : 'Open Permit Document',
                                        icon: Icons.open_in_new_rounded,
                                        onPressed: _isOpening
                                            ? null
                                            : () =>
                                                  _openDocument(permitFileUrl),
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

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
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

String _fileNameForUrl(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'No file uploaded';
  }

  final uri = Uri.tryParse(value);
  final segments = uri?.pathSegments ?? const <String>[];
  if (segments.isNotEmpty) {
    return segments.last;
  }
  return value;
}

String _fallback(String value, {String fallback = 'Not available'}) {
  return value.trim().isEmpty ? fallback : value;
}
