import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../auth/providers/auth_provider.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class UploadNewPermitPage extends StatefulWidget {
  const UploadNewPermitPage({super.key});

  @override
  State<UploadNewPermitPage> createState() => _UploadNewPermitPageState();
}

class _UploadNewPermitPageState extends State<UploadNewPermitPage> {
  final _permitNumberController = TextEditingController();
  final _permitStartDateController = TextEditingController();
  final _permitEndDateController = TextEditingController();

  late Future<SiteSettingsData> _future;
  PlatformFile? _selectedFile;
  DateTime? _permitStartDate;
  DateTime? _permitEndDate;
  bool _seededInitialValues = false;
  bool _isSubmitting = false;
  bool _isSuccess = false;
  SiteSettingsData? _latestSettings;

  String? _permitNumberError;
  String? _permitStartDateError;
  String? _permitEndDateError;
  String? _fileError;
  String? _submissionError;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _permitNumberController.dispose();
    _permitStartDateController.dispose();
    _permitEndDateController.dispose();
    super.dispose();
  }

  Future<SiteSettingsData> _load() async {
    final settings = await context.read<SupervisorRepository>().fetchSettings();
    if (!_seededInitialValues) {
      _seedForm(settings);
    }
    return settings;
  }

  void _seedForm(SiteSettingsData settings) {
    _seededInitialValues = true;
    _permitNumberController.text = settings.permit.permitNumber;
    _permitStartDate = settings.permit.permitStartDate;
    _permitEndDate = settings.permit.permitEndDate;
    _permitStartDateController.text = settings.permit.permitStartDate == null
        ? ''
        : formatSupervisorDate(settings.permit.permitStartDate);
    _permitEndDateController.text = settings.permit.permitEndDate == null
        ? ''
        : formatSupervisorDate(settings.permit.permitEndDate);
  }

  Future<void> _pickPermitDate({required bool isStartDate}) async {
    final initialDate = isStartDate
        ? (_permitStartDate ?? DateTime.now())
        : (_permitEndDate ?? _permitStartDate ?? DateTime.now());
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime.now().subtract(const Duration(days: 3650)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: SupervisorPalette.primary,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (selectedDate == null) {
      return;
    }

    setState(() {
      if (isStartDate) {
        _permitStartDate = selectedDate;
        _permitStartDateController.text = formatSupervisorDate(
          selectedDate,
          fallback: '',
        );
        _permitStartDateError = null;
      } else {
        _permitEndDate = selectedDate;
        _permitEndDateController.text = formatSupervisorDate(
          selectedDate,
          fallback: '',
        );
        _permitEndDateError = null;
      }
      _submissionError = null;
    });
  }

  Future<void> _pickFile() async {
    FocusScope.of(context).unfocus();
    final result = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
    );

    final files = result?.files;
    final file = files == null || files.isEmpty ? null : files.first;
    if (file == null) {
      return;
    }

    setState(() {
      _selectedFile = file;
      _fileError = null;
      _submissionError = null;
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    final permitNumber = _permitNumberController.text.trim();
    final permitNumberError = permitNumber.isEmpty
        ? 'Enter a permit number.'
        : null;
    final permitStartDateError = _permitStartDate == null
        ? 'Select a permit start date.'
        : null;
    final permitEndDateError = _permitEndDate == null
        ? 'Select a permit end date.'
        : _permitStartDate != null &&
              _permitEndDate!.isBefore(_permitStartDate!)
        ? 'End date cannot be earlier than start date.'
        : null;
    final fileError = _selectedFile == null
        ? 'Attach the permit file to upload.'
        : null;

    setState(() {
      _permitNumberError = permitNumberError;
      _permitStartDateError = permitStartDateError;
      _permitEndDateError = permitEndDateError;
      _fileError = fileError;
      _submissionError = null;
    });

    if (permitNumberError != null ||
        permitStartDateError != null ||
        permitEndDateError != null ||
        fileError != null) {
      return;
    }

    final repository = context.read<SupervisorRepository>();
    final authProvider = context.read<AuthProvider>();
    setState(() => _isSubmitting = true);

    try {
      final settings = await repository.uploadPermit(
        permitNumber: permitNumber,
        permitStartDate: _permitStartDate!,
        permitEndDate: _permitEndDate!,
        file: _selectedFile!,
      );
      await authProvider.refreshCurrentUser();

      if (!mounted) {
        return;
      }

      setState(() {
        _latestSettings = settings;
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

  void _resetForm(SiteSettingsData settings) {
    setState(() {
      _isSuccess = false;
      _latestSettings = settings;
      _selectedFile = null;
      _permitNumberError = null;
      _permitStartDateError = null;
      _permitEndDateError = null;
      _fileError = null;
      _submissionError = null;
      _seededInitialValues = false;
      _seedForm(settings);
    });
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
                      label: 'Loading permit data...',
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

                final settings = _latestSettings ?? snapshot.data;
                if (settings == null) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message:
                          'No permit information was returned by the server.',
                      onRetry: () {
                        final future = _load();
                        setState(() => _future = future);
                      },
                    ),
                  );
                }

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
                                title: 'Upload New Permit',
                                onBackPressed: () => context.pop(),
                              ),
                              SizedBox(height: compact ? 18 : 20),
                              Text(
                                _isSuccess
                                    ? 'Permit Submitted'
                                    : 'Submit Updated Permit',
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
                                    ? 'The permit details and document were sent to the backend successfully.'
                                    : 'Upload a new permit file and update the permit dates for the active site.',
                                style: GoogleFonts.poppins(
                                  color: SupervisorPalette.textMuted,
                                  fontSize: compact ? 12.4 : 12.9,
                                  fontWeight: FontWeight.w500,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _CurrentPermitCard(settings: settings),
                              const SizedBox(height: 14),
                              SupervisorSurfaceCard(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: _isSuccess
                                      ? _UploadSuccessState(
                                          key: const ValueKey('success'),
                                          settings: settings,
                                          onBackToSiteSettings: () =>
                                              context.pop(),
                                          onUploadAnother: () =>
                                              _resetForm(settings),
                                        )
                                      : Column(
                                          key: const ValueKey('form'),
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            _InputField(
                                              label: 'Permit Number',
                                              controller:
                                                  _permitNumberController,
                                              hintText: 'PRM-2026-014',
                                              icon: Icons.badge_outlined,
                                              errorText: _permitNumberError,
                                              onChanged: (_) {
                                                setState(() {
                                                  _permitNumberError = null;
                                                  _submissionError = null;
                                                });
                                              },
                                            ),
                                            const SizedBox(height: 14),
                                            _DateField(
                                              label: 'Permit Start Date',
                                              controller:
                                                  _permitStartDateController,
                                              hintText: 'Select start date',
                                              errorText: _permitStartDateError,
                                              onTap: () => _pickPermitDate(
                                                isStartDate: true,
                                              ),
                                            ),
                                            const SizedBox(height: 14),
                                            _DateField(
                                              label: 'Permit End Date',
                                              controller:
                                                  _permitEndDateController,
                                              hintText: 'Select end date',
                                              errorText: _permitEndDateError,
                                              onTap: () => _pickPermitDate(
                                                isStartDate: false,
                                              ),
                                            ),
                                            const SizedBox(height: 14),
                                            _FilePickerTile(
                                              fileName: _selectedFile?.name,
                                              errorText: _fileError,
                                              onTap: _pickFile,
                                            ),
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
                                      ? 'Submitting Permit...'
                                      : 'Submit Permit',
                                  icon: Icons.upload_file_rounded,
                                  onPressed: _isSubmitting ? null : _submit,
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

class _CurrentPermitCard extends StatelessWidget {
  const _CurrentPermitCard({required this.settings});

  final SiteSettingsData settings;

  @override
  Widget build(BuildContext context) {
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SupervisorStatusChip(
                status: settings.permit.status,
                label: settings.permit.statusLabel,
              ),
              _MiniPill(
                icon: Icons.badge_outlined,
                label: _fallback(settings.permit.permitNumber),
              ),
              _MiniPill(
                icon: Icons.event_available_outlined,
                label: formatSupervisorDate(settings.permit.permitEndDate),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InputField extends StatelessWidget {
  const _InputField({
    required this.label,
    required this.controller,
    required this.hintText,
    required this.icon,
    this.errorText,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final IconData icon;
  final String? errorText;
  final ValueChanged<String>? onChanged;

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
        TextField(
          controller: controller,
          onChanged: onChanged,
          cursorColor: SupervisorPalette.primary,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 14.4,
            fontWeight: FontWeight.w600,
          ),
          decoration: _fieldDecoration(
            hintText: hintText,
            icon: icon,
            errorText: errorText,
          ),
        ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.controller,
    required this.hintText,
    required this.onTap,
    this.errorText,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final VoidCallback onTap;
  final String? errorText;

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
        TextField(
          controller: controller,
          readOnly: true,
          onTap: onTap,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 14.4,
            fontWeight: FontWeight.w600,
          ),
          decoration: _fieldDecoration(
            hintText: hintText,
            icon: Icons.event_outlined,
            errorText: errorText,
          ),
        ),
      ],
    );
  }
}

class _FilePickerTile extends StatelessWidget {
  const _FilePickerTile({required this.onTap, this.fileName, this.errorText});

  final VoidCallback onTap;
  final String? fileName;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final selected = fileName != null && fileName!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Permit Document',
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
                border: Border.all(
                  color: errorText != null
                      ? SupervisorPalette.primaryDark.withValues(alpha: 0.9)
                      : Colors.white.withValues(alpha: 0.86),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    height: 42,
                    width: 42,
                    decoration: BoxDecoration(
                      color: SupervisorPalette.border.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      selected
                          ? Icons.check_circle_outline_rounded
                          : Icons.upload_file_outlined,
                      size: 20,
                      color: selected
                          ? SupervisorPalette.success
                          : SupervisorPalette.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName ?? 'Select permit file',
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Choose a PDF or image file that will be sent to the backend.',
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
        if (errorText != null) ...[
          const SizedBox(height: 8),
          Text(
            errorText!,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.primaryDark,
              fontSize: 11.6,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

class _UploadSuccessState extends StatelessWidget {
  const _UploadSuccessState({
    super.key,
    required this.settings,
    required this.onBackToSiteSettings,
    required this.onUploadAnother,
  });

  final SiteSettingsData settings;
  final VoidCallback onBackToSiteSettings;
  final VoidCallback onUploadAnother;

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
            Icons.verified_outlined,
            size: 28,
            color: SupervisorPalette.success,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Permit Submitted',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'The active site record now reflects permit number ${_fallback(settings.permit.permitNumber)}.',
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
        const SizedBox(height: 8),
        Center(
          child: SupervisorTextButton(
            label: 'Upload Another Permit',
            onPressed: onUploadAnother,
          ),
        ),
      ],
    );
  }
}

class _MiniPill extends StatelessWidget {
  const _MiniPill({required this.icon, required this.label});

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
          Icon(icon, size: 14, color: SupervisorPalette.primary),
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

InputDecoration _fieldDecoration({
  required String hintText,
  required IconData icon,
  String? errorText,
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: GoogleFonts.poppins(
      color: SupervisorPalette.textMuted.withValues(alpha: 0.66),
      fontSize: 14,
      fontWeight: FontWeight.w500,
    ),
    errorText: errorText,
    errorStyle: GoogleFonts.poppins(
      color: SupervisorPalette.primaryDark,
      fontSize: 11.6,
      fontWeight: FontWeight.w600,
    ),
    filled: true,
    fillColor: const Color(0xFFF5EEE5),
    prefixIcon: Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      child: Container(
        decoration: BoxDecoration(
          color: SupervisorPalette.border.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: SupervisorPalette.primary),
      ),
    ),
    prefixIconConstraints: const BoxConstraints.tightFor(width: 58, height: 52),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(
        color: errorText != null
            ? SupervisorPalette.primaryDark.withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.74),
        width: errorText != null ? 1.2 : 1,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(
        color: errorText != null
            ? SupervisorPalette.primaryDark
            : SupervisorPalette.primary,
        width: 1.4,
      ),
    ),
  );
}

String _fallback(String value, {String fallback = 'Not available'}) {
  return value.trim().isEmpty ? fallback : value;
}
