import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../auth/providers/auth_provider.dart';
import '../widgets/supervisor_ui.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _showCurrentPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;
  bool _isSubmitting = false;
  bool _isSuccess = false;

  String? _currentPasswordError;
  String? _newPasswordError;
  String? _confirmPasswordError;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    final currentPassword = _currentPasswordController.text.trim();
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    final currentPasswordError = currentPassword.isEmpty
        ? 'Enter your current password.'
        : null;
    final newPasswordError = newPassword.length < 8
        ? 'Password must be at least 8 characters.'
        : newPassword == currentPassword && currentPassword.isNotEmpty
        ? 'New password must be different from the current password.'
        : null;
    final confirmPasswordError = confirmPassword != newPassword
        ? 'Passwords do not match.'
        : null;

    setState(() {
      _currentPasswordError = currentPasswordError;
      _newPasswordError = newPasswordError;
      _confirmPasswordError = confirmPasswordError;
    });

    if (currentPasswordError != null ||
        newPasswordError != null ||
        confirmPasswordError != null) {
      return;
    }

    final authProvider = context.read<AuthProvider>();
    authProvider.clearError();

    setState(() => _isSubmitting = true);

    final success = await authProvider.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isSubmitting = false;
      _isSuccess = success;
    });

    if (success) {
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    }
  }

  void _clearFieldError({
    bool clearCurrent = false,
    bool clearNew = false,
    bool clearConfirm = false,
  }) {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.errorMessage != null) {
      authProvider.clearError();
    }

    if (_currentPasswordError == null &&
        _newPasswordError == null &&
        _confirmPasswordError == null) {
      return;
    }

    setState(() {
      if (clearCurrent) {
        _currentPasswordError = null;
      }
      if (clearNew) {
        _newPasswordError = null;
      }
      if (clearConfirm) {
        _confirmPasswordError = null;
      }
      if (clearNew &&
          _confirmPasswordController.text == _newPasswordController.text) {
        _confirmPasswordError = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final authError = context.watch<AuthProvider>().errorMessage;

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
                            title: 'Change Password',
                            onBackPressed: () => context.pop(),
                          ),
                          SizedBox(height: compact ? 18 : 20),
                          Text(
                            _isSuccess
                                ? 'Password Updated'
                                : 'Update Your Password',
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
                                ? 'Your password has been changed through the authenticated API session.'
                                : 'Create a new secure password for your supervisor account.',
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textMuted,
                              fontSize: compact ? 12.4 : 12.9,
                              fontWeight: FontWeight.w500,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SupervisorSurfaceCard(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              child: _isSuccess
                                  ? _SuccessState(
                                      key: const ValueKey('success'),
                                      onBackToAccount: () => context.pop(),
                                    )
                                  : Column(
                                      key: const ValueKey('form'),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _PasswordField(
                                          label: 'Current Password',
                                          hintText:
                                              'Enter your current password',
                                          controller:
                                              _currentPasswordController,
                                          obscureText: !_showCurrentPassword,
                                          icon: Icons.lock_outline_rounded,
                                          errorText: _currentPasswordError,
                                          onChanged: (_) => _clearFieldError(
                                            clearCurrent: true,
                                          ),
                                          onToggleVisibility: () {
                                            setState(() {
                                              _showCurrentPassword =
                                                  !_showCurrentPassword;
                                            });
                                          },
                                        ),
                                        const SizedBox(height: 14),
                                        _PasswordField(
                                          label: 'New Password',
                                          hintText: 'Create a new password',
                                          controller: _newPasswordController,
                                          obscureText: !_showNewPassword,
                                          icon: Icons.key_rounded,
                                          helperText:
                                              'Use at least 8 characters.',
                                          errorText: _newPasswordError,
                                          onChanged: (_) =>
                                              _clearFieldError(clearNew: true),
                                          onToggleVisibility: () {
                                            setState(() {
                                              _showNewPassword =
                                                  !_showNewPassword;
                                            });
                                          },
                                        ),
                                        const SizedBox(height: 14),
                                        _PasswordField(
                                          label: 'Confirm New Password',
                                          hintText:
                                              'Re-enter your new password',
                                          controller:
                                              _confirmPasswordController,
                                          obscureText: !_showConfirmPassword,
                                          icon: Icons.verified_user_outlined,
                                          errorText: _confirmPasswordError,
                                          onChanged: (_) => _clearFieldError(
                                            clearConfirm: true,
                                          ),
                                          onSubmitted: (_) => _submit(),
                                          onToggleVisibility: () {
                                            setState(() {
                                              _showConfirmPassword =
                                                  !_showConfirmPassword;
                                            });
                                          },
                                        ),
                                        if (authError != null) ...[
                                          const SizedBox(height: 12),
                                          Text(
                                            authError,
                                            style: GoogleFonts.poppins(
                                              color:
                                                  SupervisorPalette.primaryDark,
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
                                  ? 'Updating Password...'
                                  : 'Update Password',
                              icon: Icons.lock_reset_rounded,
                              onPressed: _isSubmitting ? null : _submit,
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: SupervisorTextButton(
                                label: 'Back',
                                onPressed: () => context.pop(),
                              ),
                            ),
                          ] else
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
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.label,
    required this.hintText,
    required this.controller,
    required this.obscureText,
    required this.icon,
    required this.onToggleVisibility,
    this.helperText,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final String hintText;
  final TextEditingController controller;
  final bool obscureText;
  final IconData icon;
  final VoidCallback onToggleVisibility;
  final String? helperText;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;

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
          obscureText: obscureText,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          cursorColor: SupervisorPalette.primary,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 14.4,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted.withValues(alpha: 0.66),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            helperText: helperText,
            helperStyle: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 11.6,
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
              child: _IconBadge(icon: icon),
            ),
            prefixIconConstraints: const BoxConstraints.tightFor(
              width: 58,
              height: 52,
            ),
            suffixIcon: IconButton(
              onPressed: onToggleVisibility,
              splashRadius: 20,
              icon: Icon(
                obscureText
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20,
                color: SupervisorPalette.textMuted,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: hasError
                    ? SupervisorPalette.primaryDark.withValues(alpha: 0.9)
                    : Colors.white.withValues(alpha: 0.74),
                width: hasError ? 1.2 : 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: hasError
                    ? SupervisorPalette.primaryDark
                    : SupervisorPalette.primary,
                width: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: SupervisorPalette.border.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: SupervisorPalette.primary),
    );
  }
}

class _SuccessState extends StatelessWidget {
  const _SuccessState({super.key, required this.onBackToAccount});

  final VoidCallback onBackToAccount;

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
            Icons.verified_rounded,
            size: 28,
            color: SupervisorPalette.success,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Password Updated',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your new password is now active for future authenticated sessions.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 13.2,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        SupervisorPrimaryButton(
          label: 'Back to Account',
          icon: Icons.person_outline_rounded,
          onPressed: onBackToAccount,
        ),
      ],
    );
  }
}
