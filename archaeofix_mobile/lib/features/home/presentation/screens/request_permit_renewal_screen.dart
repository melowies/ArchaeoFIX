import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../auth/providers/auth_provider.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class RequestPermitRenewalPage extends StatefulWidget {
  const RequestPermitRenewalPage({super.key});

  @override
  State<RequestPermitRenewalPage> createState() =>
      _RequestPermitRenewalPageState();
}

class _RequestPermitRenewalPageState extends State<RequestPermitRenewalPage> {
  final _noteController = TextEditingController();

  late Future<SiteSettingsData> _future;
  PlatformFile? _selectedFile;
  bool _isSubmitting = false;
  bool _isSuccess = false;
  PermitRenewalMutationResult? _result;

  String? _noteError;
  String? _submissionError;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<SiteSettingsData> _load() {
    return context.read<SupervisorRepository>().fetchSettings();
  }

  Future<void> _pickSupportingFile() async {
    FocusScope.of(context).unfocus();
    final result = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
    );

    final files = result?.files;
    if (files == null || files.isEmpty) {
      return;
    }

    setState(() {
      _selectedFile = files.first;
      _submissionError = null;
    });
  }

  Future<void> _submit(SiteSettingsData settings) async {
    FocusScope.of(context).unfocus();

    if (!settings.permissions.canRequestPermitRenewal) {
      setState(() {
        _submissionError =
            'Permit renewal is not available for the current site status.';
      });
      return;
    }

    final hasPendingRenewal =
        settings.permit.latestRenewalRequest?.status.toLowerCase() == 'pending';
    if (hasPendingRenewal) {
      setState(() {
        _submissionError =
            'A pending renewal request already exists for this site.';
      });
      return;
    }

    final note = _noteController.text.trim();
    final noteError = note.isEmpty
        ? 'Enter a short renewal note or reason.'
        : null;

    setState(() {
      _noteError = noteError;
      _submissionError = null;
    });

    if (noteError != null) {
      return;
    }

    final repository = context.read<SupervisorRepository>();
    final authProvider = context.read<AuthProvider>();
    setState(() => _isSubmitting = true);

    try {
      final result = await repository.requestPermitRenewal(
        note: note,
        supportingFile: _selectedFile,
      );
      await authProvider.refreshCurrentUser();

      if (!mounted) {
        return;
      }

      setState(() {
        _result = result;
        _isSuccess = true;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _submissionError = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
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
                      label: 'Loading permit renewal data...',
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

                final settings = _result?.settings ?? snapshot.data;
                if (settings == null) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message:
                          'No permit renewal context was returned by the server.',
                      onRetry: () {
                        final future = _load();
                        setState(() => _future = future);
                      },
                    ),
                  );
                }

                final latestRenewal = settings.permit.latestRenewalRequest;
                final hasPendingRenewal =
                    latestRenewal?.status.toLowerCase() == 'pending';

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 390;
                    final horizontalPadding = constraints.maxWidth < 360
                        ? 18.0
                        : constraints.maxWidth < 430
                        ? 22.0
                        : 28.0;

                    return SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        compact ? 12 : 16,
                        horizontalPadding,
                        24 + MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SupervisorHeaderBar(
                                title: 'Request Permit Renewal',
                                onBackPressed: () => context.pop(),
                              ),
                              SizedBox(height: compact ? 18 : 20),
                              Text(
                                _isSuccess
                                    ? 'Renewal Request Sent'
                                    : 'Renew Permit Access',
                                style: GoogleFonts.poppins(
                                  color: SupervisorPalette.textPrimary,
                                  fontSize: compact ? 24 : 27,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _isSuccess
                                    ? 'Your renewal request was created through the backend permit workflow.'
                                    : 'Submit a renewal note for the active permit and attach any optional supporting file.',
                                style: GoogleFonts.poppins(
                                  color: SupervisorPalette.textMuted,
                                  fontSize: compact ? 12.4 : 12.9,
                                  fontWeight: FontWeight.w500,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _PermitSnapshotCard(
                                settings: settings,
                                latestRenewal: latestRenewal,
                              ),
                              const SizedBox(height: 14),
                              SupervisorSurfaceCard(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: _isSuccess
                                      ? _RenewalSuccessState(
                                          key: const ValueKey('success'),
                                          result: _result!,
                                          onBackToSiteSettings: () =>
                                              context.pop(),
                                        )
                                      : Column(
                                          key: const ValueKey('form'),
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            _InfoField(
                                              label: 'Current Permit Number',
                                              value: _fallback(
                                                settings.permit.permitNumber,
                                              ),
                                              icon: Icons.badge_outlined,
                                            ),
                                            const SizedBox(height: 14),
                                            _InfoField(
                                              label: 'Current Expiry Date',
                                              value: formatSupervisorDate(
                                                settings.permit.permitEndDate,
                                              ),
                                              icon: Icons.event_busy_outlined,
                                            ),
                                            const SizedBox(height: 14),
                                            _NoteField(
                                              controller: _noteController,
                                              errorText: _noteError,
                                              onChanged: (_) {
                                                setState(() {
                                                  _noteError = null;
                                                  _submissionError = null;
                                                });
                                              },
                                            ),
                                            const SizedBox(height: 14),
                                            _SupportingFileTile(
                                              fileName: _selectedFile?.name,
                                              onTap: _pickSupportingFile,
                                            ),
                                            if (hasPendingRenewal) ...[
                                              const SizedBox(height: 12),
                                              Text(
                                                'A pending renewal already exists for this site, so another request cannot be submitted yet.',
                                                style: GoogleFonts.poppins(
                                                  color:
                                                      SupervisorPalette.warning,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.4,
                                                ),
                                              ),
                                            ],
                                            if (_submissionError != null) ...[
                                              const SizedBox(height: 12),
                                              Text(
                                                _submissionError!,
                                                style: GoogleFonts.poppins(
                                                  color: SupervisorPalette
                                                      .primaryDark,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.4,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              if (!_isSuccess) ...[
                                SupervisorPrimaryButton(
                                  label: _isSubmitting
                                      ? 'Submitting Renewal Request...'
                                      : 'Submit Renewal Request',
                                  icon: Icons.update_rounded,
                                  onPressed: _isSubmitting || hasPendingRenewal
                                      ? null
                                      : () => _submit(settings),
                                ),
                                const SizedBox(height: 10),
                                Center(
                                  child: SupervisorTextButton(
                                    label: 'Back',
                                    onPressed: () => context.pop(),
                                  ),
                                ),
                              ],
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

class _PermitSnapshotCard extends StatelessWidget {
  const _PermitSnapshotCard({
    required this.settings,
    required this.latestRenewal,
  });

  final SiteSettingsData settings;
  final PermitRenewalRequestInfo? latestRenewal;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            settings.site.name,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SupervisorStatusChip(
                status: settings.permit.status,
                label: settings.permit.statusLabel,
              ),
              if (latestRenewal != null)
                SupervisorStatusChip(
                  status: latestRenewal!.status,
                  label: 'Latest: ${latestRenewal!.statusLabel}',
                ),
            ],
          ),
          if (latestRenewal != null) ...[
            const SizedBox(height: 10),
            Text(
              latestRenewal!.note,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.4,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoField extends StatelessWidget {
  const _InfoField({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.34),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.86)),
          ),
          child: Row(
            children: [
              _IconTile(icon: icon),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 14.1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NoteField extends StatelessWidget {
  const _NoteField({
    required this.controller,
    required this.onChanged,
    this.errorText,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Renewal Note / Reason',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.34),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: hasError
                  ? SupervisorPalette.primaryDark.withValues(alpha: 0.9)
                  : Colors.white.withValues(alpha: 0.86),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _IconTile(icon: Icons.edit_note_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onChanged,
                  maxLines: 6,
                  minLines: 5,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  cursorColor: SupervisorPalette.primary,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText:
                        'Provide the renewal context, ongoing excavation needs, or permit timeline notes.',
                    hintStyle: GoogleFonts.poppins(
                      color: SupervisorPalette.textMuted.withValues(
                        alpha: 0.88,
                      ),
                      fontSize: 13.2,
                      fontWeight: FontWeight.w500,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          errorText ?? 'Briefly explain why the permit should be renewed.',
          style: GoogleFonts.poppins(
            color: hasError
                ? SupervisorPalette.primaryDark
                : SupervisorPalette.textMuted,
            fontSize: 11.6,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SupportingFileTile extends StatelessWidget {
  const _SupportingFileTile({required this.onTap, this.fileName});

  final VoidCallback onTap;
  final String? fileName;

  @override
  Widget build(BuildContext context) {
    final hasFile = fileName != null && fileName!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Supporting Document',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: Ink(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.34),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white.withValues(alpha: 0.86)),
              ),
              child: Row(
                children: [
                  _IconTile(
                    icon: hasFile
                        ? Icons.check_circle_outline_rounded
                        : Icons.upload_file_outlined,
                    color: hasFile
                        ? SupervisorPalette.success
                        : SupervisorPalette.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName ?? 'Select optional supporting file',
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Any selected file will be uploaded together with the renewal request.',
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textMuted,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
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
      ],
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, this.color = SupervisorPalette.primary});

  final IconData icon;
  final Color color;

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
      child: Icon(icon, size: 20, color: color),
    );
  }
}

class _RenewalSuccessState extends StatelessWidget {
  const _RenewalSuccessState({
    super.key,
    required this.result,
    required this.onBackToSiteSettings,
  });

  final PermitRenewalMutationResult result;
  final VoidCallback onBackToSiteSettings;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 54,
          width: 54,
          decoration: BoxDecoration(
            color: SupervisorPalette.successSurface.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.mark_email_read_outlined,
            size: 28,
            color: SupervisorPalette.success,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Renewal Request Sent',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Latest status: ${result.renewalRequest.statusLabel}. The request is now stored in the backend permit workflow.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 13.2,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        SupervisorPrimaryButton(
          label: 'Back to Site Settings',
          icon: Icons.settings_outlined,
          onPressed: onBackToSiteSettings,
        ),
      ],
    );
  }
}

String _fallback(String value, {String fallback = 'Not available'}) {
  return value.trim().isEmpty ? fallback : value;
}
