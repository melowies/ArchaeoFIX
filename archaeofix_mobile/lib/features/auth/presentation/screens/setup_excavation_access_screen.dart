import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/utils/error_parser.dart';
import '../../../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';

class SetupExcavationAccessScreen extends StatelessWidget {
  const SetupExcavationAccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SetupExcavationAccessPage();
  }
}

class SetupExcavationAccessPage extends StatefulWidget {
  const SetupExcavationAccessPage({super.key});

  @override
  State<SetupExcavationAccessPage> createState() =>
      _SetupExcavationAccessPageState();
}

class _SetupExcavationAccessPageState extends State<SetupExcavationAccessPage> {
  static const _brandLogoAssetPath = 'assets/images/logo.png';

  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _siteNameController = TextEditingController();
  final _siteCodeController = TextEditingController();
  final _permitNumberController = TextEditingController();
  final _permitStartDateController = TextEditingController();
  final _permitEndDateController = TextEditingController();
  final _fullNameFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _confirmPasswordFocusNode = FocusNode();
  final _siteNameFocusNode = FocusNode();
  final _siteCodeFocusNode = FocusNode();
  final _permitNumberFocusNode = FocusNode();

  bool _isSuccess = false;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  int _currentStep = 0;
  bool _hasUploadedPermit = false;
  bool _showUploadError = false;
  String _permitDocumentLabel = '';
  PlatformFile? _permitFile;
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _siteNameController.dispose();
    _siteCodeController.dispose();
    _permitNumberController.dispose();
    _permitStartDateController.dispose();
    _permitEndDateController.dispose();
    _fullNameFocusNode.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _confirmPasswordFocusNode.dispose();
    _siteNameFocusNode.dispose();
    _siteCodeFocusNode.dispose();
    _permitNumberFocusNode.dispose();
    super.dispose();
  }

  String? _confirmPasswordValidator(String? value) {
    final requiredMessage = Validators.requiredField(
      value,
      label: 'Confirm password',
    );
    if (requiredMessage != null) {
      return requiredMessage;
    }

    if (value!.trim() != _passwordController.text.trim()) {
      return 'Passwords do not match.';
    }

    return null;
  }

  Future<void> _pickDate({required bool isStart}) async {
    FocusScope.of(context).unfocus();

    final initialDate = isStart
        ? (_startDate ?? DateTime.now())
        : (_endDate ?? _startDate ?? DateTime.now());
    final firstDate = isStart ? DateTime(2000) : (_startDate ?? DateTime(2000));
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light(useMaterial3: false).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _SetupPalette.primary,
              secondary: _SetupPalette.primaryDark,
              surface: _SetupPalette.cardSurface,
              onPrimary: Colors.white,
              onSurface: _SetupPalette.textPrimary,
            ),
            dialogTheme: const DialogThemeData(
              backgroundColor: _SetupPalette.cardSurface,
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: _SetupPalette.primaryDark,
                textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null) {
      return;
    }

    final formatted = DateFormat('dd MMM yyyy').format(picked);
    setState(() {
      if (isStart) {
        _startDate = picked;
        _permitStartDateController.text = formatted;
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = null;
          _permitEndDateController.clear();
        }
      } else {
        _endDate = picked;
        _permitEndDateController.text = formatted;
      }
    });
  }

  Future<void> _handlePermitUpload() async {
    FocusScope.of(context).unfocus();
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
      withData: true,
    );
    if (!mounted || result == null || result.files.isEmpty) {
      return;
    }

    final selectedFile = result.files.single;
    setState(() {
      _hasUploadedPermit = true;
      _showUploadError = false;
      _permitDocumentLabel = selectedFile.name;
      _permitFile = selectedFile;
    });
  }

  Future<void> _submitRequest() async {
    FocusScope.of(context).unfocus();
    final isValid = _formKey.currentState!.validate();
    if (_permitFile == null) {
      setState(() => _showUploadError = true);
    }
    if (!isValid ||
        _permitFile == null ||
        _startDate == null ||
        _endDate == null) {
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final authProvider = context.read<AuthProvider>();
      final accountReady = await _ensureSupervisorAccount(authProvider);
      if (!accountReady || !mounted) {
        return;
      }

      final currentUser = authProvider.currentUser;
      await context.read<ApiClient>().dio.post(
        ApiEndpoints.setupExcavationAccess,
        data: FormData.fromMap({
          'site_code': _siteCodeController.text.trim().toUpperCase(),
          'name': _siteNameController.text.trim(),
          'requester_email': currentUser?.email ?? _emailController.text.trim(),
          'requester_name':
              currentUser?.fullName ?? _fullNameController.text.trim(),
          'permit_number': _permitNumberController.text.trim(),
          'permit_start_date': _formatDate(_startDate!),
          'permit_end_date': _formatDate(_endDate!),
          'permit_file': await _multipartFile(_permitFile!),
        }),
      );

      if (!mounted) {
        return;
      }

      setState(() => _isSuccess = true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showNotice(
        ApiErrorParser.fromException(
          error,
          fallbackMessage: 'Unable to submit the access request right now.',
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<bool> _ensureSupervisorAccount(AuthProvider authProvider) async {
    if (authProvider.currentUser != null) {
      return true;
    }

    final success = await authProvider.signUp(
      fullName: _fullNameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text.trim(),
    );
    if (success) {
      return true;
    }

    final message = authProvider.errorMessage;
    _showNotice(
      message != null && message.trim().isNotEmpty
          ? message
          : 'Unable to create the supervisor account right now.',
    );
    return false;
  }

  void _continueToNextStep() {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _currentStep = math.min(_currentStep + 1, 2));
  }

  void _returnToPreviousStep() {
    FocusScope.of(context).unfocus();
    setState(() => _currentStep = math.max(_currentStep - 1, 0));
  }

  void _submitAnotherRequest() {
    setState(() {
      _isSuccess = false;
      _isSubmitting = false;
      _obscurePassword = true;
      _obscureConfirmPassword = true;
      _currentStep = 0;
      _hasUploadedPermit = false;
      _showUploadError = false;
      _permitDocumentLabel = '';
      _permitFile = null;
      _startDate = null;
      _endDate = null;
      _fullNameController.clear();
      _emailController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
      _siteNameController.clear();
      _siteCodeController.clear();
      _permitNumberController.clear();
      _permitStartDateController.clear();
      _permitEndDateController.clear();
    });
  }

  void _backToSignIn() {
    FocusScope.of(context).unfocus();
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isAuthenticated) {
      unawaited(authProvider.logout());
    }
    context.go(AppRoutes.login);
  }

  void _showNotice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          backgroundColor: _SetupPalette.cardSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: _SetupPalette.border.withValues(alpha: 0.9),
            ),
          ),
          content: Text(
            message,
            style: GoogleFonts.poppins(
              color: _SetupPalette.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
  }

  Future<MultipartFile> _multipartFile(PlatformFile file) async {
    final path = file.path;
    if (path != null && path.isNotEmpty) {
      return MultipartFile.fromFile(path, filename: file.name);
    }

    final bytes = file.bytes;
    if (bytes != null) {
      return MultipartFile.fromBytes(bytes, filename: file.name);
    }

    throw ArgumentError('The selected file is not available.');
  }

  static String _formatDate(DateTime value) {
    final localValue = value.toLocal();
    return '${localValue.year.toString().padLeft(4, '0')}-${localValue.month.toString().padLeft(2, '0')}-${localValue.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _SetupPalette.background,
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final viewInsets = MediaQuery.viewInsetsOf(context);
              final width = constraints.maxWidth;
              final isCompact = width < 390;
              final horizontalPadding = width < 360
                  ? 18.0
                  : width < 430
                  ? 22.0
                  : 28.0;
              final brandTitleSize = width < 360
                  ? 38.0
                  : width < 430
                  ? 46.0
                  : 52.0;
              final minContentHeight = math.max(
                0.0,
                constraints.maxHeight -
                    viewInsets.bottom -
                    (isCompact ? 28 : 40),
              );

              return Stack(
                children: [
                  const Positioned.fill(child: _ArchaeoBackdrop()),
                  SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      isCompact ? 16 : 22,
                      horizontalPadding,
                      16 + viewInsets.bottom,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 560,
                          minHeight: minContentHeight,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _ArtifactLogo(
                              size: isCompact ? 118 : 130,
                              assetPath: _brandLogoAssetPath,
                            ),
                            const SizedBox(height: 2),
                            _BrandWordmark(size: brandTitleSize),
                            SizedBox(height: isCompact ? 14 : 18),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 280),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              child: _PageHeadingBlock(
                                key: ValueKey('$_isSuccess-$_currentStep'),
                                isSuccess: _isSuccess,
                                currentStep: _currentStep,
                                compact: isCompact,
                              ),
                            ),
                            SizedBox(height: isCompact ? 14 : 18),
                            _SurfaceCard(
                              padding: EdgeInsets.fromLTRB(
                                isCompact ? 16 : 20,
                                isCompact ? 16 : 18,
                                isCompact ? 16 : 20,
                                isCompact ? 18 : 20,
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                child: _isSuccess
                                    ? _SuccessCardContent(
                                        key: const ValueKey('success'),
                                        onBackToSignIn: _backToSignIn,
                                        onSubmitAnotherRequest:
                                            _submitAnotherRequest,
                                      )
                                    : _RequestForm(
                                        key: const ValueKey('default'),
                                        formKey: _formKey,
                                        currentStep: _currentStep,
                                        fullNameController: _fullNameController,
                                        emailController: _emailController,
                                        passwordController: _passwordController,
                                        confirmPasswordController:
                                            _confirmPasswordController,
                                        siteNameController: _siteNameController,
                                        siteCodeController: _siteCodeController,
                                        permitNumberController:
                                            _permitNumberController,
                                        permitStartDateController:
                                            _permitStartDateController,
                                        permitEndDateController:
                                            _permitEndDateController,
                                        fullNameFocusNode: _fullNameFocusNode,
                                        emailFocusNode: _emailFocusNode,
                                        passwordFocusNode: _passwordFocusNode,
                                        confirmPasswordFocusNode:
                                            _confirmPasswordFocusNode,
                                        siteNameFocusNode: _siteNameFocusNode,
                                        siteCodeFocusNode: _siteCodeFocusNode,
                                        permitNumberFocusNode:
                                            _permitNumberFocusNode,
                                        hasExistingAccount:
                                            context
                                                .watch<AuthProvider>()
                                                .currentUser !=
                                            null,
                                        obscurePassword: _obscurePassword,
                                        obscureConfirmPassword:
                                            _obscureConfirmPassword,
                                        hasUploadedPermit: _hasUploadedPermit,
                                        showUploadError: _showUploadError,
                                        isSubmitting: _isSubmitting,
                                        permitDocumentLabel:
                                            _permitDocumentLabel,
                                        onPickStartDate: () =>
                                            _pickDate(isStart: true),
                                        onPickEndDate: () =>
                                            _pickDate(isStart: false),
                                        onUploadTap: _handlePermitUpload,
                                        onContinue: _continueToNextStep,
                                        onBackToPreviousStep:
                                            _returnToPreviousStep,
                                        onSubmit: _submitRequest,
                                        onBackToSignIn: _backToSignIn,
                                        onTogglePassword: () {
                                          setState(() {
                                            _obscurePassword =
                                                !_obscurePassword;
                                          });
                                        },
                                        onToggleConfirmPassword: () {
                                          setState(() {
                                            _obscureConfirmPassword =
                                                !_obscureConfirmPassword;
                                          });
                                        },
                                        confirmPasswordValidator:
                                            _confirmPasswordValidator,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SetupPalette {
  static const background = Color(0xFFF6EFE7);
  static const primary = Color(0xFFCB5F32);
  static const primaryDark = Color(0xFF8F452C);
  static const cardSurface = Color(0xFFF3E9DE);
  static const textPrimary = Color(0xFF3A2A22);
  static const textMuted = Color(0xFF7D6A5E);
  static const border = Color(0xFFEFE2D4);
  static const stone = Color(0xFFD8C5B2);
  static const shadow = Color(0xFFB9A08E);
}

class _BrandWordmark extends StatelessWidget {
  const _BrandWordmark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Archaeo',
            style: GoogleFonts.poppins(
              color: _SetupPalette.textPrimary,
              fontSize: size,
              fontWeight: FontWeight.w600,
              height: 0.96,
              letterSpacing: -1.4,
            ),
          ),
          TextSpan(
            text: 'FIX',
            style: GoogleFonts.poppins(
              color: _SetupPalette.primary,
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: 0.96,
              letterSpacing: -1.2,
            ),
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

class _PageHeadingBlock extends StatelessWidget {
  const _PageHeadingBlock({
    super.key,
    required this.isSuccess,
    required this.currentStep,
    required this.compact,
  });

  final bool isSuccess;
  final int currentStep;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final title = isSuccess
        ? 'Request Submitted'
        : switch (currentStep) {
            0 => 'Create Supervisor Account',
            1 => 'Set Up Excavation Access',
            _ => 'Upload Permit Details',
          };
    final subtitle = isSuccess
        ? 'Your excavation access request has been sent successfully. Your permit and site details will be reviewed by an administrator.'
        : switch (currentStep) {
            0 =>
              'Create your supervisor sign-in before adding excavation site details.',
            1 =>
              'Enter the excavation site request details for administrator review.',
            _ => 'Add permit dates and upload the document for review.',
          };

    return Column(
      key: key,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: _SetupPalette.textPrimary,
            fontSize: compact ? 24 : 28,
            fontWeight: FontWeight.w700,
            height: 1.08,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: _SetupPalette.textMuted,
            fontSize: compact ? 13 : 14,
            fontWeight: FontWeight.w500,
            height: 1.55,
          ),
        ),
      ],
    );
  }
}

class _RequestForm extends StatelessWidget {
  const _RequestForm({
    super.key,
    required this.formKey,
    required this.currentStep,
    required this.fullNameController,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.siteNameController,
    required this.siteCodeController,
    required this.permitNumberController,
    required this.permitStartDateController,
    required this.permitEndDateController,
    required this.fullNameFocusNode,
    required this.emailFocusNode,
    required this.passwordFocusNode,
    required this.confirmPasswordFocusNode,
    required this.siteNameFocusNode,
    required this.siteCodeFocusNode,
    required this.permitNumberFocusNode,
    required this.hasExistingAccount,
    required this.obscurePassword,
    required this.obscureConfirmPassword,
    required this.hasUploadedPermit,
    required this.showUploadError,
    required this.isSubmitting,
    required this.permitDocumentLabel,
    required this.onPickStartDate,
    required this.onPickEndDate,
    required this.onUploadTap,
    required this.onContinue,
    required this.onBackToPreviousStep,
    required this.onSubmit,
    required this.onBackToSignIn,
    required this.onTogglePassword,
    required this.onToggleConfirmPassword,
    required this.confirmPasswordValidator,
  });

  final GlobalKey<FormState> formKey;
  final int currentStep;
  final TextEditingController fullNameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final TextEditingController siteNameController;
  final TextEditingController siteCodeController;
  final TextEditingController permitNumberController;
  final TextEditingController permitStartDateController;
  final TextEditingController permitEndDateController;
  final FocusNode fullNameFocusNode;
  final FocusNode emailFocusNode;
  final FocusNode passwordFocusNode;
  final FocusNode confirmPasswordFocusNode;
  final FocusNode siteNameFocusNode;
  final FocusNode siteCodeFocusNode;
  final FocusNode permitNumberFocusNode;
  final bool hasExistingAccount;
  final bool obscurePassword;
  final bool obscureConfirmPassword;
  final bool hasUploadedPermit;
  final bool showUploadError;
  final bool isSubmitting;
  final String permitDocumentLabel;
  final VoidCallback onPickStartDate;
  final VoidCallback onPickEndDate;
  final VoidCallback onUploadTap;
  final VoidCallback onContinue;
  final VoidCallback onBackToPreviousStep;
  final VoidCallback onSubmit;
  final VoidCallback onBackToSignIn;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirmPassword;
  final String? Function(String?) confirmPasswordValidator;

  @override
  Widget build(BuildContext context) {
    final isFirstStep = currentStep == 0;

    return Form(
      key: formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _OnboardingStepHeader(
              currentStep: currentStep,
              onBackToPrevious: isFirstStep ? null : onBackToPreviousStep,
            ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: switch (currentStep) {
                0 => _AccountStep(
                  key: const ValueKey('step-account'),
                  fullNameController: fullNameController,
                  emailController: emailController,
                  passwordController: passwordController,
                  confirmPasswordController: confirmPasswordController,
                  fullNameFocusNode: fullNameFocusNode,
                  emailFocusNode: emailFocusNode,
                  passwordFocusNode: passwordFocusNode,
                  confirmPasswordFocusNode: confirmPasswordFocusNode,
                  hasExistingAccount: hasExistingAccount,
                  obscurePassword: obscurePassword,
                  obscureConfirmPassword: obscureConfirmPassword,
                  onTogglePassword: onTogglePassword,
                  onToggleConfirmPassword: onToggleConfirmPassword,
                  confirmPasswordValidator: confirmPasswordValidator,
                  onContinue: onContinue,
                ),
                1 => _SiteDetailsStep(
                  key: const ValueKey('step-site'),
                  siteNameController: siteNameController,
                  siteCodeController: siteCodeController,
                  permitNumberController: permitNumberController,
                  siteNameFocusNode: siteNameFocusNode,
                  siteCodeFocusNode: siteCodeFocusNode,
                  permitNumberFocusNode: permitNumberFocusNode,
                  onContinue: onContinue,
                ),
                _ => _PermitDetailsStep(
                  key: const ValueKey('step-permit'),
                  permitStartDateController: permitStartDateController,
                  permitEndDateController: permitEndDateController,
                  hasUploadedPermit: hasUploadedPermit,
                  showUploadError: showUploadError,
                  isSubmitting: isSubmitting,
                  permitDocumentLabel: permitDocumentLabel,
                  onPickStartDate: onPickStartDate,
                  onPickEndDate: onPickEndDate,
                  onUploadTap: onUploadTap,
                  onSubmit: onSubmit,
                ),
              },
            ),
            const SizedBox(height: 10),
            Center(
              child: _SecondaryTextButton(
                label: 'Back to Sign In',
                onPressed: onBackToSignIn,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountStep extends StatelessWidget {
  const _AccountStep({
    super.key,
    required this.fullNameController,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.fullNameFocusNode,
    required this.emailFocusNode,
    required this.passwordFocusNode,
    required this.confirmPasswordFocusNode,
    required this.hasExistingAccount,
    required this.obscurePassword,
    required this.obscureConfirmPassword,
    required this.onTogglePassword,
    required this.onToggleConfirmPassword,
    required this.confirmPasswordValidator,
    required this.onContinue,
  });

  final TextEditingController fullNameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final FocusNode fullNameFocusNode;
  final FocusNode emailFocusNode;
  final FocusNode passwordFocusNode;
  final FocusNode confirmPasswordFocusNode;
  final bool hasExistingAccount;
  final bool obscurePassword;
  final bool obscureConfirmPassword;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirmPassword;
  final String? Function(String?) confirmPasswordValidator;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    if (hasExistingAccount) {
      final user = context.read<AuthProvider>().currentUser;
      return Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ExistingAccountPanel(
            email: user?.email ?? 'Signed in account',
            fullName: user?.displayName ?? 'Supervisor account',
          ),
          const SizedBox(height: 18),
          _FieldworkButton(
            label: 'Continue',
            isLoading: false,
            onPressed: onContinue,
          ),
        ],
      );
    }

    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ArchaeoTextField(
          label: 'Full Name',
          controller: fullNameController,
          focusNode: fullNameFocusNode,
          hintText: 'Site supervisor name',
          prefixIcon: Icons.person_outline_rounded,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          validator: (value) =>
              Validators.requiredField(value, label: 'Full name'),
          onFieldSubmitted: (_) => emailFocusNode.requestFocus(),
        ),
        const SizedBox(height: 12),
        _ArchaeoTextField(
          label: 'Email',
          controller: emailController,
          focusNode: emailFocusNode,
          hintText: 'name@archaeofix.org',
          prefixIcon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email, AutofillHints.username],
          validator: Validators.email,
          onFieldSubmitted: (_) => passwordFocusNode.requestFocus(),
        ),
        const SizedBox(height: 12),
        _ArchaeoTextField(
          label: 'Password',
          controller: passwordController,
          focusNode: passwordFocusNode,
          hintText: 'At least 8 characters',
          prefixIcon: Icons.lock_outline_rounded,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          validator: Validators.password,
          onFieldSubmitted: (_) => confirmPasswordFocusNode.requestFocus(),
          suffixIcon: IconButton(
            onPressed: onTogglePassword,
            splashRadius: 20,
            icon: Icon(
              obscurePassword
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              color: _SetupPalette.textMuted,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _ArchaeoTextField(
          label: 'Rewrite Password',
          controller: confirmPasswordController,
          focusNode: confirmPasswordFocusNode,
          hintText: 'Re-enter your password',
          prefixIcon: Icons.lock_reset_rounded,
          obscureText: obscureConfirmPassword,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          validator: confirmPasswordValidator,
          onFieldSubmitted: (_) => onContinue(),
          suffixIcon: IconButton(
            onPressed: onToggleConfirmPassword,
            splashRadius: 20,
            icon: Icon(
              obscureConfirmPassword
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              color: _SetupPalette.textMuted,
            ),
          ),
        ),
        const SizedBox(height: 18),
        _FieldworkButton(
          label: 'Continue',
          isLoading: false,
          onPressed: onContinue,
        ),
      ],
    );
  }
}

class _ExistingAccountPanel extends StatelessWidget {
  const _ExistingAccountPanel({required this.email, required this.fullName});

  final String email;
  final String fullName;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF5EEE5),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
      ),
      child: Row(
        children: [
          const _InputIconBadge(icon: Icons.person_pin_circle_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullName,
                  style: GoogleFonts.poppins(
                    color: _SetupPalette.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  email,
                  style: GoogleFonts.poppins(
                    color: _SetupPalette.textMuted,
                    fontSize: 12.5,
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

class _SiteDetailsStep extends StatelessWidget {
  const _SiteDetailsStep({
    super.key,
    required this.siteNameController,
    required this.siteCodeController,
    required this.permitNumberController,
    required this.siteNameFocusNode,
    required this.siteCodeFocusNode,
    required this.permitNumberFocusNode,
    required this.onContinue,
  });

  final TextEditingController siteNameController;
  final TextEditingController siteCodeController;
  final TextEditingController permitNumberController;
  final FocusNode siteNameFocusNode;
  final FocusNode siteCodeFocusNode;
  final FocusNode permitNumberFocusNode;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ArchaeoTextField(
          label: 'Excavation Site Name',
          controller: siteNameController,
          focusNode: siteNameFocusNode,
          hintText: 'e.g. Tell Archaeo North',
          prefixIcon: Icons.terrain_outlined,
          textInputAction: TextInputAction.next,
          validator: (value) =>
              Validators.requiredField(value, label: 'Excavation site name'),
          onFieldSubmitted: (_) => siteCodeFocusNode.requestFocus(),
        ),
        const SizedBox(height: 12),
        _SitePermitRow(
          siteCodeController: siteCodeController,
          permitNumberController: permitNumberController,
          siteCodeFocusNode: siteCodeFocusNode,
          permitNumberFocusNode: permitNumberFocusNode,
        ),
        const SizedBox(height: 18),
        _FieldworkButton(
          label: 'Continue',
          isLoading: false,
          onPressed: onContinue,
        ),
      ],
    );
  }
}

class _PermitDetailsStep extends StatelessWidget {
  const _PermitDetailsStep({
    super.key,
    required this.permitStartDateController,
    required this.permitEndDateController,
    required this.hasUploadedPermit,
    required this.showUploadError,
    required this.isSubmitting,
    required this.permitDocumentLabel,
    required this.onPickStartDate,
    required this.onPickEndDate,
    required this.onUploadTap,
    required this.onSubmit,
  });

  final TextEditingController permitStartDateController;
  final TextEditingController permitEndDateController;
  final bool hasUploadedPermit;
  final bool showUploadError;
  final bool isSubmitting;
  final String permitDocumentLabel;
  final VoidCallback onPickStartDate;
  final VoidCallback onPickEndDate;
  final VoidCallback onUploadTap;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PermitDateRow(
          permitStartDateController: permitStartDateController,
          permitEndDateController: permitEndDateController,
          onPickStartDate: onPickStartDate,
          onPickEndDate: onPickEndDate,
        ),
        const SizedBox(height: 12),
        _PermitUploadField(
          label: 'Upload Permit Document',
          hasDocument: hasUploadedPermit,
          fileLabel: permitDocumentLabel,
          showError: showUploadError,
          onTap: onUploadTap,
        ),
        const SizedBox(height: 18),
        _FieldworkButton(
          label: 'Submit Access Request',
          isLoading: isSubmitting,
          onPressed: isSubmitting ? null : onSubmit,
        ),
      ],
    );
  }
}

class _OnboardingStepHeader extends StatelessWidget {
  const _OnboardingStepHeader({
    required this.currentStep,
    this.onBackToPrevious,
  });

  final int currentStep;
  final VoidCallback? onBackToPrevious;

  @override
  Widget build(BuildContext context) {
    final stepNumber = currentStep + 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Step $stepNumber of 3',
              style: GoogleFonts.poppins(
                color: _SetupPalette.textMuted,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
            const Spacer(),
            if (onBackToPrevious != null)
              TextButton(
                onPressed: onBackToPrevious,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: _SetupPalette.primary,
                  textStyle: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  overlayColor: _SetupPalette.primary.withValues(alpha: 0.08),
                ),
                child: Text('Back to Step $currentStep'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: List.generate(3, (index) {
            final isActive = index <= currentStep;
            return Expanded(
              child: Container(
                height: 6,
                margin: EdgeInsets.only(right: index < 2 ? 8 : 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: isActive
                      ? const LinearGradient(
                          colors: [
                            _SetupPalette.primary,
                            _SetupPalette.primaryDark,
                          ],
                        )
                      : null,
                  color: isActive
                      ? null
                      : _SetupPalette.border.withValues(alpha: 0.9),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _SitePermitRow extends StatelessWidget {
  const _SitePermitRow({
    required this.siteCodeController,
    required this.permitNumberController,
    required this.siteCodeFocusNode,
    required this.permitNumberFocusNode,
  });

  final TextEditingController siteCodeController;
  final TextEditingController permitNumberController;
  final FocusNode siteCodeFocusNode;
  final FocusNode permitNumberFocusNode;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useTwoColumns = constraints.maxWidth >= 360;
        final siteCodeField = _ArchaeoTextField(
          label: 'Site Code',
          controller: siteCodeController,
          focusNode: siteCodeFocusNode,
          hintText: 'AF-TR-2026',
          prefixIcon: Icons.tag,
          textInputAction: TextInputAction.next,
          validator: (value) =>
              Validators.requiredField(value, label: 'Site code'),
          onFieldSubmitted: (_) => permitNumberFocusNode.requestFocus(),
        );
        final permitNumberField = _ArchaeoTextField(
          label: 'Permit Number',
          controller: permitNumberController,
          focusNode: permitNumberFocusNode,
          hintText: 'PRM-2026-014',
          prefixIcon: Icons.badge_outlined,
          textInputAction: TextInputAction.done,
          validator: (value) =>
              Validators.requiredField(value, label: 'Permit number'),
        );

        if (!useTwoColumns) {
          return Column(
            children: [
              siteCodeField,
              const SizedBox(height: 12),
              permitNumberField,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: siteCodeField),
            const SizedBox(width: 12),
            Expanded(child: permitNumberField),
          ],
        );
      },
    );
  }
}

class _PermitDateRow extends StatelessWidget {
  const _PermitDateRow({
    required this.permitStartDateController,
    required this.permitEndDateController,
    required this.onPickStartDate,
    required this.onPickEndDate,
  });

  final TextEditingController permitStartDateController;
  final TextEditingController permitEndDateController;
  final VoidCallback onPickStartDate;
  final VoidCallback onPickEndDate;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useTwoColumns = constraints.maxWidth >= 360;
        final startField = _ArchaeoDateField(
          label: 'Permit Start Date',
          controller: permitStartDateController,
          hintText: 'Select start date',
          onTap: onPickStartDate,
          validator: (value) =>
              Validators.requiredField(value, label: 'Permit start date'),
        );
        final endField = _ArchaeoDateField(
          label: 'Permit End Date',
          controller: permitEndDateController,
          hintText: 'Select end date',
          onTap: onPickEndDate,
          validator: (value) =>
              Validators.requiredField(value, label: 'Permit end date'),
        );

        if (!useTwoColumns) {
          return Column(
            children: [startField, const SizedBox(height: 12), endField],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: startField),
            const SizedBox(width: 12),
            Expanded(child: endField),
          ],
        );
      },
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child, required this.padding});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(34),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF7EFE6),
            _SetupPalette.cardSurface,
            Color(0xFFF0E4D7),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
        boxShadow: [
          BoxShadow(
            color: _SetupPalette.shadow.withValues(alpha: 0.12),
            blurRadius: 40,
            offset: const Offset(0, 24),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.7),
            blurRadius: 16,
            spreadRadius: -8,
            offset: const Offset(-6, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: const _CardTexturePainter()),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class _SuccessCardContent extends StatelessWidget {
  const _SuccessCardContent({
    super.key,
    required this.onBackToSignIn,
    required this.onSubmitAnotherRequest,
  });

  final VoidCallback onBackToSignIn;
  final VoidCallback onSubmitAnotherRequest;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SuccessBadge(),
        const SizedBox(height: 18),
        Text(
          'We\'ll notify you once your site is approved and supervisor access is activated.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: _SetupPalette.textMuted,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            height: 1.55,
          ),
        ),
        const SizedBox(height: 20),
        _FieldworkButton(
          label: 'Back to Log In',
          isLoading: false,
          onPressed: onBackToSignIn,
        ),
        const SizedBox(height: 10),
        _SecondaryTextButton(
          label: 'Submit Another Request',
          onPressed: onSubmitAnotherRequest,
        ),
      ],
    );
  }
}

class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      width: 66,
      decoration: BoxDecoration(
        color: _SetupPalette.border.withValues(alpha: 0.94),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: _SetupPalette.shadow.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.task_alt_rounded,
        color: _SetupPalette.primary,
        size: 30,
      ),
    );
  }
}

class _ArchaeoTextField extends StatelessWidget {
  const _ArchaeoTextField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.prefixIcon,
    required this.validator,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.autofillHints,
    this.suffixIcon,
    this.onFieldSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final IconData prefixIcon;
  final String? Function(String?) validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final Iterable<String>? autofillHints;
  final Widget? suffixIcon;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: _SetupPalette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: _SetupPalette.shadow.withValues(alpha: 0.07),
                blurRadius: 14,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: TextFormField(
            controller: controller,
            focusNode: focusNode,
            validator: validator,
            keyboardType: keyboardType,
            obscureText: obscureText,
            textInputAction: textInputAction,
            autofillHints: autofillHints,
            onFieldSubmitted: onFieldSubmitted,
            onTapOutside: (_) => focusNode.unfocus(),
            scrollPadding: const EdgeInsets.only(bottom: 210),
            textAlignVertical: TextAlignVertical.center,
            style: GoogleFonts.poppins(
              color: _SetupPalette.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            cursorColor: _SetupPalette.primary,
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: GoogleFonts.poppins(
                color: _SetupPalette.textMuted.withValues(alpha: 0.72),
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
              ),
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF5EEE5),
              prefixIcon: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                child: _InputIconBadge(icon: prefixIcon),
              ),
              prefixIconConstraints: const BoxConstraints.tightFor(
                width: 58,
                height: 52,
              ),
              suffixIcon: suffixIcon,
              contentPadding: const EdgeInsets.fromLTRB(14, 16, 18, 16),
              errorStyle: GoogleFonts.poppins(
                color: _SetupPalette.primaryDark,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _SetupPalette.primary,
                  width: 1.4,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _SetupPalette.primaryDark,
                  width: 1.2,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _SetupPalette.primaryDark,
                  width: 1.4,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ArchaeoDateField extends StatelessWidget {
  const _ArchaeoDateField({
    required this.label,
    required this.controller,
    required this.hintText,
    required this.onTap,
    required this.validator,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final VoidCallback onTap;
  final String? Function(String?) validator;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: _SetupPalette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: _SetupPalette.shadow.withValues(alpha: 0.07),
                blurRadius: 14,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: TextFormField(
            controller: controller,
            readOnly: true,
            validator: validator,
            onTap: onTap,
            textAlignVertical: TextAlignVertical.center,
            style: GoogleFonts.poppins(
              color: _SetupPalette.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            cursorColor: _SetupPalette.primary,
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: GoogleFonts.poppins(
                color: _SetupPalette.textMuted.withValues(alpha: 0.72),
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
              ),
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF5EEE5),
              prefixIcon: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                child: const _InputIconBadge(icon: Icons.event_outlined),
              ),
              prefixIconConstraints: const BoxConstraints.tightFor(
                width: 58,
                height: 52,
              ),
              suffixIcon: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _SetupPalette.textMuted,
              ),
              contentPadding: const EdgeInsets.fromLTRB(14, 16, 18, 16),
              errorStyle: GoogleFonts.poppins(
                color: _SetupPalette.primaryDark,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _SetupPalette.primary,
                  width: 1.4,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _SetupPalette.primaryDark,
                  width: 1.2,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _SetupPalette.primaryDark,
                  width: 1.4,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PermitUploadField extends StatelessWidget {
  const _PermitUploadField({
    required this.label,
    required this.hasDocument,
    required this.fileLabel,
    required this.showError,
    required this.onTap,
  });

  final String label;
  final bool hasDocument;
  final String fileLabel;
  final bool showError;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: _SetupPalette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: _SetupPalette.shadow.withValues(alpha: 0.07),
                blurRadius: 14,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(24),
              child: Ink(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5EEE5),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: showError
                        ? _SetupPalette.primaryDark
                        : Colors.white.withValues(alpha: 0.72),
                    width: showError ? 1.2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      height: 48,
                      width: 48,
                      decoration: BoxDecoration(
                        color: _SetupPalette.border.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.92),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        hasDocument
                            ? Icons.description_outlined
                            : Icons.file_upload_outlined,
                        color: _SetupPalette.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasDocument
                                ? fileLabel
                                : 'Attach permit scan or document',
                            style: GoogleFonts.poppins(
                              color: _SetupPalette.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            hasDocument
                                ? 'Tap to replace this file.'
                                : 'PDF or image permit file.',
                            style: GoogleFonts.poppins(
                              color: _SetupPalette.textMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      hasDocument
                          ? Icons.check_circle_outline_rounded
                          : Icons.arrow_forward_rounded,
                      color: hasDocument
                          ? _SetupPalette.primary
                          : _SetupPalette.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showError) ...[
          const SizedBox(height: 6),
          Text(
            'Permit document is required.',
            style: GoogleFonts.poppins(
              color: _SetupPalette.primaryDark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

class _InputIconBadge extends StatelessWidget {
  const _InputIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      width: 40,
      decoration: BoxDecoration(
        color: _SetupPalette.border.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
        boxShadow: [
          BoxShadow(
            color: _SetupPalette.shadow.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: _SetupPalette.primary),
    );
  }
}

class _FieldworkButton extends StatelessWidget {
  const _FieldworkButton({
    required this.label,
    required this.onPressed,
    required this.isLoading,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null && !isLoading;

    return Opacity(
      opacity: isEnabled || isLoading ? 1 : 0.7,
      child: DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: _SetupPalette.primaryDark.withValues(alpha: 0.18),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: _SetupPalette.shadow.withValues(alpha: 0.22),
              blurRadius: 28,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(28),
            splashColor: Colors.white.withValues(alpha: 0.09),
            highlightColor: Colors.transparent,
            child: Ink(
              height: 62,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_SetupPalette.primary, _SetupPalette.primaryDark],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: const _ButtonTexturePainter(),
                      ),
                    ),
                  ),
                  Center(
                    child: isLoading
                        ? SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white.withValues(alpha: 0.94),
                              ),
                            ),
                          )
                        : Text(
                            label,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  Positioned(
                    right: 20,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Container(
                        height: 36,
                        width: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white.withValues(alpha: 0.95),
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryTextButton extends StatelessWidget {
  const _SecondaryTextButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        foregroundColor: _SetupPalette.textPrimary,
        textStyle: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        overlayColor: _SetupPalette.primary.withValues(alpha: 0.08),
      ),
      child: Text(label),
    );
  }
}

class _ArtifactLogo extends StatelessWidget {
  const _ArtifactLogo({required this.size, required this.assetPath});

  final double size;
  final String assetPath;

  @override
  Widget build(BuildContext context) {
    final frameWidth = size * 0.46;
    final frameHeight = size * 0.7;

    return SizedBox(
      height: size * 0.84,
      width: size,
      child: Center(
        child: SizedBox(
          width: frameWidth,
          height: frameHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              IgnorePointer(
                child: Container(
                  width: frameWidth * 1.55,
                  height: frameHeight * 0.94,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      radius: 0.78,
                      colors: [
                        const Color(0xFF7A706A).withValues(alpha: 0.22),
                        const Color(0xFF9B9087).withValues(alpha: 0.1),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
                ),
              ),
              ClipRect(
                child: Transform.scale(
                  scale: 1.92,
                  child: Image.asset(
                    assetPath,
                    width: frameWidth,
                    height: frameHeight,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, error, stackTrace) {
                      return Transform.rotate(
                        angle: -0.18,
                        child: CustomPaint(
                          size: Size.square(size * 0.8),
                          painter: const _ArtifactLogoPainter(),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackdropGlow extends StatelessWidget {
  const _BackdropGlow({required this.diameter, this.opacity = 0.24});

  final double diameter;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        height: diameter,
        width: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              const Color(0xFFF1CEB1).withValues(alpha: opacity),
              const Color(0xFFF1CEB1).withValues(alpha: opacity * 0.45),
              Colors.transparent,
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
      ),
    );
  }
}

class _ArchaeoBackdrop extends StatelessWidget {
  const _ArchaeoBackdrop();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final compact = width < 390;
        final scale = compact ? 0.84 : 1.0;

        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFFFFFAF5).withValues(alpha: 0.92),
                      _SetupPalette.background,
                      const Color(0xFFF2E7DA),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: width * 0.1,
              top: height * 0.33,
              child: const _BackdropGlow(diameter: 260, opacity: 0.18),
            ),
            Positioned(
              right: width * 0.06,
              bottom: height * 0.08,
              child: const _BackdropGlow(diameter: 230, opacity: 0.17),
            ),
            Positioned(
              left: -34 * scale,
              top: 26 * scale,
              child: Opacity(
                opacity: 0.5,
                child: Transform.rotate(
                  angle: -0.18,
                  child: CustomPaint(
                    size: Size(120 * scale, 160 * scale),
                    painter: const _ShardSketchPainter(),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 10 * scale,
              top: 8 * scale,
              child: Opacity(
                opacity: 0.34,
                child: CustomPaint(
                  size: Size(130 * scale, 180 * scale),
                  painter: const _GridPainter(),
                ),
              ),
            ),
            Positioned(
              right: -10 * scale,
              top: -6 * scale,
              child: Opacity(
                opacity: 0.54,
                child: CustomPaint(
                  size: Size(150 * scale, 150 * scale),
                  painter: const _ContourPainter(),
                ),
              ),
            ),
            Positioned(
              left: -30 * scale,
              bottom: 18 * scale,
              child: Opacity(
                opacity: 0.48,
                child: Transform.rotate(
                  angle: 0.18,
                  child: CustomPaint(
                    size: Size(150 * scale, 190 * scale),
                    painter: const _ShardSketchPainter(),
                  ),
                ),
              ),
            ),
            Positioned(
              right: -12 * scale,
              bottom: 24 * scale,
              child: Opacity(
                opacity: 0.38,
                child: CustomPaint(
                  size: Size(180 * scale, 220 * scale),
                  painter: const _VesselSketchPainter(),
                ),
              ),
            ),
            Positioned(
              right: 10 * scale,
              bottom: 10 * scale,
              child: Opacity(
                opacity: 0.3,
                child: CustomPaint(
                  size: Size(130 * scale, 150 * scale),
                  painter: const _GridPainter(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CardTexturePainter extends CustomPainter {
  const _CardTexturePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              const Color(0xFFE8D4C1).withValues(alpha: 0.42),
              const Color(0xFFE8D4C1).withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.42, size.height * 0.52),
              radius: size.shortestSide * 0.8,
            ),
          );
    canvas.drawRect(Offset.zero & size, glowPaint);

    final mistPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          Colors.white.withValues(alpha: 0.38),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, mistPaint);

    final contourPaint = Paint()
      ..color = _SetupPalette.stone.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final topRight = Path()
      ..moveTo(size.width * 0.82, size.height * 0.06)
      ..cubicTo(
        size.width * 0.9,
        size.height * 0.02,
        size.width * 0.98,
        size.height * 0.06,
        size.width * 1.04,
        size.height * 0.02,
      );
    canvas.drawPath(topRight, contourPaint);

    final bottomLeft = Path()
      ..moveTo(size.width * 0.04, size.height * 0.78)
      ..cubicTo(
        size.width * 0.18,
        size.height * 0.74,
        size.width * 0.28,
        size.height * 0.82,
        size.width * 0.4,
        size.height * 0.79,
      );
    canvas.drawPath(bottomLeft, contourPaint);

    final dustPaint = Paint()
      ..color = _SetupPalette.stone.withValues(alpha: 0.18)
      ..strokeCap = StrokeCap.round;
    for (final entry in [
      const Offset(34, 44),
      Offset(size.width - 56, 34),
      Offset(size.width - 42, size.height - 64),
      Offset(42, size.height - 48),
      Offset(size.width * 0.62, size.height * 0.16),
    ]) {
      canvas.drawCircle(entry, 2.1, dustPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ButtonTexturePainter extends CustomPainter {
  const _ButtonTexturePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final highlightPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.18),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, highlightPaint);

    final striationPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.07)
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    final baseY = size.height - 14;
    final path = Path()
      ..moveTo(20, baseY)
      ..cubicTo(
        size.width * 0.24,
        size.height - 6,
        size.width * 0.36,
        size.height - 18,
        size.width * 0.5,
        size.height - 12,
      )
      ..cubicTo(
        size.width * 0.66,
        size.height - 8,
        size.width * 0.8,
        size.height - 16,
        size.width - 24,
        size.height - 10,
      );
    canvas.drawPath(path, striationPaint);

    final speckPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.08)
      ..strokeCap = StrokeCap.round;
    for (final offset in [
      Offset(size.width * 0.18, size.height * 0.46),
      Offset(size.width * 0.32, size.height * 0.34),
      Offset(size.width * 0.58, size.height * 0.52),
      Offset(size.width * 0.74, size.height * 0.3),
      Offset(size.width * 0.86, size.height * 0.62),
    ]) {
      canvas.drawCircle(offset, 1.6, speckPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ArtifactLogoPainter extends CustomPainter {
  const _ArtifactLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final terracottaPaint = Paint()..color = _SetupPalette.primary;
    final darkTerracottaPaint = Paint()..color = _SetupPalette.primaryDark;
    final limestonePaint = Paint()..color = const Color(0xFFF6EEE3);
    final chipPaint = Paint()
      ..color = _SetupPalette.primaryDark.withValues(alpha: 0.26);
    final whiteFillPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.96);

    final shard = Path()
      ..moveTo(w * 0.42, h * 0.02)
      ..lineTo(w * 0.78, h * 0.14)
      ..lineTo(w * 0.92, h * 0.46)
      ..lineTo(w * 0.8, h * 0.72)
      ..lineTo(w * 0.48, h * 0.98)
      ..lineTo(w * 0.16, h * 0.72)
      ..lineTo(w * 0.1, h * 0.3)
      ..close();
    canvas.drawShadow(
      shard,
      _SetupPalette.primaryDark.withValues(alpha: 0.42),
      10,
      false,
    );
    canvas.drawPath(shard, terracottaPaint);

    final sidePiece = Path()
      ..moveTo(w * 0.8, h * 0.24)
      ..lineTo(w * 0.94, h * 0.34)
      ..lineTo(w * 0.9, h * 0.56)
      ..lineTo(w * 0.76, h * 0.48)
      ..close();
    canvas.drawPath(sidePiece, darkTerracottaPaint);

    final lowerLimestone = Path()
      ..moveTo(w * 0.12, h * 0.34)
      ..lineTo(w * 0.46, h * 0.28)
      ..lineTo(w * 0.78, h * 0.52)
      ..lineTo(w * 0.34, h * 0.8)
      ..lineTo(w * 0.14, h * 0.58)
      ..close();
    canvas.drawPath(lowerLimestone, limestonePaint);

    final crackBand = Path()
      ..moveTo(w * 0.49, h * 0.0)
      ..lineTo(w * 0.58, h * 0.0)
      ..lineTo(w * 0.62, h * 0.54)
      ..lineTo(w * 0.56, h * 0.56)
      ..close();
    canvas.drawPath(crackBand, whiteFillPaint);

    final edgeCrack = Path()
      ..moveTo(w * 0.62, h * 0.1)
      ..lineTo(w * 0.72, h * 0.12)
      ..lineTo(w * 0.76, h * 0.18)
      ..lineTo(w * 0.64, h * 0.18)
      ..close();
    canvas.drawPath(edgeCrack, whiteFillPaint);

    final creamBand = Path()
      ..moveTo(w * 0.12, h * 0.54)
      ..quadraticBezierTo(w * 0.34, h * 0.46, w * 0.6, h * 0.54)
      ..quadraticBezierTo(w * 0.76, h * 0.58, w * 0.84, h * 0.56)
      ..lineTo(w * 0.78, h * 0.74)
      ..quadraticBezierTo(w * 0.52, h * 0.78, w * 0.24, h * 0.72)
      ..quadraticBezierTo(w * 0.14, h * 0.68, w * 0.1, h * 0.68)
      ..close();
    canvas.drawPath(creamBand, limestonePaint);

    final patternPaint = Paint()
      ..color = _SetupPalette.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;

    final finePatternPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.024
      ..strokeCap = StrokeCap.round;

    final topWave1 = Path()
      ..moveTo(w * 0.2, h * 0.28)
      ..quadraticBezierTo(w * 0.38, h * 0.18, w * 0.62, h * 0.26)
      ..quadraticBezierTo(w * 0.72, h * 0.3, w * 0.82, h * 0.26);
    canvas.drawPath(topWave1, finePatternPaint);

    final topWave2 = Path()
      ..moveTo(w * 0.16, h * 0.38)
      ..quadraticBezierTo(w * 0.32, h * 0.3, w * 0.56, h * 0.38)
      ..quadraticBezierTo(w * 0.74, h * 0.44, w * 0.82, h * 0.4);
    canvas.drawPath(topWave2, finePatternPaint);

    for (var i = 0; i < 4; i++) {
      canvas.drawArc(
        Rect.fromLTWH(
          w * (0.36 + (i * 0.04)),
          h * (0.38 + (i * 0.01)),
          w * 0.32,
          h * 0.18,
        ),
        math.pi * 0.2,
        math.pi * 0.62,
        false,
        finePatternPaint,
      );
    }

    final lowerBandLine = Path()
      ..moveTo(w * 0.1, h * 0.62)
      ..quadraticBezierTo(w * 0.34, h * 0.54, w * 0.82, h * 0.64);
    canvas.drawPath(lowerBandLine, patternPaint);

    final swirlLeft = Path()
      ..moveTo(w * 0.16, h * 0.72)
      ..cubicTo(w * 0.22, h * 0.64, w * 0.36, h * 0.66, w * 0.36, h * 0.76)
      ..cubicTo(w * 0.36, h * 0.82, w * 0.3, h * 0.84, w * 0.26, h * 0.8)
      ..cubicTo(w * 0.22, h * 0.76, w * 0.24, h * 0.72, w * 0.28, h * 0.72);
    canvas.drawPath(swirlLeft, patternPaint);

    final swirlRight = Path()
      ..moveTo(w * 0.44, h * 0.74)
      ..cubicTo(w * 0.52, h * 0.64, w * 0.68, h * 0.68, w * 0.68, h * 0.78)
      ..cubicTo(w * 0.68, h * 0.84, w * 0.62, h * 0.86, w * 0.58, h * 0.82)
      ..cubicTo(w * 0.54, h * 0.78, w * 0.56, h * 0.74, w * 0.6, h * 0.74);
    canvas.drawPath(swirlRight, patternPaint);

    final creamCrackPaint = Paint()
      ..color = const Color(0xFFE9D8C5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.024
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.12, h * 0.5),
      Offset(w * 0.34, h * 0.4),
      creamCrackPaint,
    );
    canvas.drawLine(
      Offset(w * 0.24, h * 0.36),
      Offset(w * 0.12, h * 0.44),
      creamCrackPaint,
    );
    canvas.drawLine(
      Offset(w * 0.28, h * 0.44),
      Offset(w * 0.4, h * 0.48),
      creamCrackPaint,
    );

    for (final offset in [
      Offset(w * 0.14, h * 0.2),
      Offset(w * 0.22, h * 0.16),
      Offset(w * 0.88, h * 0.16),
      Offset(w * 0.96, h * 0.28),
      Offset(w * 0.9, h * 0.78),
      Offset(w * 0.78, h * 0.88),
    ]) {
      canvas.drawCircle(offset, w * 0.025, chipPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = _SetupPalette.stone.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    final dotPaint = Paint()
      ..color = _SetupPalette.primary.withValues(alpha: 0.22);

    const spacing = 26.0;
    for (double x = 0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = 0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    for (final dot in [
      Offset(spacing, spacing * 0.8),
      Offset(spacing * 2.4, spacing * 1.2),
      Offset(spacing * 1.6, spacing * 3.4),
      Offset(spacing * 3.6, spacing * 2.0),
      Offset(spacing * 4.2, spacing * 4.8),
    ]) {
      canvas.drawCircle(dot, 3.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ContourPainter extends CustomPainter {
  const _ContourPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final contourPaint = Paint()
      ..color = _SetupPalette.primary.withValues(alpha: 0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    for (var i = 0; i < 4; i++) {
      final inset = i * 16.0;
      final path = Path()
        ..moveTo(size.width * 0.18, inset)
        ..cubicTo(
          size.width * 0.04,
          size.height * 0.16 + inset,
          size.width * 0.02,
          size.height * 0.34 + inset,
          size.width * 0.22,
          size.height * 0.5 + inset * 0.4,
        )
        ..cubicTo(
          size.width * 0.44,
          size.height * 0.68,
          size.width * 0.72,
          size.height * 0.54,
          size.width,
          size.height * 0.7,
        );
      canvas.drawPath(path, contourPaint);
    }

    final dotPaint = Paint()
      ..color = _SetupPalette.primary.withValues(alpha: 0.28);
    for (var i = 0; i < 12; i++) {
      final t = i / 11;
      final x = size.width * 0.84 + (size.width * 0.12 * math.sin(t * 1.7));
      final y = size.height * (0.06 + (0.56 * t));
      canvas.drawCircle(Offset(x, y), 1.8, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ShardSketchPainter extends CustomPainter {
  const _ShardSketchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final outlinePaint = Paint()
      ..color = _SetupPalette.textMuted.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final hatchPaint = Paint()
      ..color = _SetupPalette.textMuted.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final shard = Path()
      ..moveTo(size.width * 0.16, size.height * 0.12)
      ..lineTo(size.width * 0.74, size.height * 0.06)
      ..lineTo(size.width * 0.88, size.height * 0.28)
      ..lineTo(size.width * 0.82, size.height * 0.62)
      ..lineTo(size.width * 0.58, size.height * 0.92)
      ..lineTo(size.width * 0.24, size.height * 0.78)
      ..lineTo(size.width * 0.08, size.height * 0.42)
      ..close();
    canvas.drawPath(shard, outlinePaint);

    for (var i = 0; i < 7; i++) {
      final start = Offset(size.width * (0.18 + i * 0.08), size.height * 0.22);
      final end = Offset(size.width * (0.1 + i * 0.1), size.height * 0.72);
      canvas.drawLine(start, end, hatchPaint);
    }

    canvas.drawLine(
      Offset(size.width * 0.34, size.height * 0.24),
      Offset(size.width * 0.72, size.height * 0.38),
      hatchPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.3, size.height * 0.52),
      Offset(size.width * 0.68, size.height * 0.64),
      hatchPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _VesselSketchPainter extends CustomPainter {
  const _VesselSketchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final contourPaint = Paint()
      ..color = _SetupPalette.textMuted.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final accentPaint = Paint()
      ..color = _SetupPalette.primary.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final dustPaint = Paint()
      ..color = _SetupPalette.primary.withValues(alpha: 0.18);

    final vessel = Path()
      ..moveTo(size.width * 0.12, size.height * 0.54)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.42,
        size.width * 0.42,
        size.height * 0.44,
      )
      ..quadraticBezierTo(
        size.width * 0.62,
        size.height * 0.46,
        size.width * 0.72,
        size.height * 0.6,
      )
      ..quadraticBezierTo(
        size.width * 0.78,
        size.height * 0.8,
        size.width * 0.6,
        size.height * 0.9,
      )
      ..lineTo(size.width * 0.22, size.height * 0.9)
      ..quadraticBezierTo(
        size.width * 0.04,
        size.height * 0.76,
        size.width * 0.12,
        size.height * 0.54,
      );
    canvas.drawPath(vessel, contourPaint);

    final rim = Rect.fromCenter(
      center: Offset(size.width * 0.42, size.height * 0.54),
      width: size.width * 0.44,
      height: size.height * 0.1,
    );
    canvas.drawArc(rim, 0, math.pi, false, contourPaint);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(size.width * 0.42, size.height * 0.54),
        width: size.width * 0.32,
        height: size.height * 0.06,
      ),
      0,
      math.pi,
      false,
      accentPaint,
    );

    for (var i = 0; i < 4; i++) {
      canvas.drawArc(
        Rect.fromLTWH(
          size.width * 0.18 + i * 12,
          size.height * 0.58 + i * 8,
          size.width * 0.34,
          size.height * 0.18,
        ),
        math.pi * 0.12,
        math.pi * 0.78,
        false,
        accentPaint,
      );
    }

    for (final offset in [
      Offset(size.width * 0.02, size.height * 0.48),
      Offset(size.width * 0.12, size.height * 0.34),
      Offset(size.width * 0.88, size.height * 0.72),
      Offset(size.width * 0.92, size.height * 0.86),
      Offset(size.width * 0.72, size.height * 0.36),
      Offset(size.width * 0.8, size.height * 0.26),
    ]) {
      canvas.drawCircle(offset, 2.2, dustPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
