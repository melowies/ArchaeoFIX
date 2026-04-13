import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/providers/auth_provider.dart';
import '../../../home/presentation/widgets/supervisor_ui.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../widgets/expert_review_ui.dart';

class ExpertSettingsPage extends StatefulWidget {
  const ExpertSettingsPage({super.key});

  @override
  State<ExpertSettingsPage> createState() => _ExpertSettingsPageState();
}

class _ExpertSettingsPageState extends State<ExpertSettingsPage> {
  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.14),
      builder: (dialogContext) {
        return const FieldStaffConfirmationDialog(
          title: 'Sign Out',
          message:
              'Sign out of this expert review session on this device? You can sign back in at any time.',
          confirmLabel: 'Sign Out',
          icon: Icons.logout_rounded,
          destructive: true,
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    await context.read<AuthProvider>().logout();
    if (!mounted) {
      return;
    }

    context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final membership = user?.activeMembership;
    final displayName = user?.displayName ?? 'Expert Archaeologist';
    final displayEmail = _valueOrFallback(user?.email, 'Not available');
    final roleLabel = _valueOrFallback(
      membership?.role,
      user?.isExpertArchaeologist == true
          ? 'Expert Archaeologist'
          : (user?.accountBadge ?? 'Expert Archaeologist'),
    );
    final siteName = _valueOrFallback(
      membership?.siteName,
      _valueOrFallback(user?.activeSiteName, 'No active site selected'),
    );
    final siteCode = _valueOrFallback(
      membership?.siteCode,
      _valueOrFallback(user?.activeSiteCode, 'No code assigned'),
    );
    final siteStatus = _siteStatusLabel(
      membership?.siteStatus,
      fallback: 'Active membership',
    );
    final membershipsCount = (user?.siteMemberships.length ?? 0) > 0
        ? user!.siteMemberships.length
        : membership != null
        ? 1
        : 0;

    return ExpertReviewDetailScaffold(
      title: 'Expert Settings',
      fallbackRoute: AppRoutes.expertDashboard,
      childrenBuilder: (context, compact) {
        return [
          Text(
            'Manage your expert review workspace, excavation context, and secure account access.',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: compact ? 12.4 : 12.9,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
          SizedBox(height: compact ? 16 : 18),
          _ExpertSettingsHeroCard(
            displayName: displayName,
            roleLabel: roleLabel,
            email: displayEmail,
            siteName: siteName,
            siteCode: siteCode,
            siteStatus: siteStatus,
            membershipsCount: membershipsCount,
          ),
          SizedBox(height: compact ? 14 : 16),
          const SupervisorSectionLabel(title: 'Account Overview'),
          const SizedBox(height: 8),
          SupervisorSurfaceCard(
            child: Column(
              children: [
                _ExpertSettingsInfoRow(
                  icon: Icons.mail_outline_rounded,
                  label: 'Email',
                  value: displayEmail,
                ),
                const _ExpertSettingsDivider(),
                _ExpertSettingsInfoRow(
                  icon: Icons.badge_outlined,
                  label: 'Current Role',
                  value: roleLabel,
                ),
                const _ExpertSettingsDivider(),
                _ExpertSettingsInfoRow(
                  icon: Icons.place_outlined,
                  label: 'Active Site',
                  value: siteName,
                ),
                const _ExpertSettingsDivider(),
                _ExpertSettingsInfoRow(
                  icon: Icons.grid_view_rounded,
                  label: 'Site Code',
                  value: siteCode,
                ),
                const _ExpertSettingsDivider(),
                _ExpertSettingsInfoRow(
                  icon: Icons.layers_outlined,
                  label: 'Available Memberships',
                  value: membershipsCount == 1
                      ? '1 site membership'
                      : '$membershipsCount site memberships',
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 14 : 16),
          const SupervisorSectionLabel(title: 'Actions'),
          const SizedBox(height: 8),
          FieldStaffSettingsSection(
            children: [
              FieldStaffSettingsRow(
                icon: Icons.lock_outline_rounded,
                title: 'Change Password',
                subtitle:
                    'Update the password used for this expert review account.',
                onTap: () =>
                    context.push(AppRoutes.expertSettingsChangePassword),
              ),
              FieldStaffSettingsRow(
                icon: Icons.swap_horiz_rounded,
                title: 'Switch Active Site',
                subtitle:
                    'Move to another excavation membership without signing out.',
                onTap: () => context.push(AppRoutes.switchSite),
              ),
              FieldStaffSettingsRow(
                icon: Icons.logout_rounded,
                title: 'Sign Out',
                subtitle:
                    'End the current expert session on this device and return to sign in.',
                destructive: true,
                onTap: _signOut,
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: SupervisorPalette.primaryDark,
                ),
              ),
            ],
          ),
        ];
      },
    );
  }
}

class ExpertChangePasswordPage extends StatefulWidget {
  const ExpertChangePasswordPage({super.key});

  @override
  State<ExpertChangePasswordPage> createState() =>
      _ExpertChangePasswordPageState();
}

class _ExpertChangePasswordPageState extends State<ExpertChangePasswordPage> {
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
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    return ExpertReviewDetailScaffold(
      title: 'Change Password',
      fallbackRoute: AppRoutes.expertSettings,
      childrenBuilder: (context, compact) {
        return [
          Text(
            _isSuccess ? 'Password Updated' : 'Secure Your Expert Session',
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
                ? 'Your password has been changed through the authenticated expert account session.'
                : 'Create a new secure password for your expert archaeology workspace.',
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
                  ? _ExpertPasswordSuccessState(
                      key: const ValueKey('success'),
                      onBackToSettings: () => context.pop(),
                    )
                  : Column(
                      key: const ValueKey('form'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ExpertPasswordField(
                          label: 'Current Password',
                          hintText: 'Enter your current password',
                          controller: _currentPasswordController,
                          obscureText: !_showCurrentPassword,
                          icon: Icons.lock_outline_rounded,
                          errorText: _currentPasswordError,
                          onChanged: (_) =>
                              _clearFieldError(clearCurrent: true),
                          onToggleVisibility: () {
                            setState(() {
                              _showCurrentPassword = !_showCurrentPassword;
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        _ExpertPasswordField(
                          label: 'New Password',
                          hintText: 'Create a new password',
                          controller: _newPasswordController,
                          obscureText: !_showNewPassword,
                          icon: Icons.lock_reset_rounded,
                          errorText: _newPasswordError,
                          onChanged: (_) => _clearFieldError(clearNew: true),
                          onToggleVisibility: () {
                            setState(() {
                              _showNewPassword = !_showNewPassword;
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        _ExpertPasswordField(
                          label: 'Confirm Password',
                          hintText: 'Re-enter the new password',
                          controller: _confirmPasswordController,
                          obscureText: !_showConfirmPassword,
                          icon: Icons.verified_user_outlined,
                          errorText: _confirmPasswordError,
                          onChanged: (_) =>
                              _clearFieldError(clearConfirm: true),
                          onToggleVisibility: () {
                            setState(() {
                              _showConfirmPassword = !_showConfirmPassword;
                            });
                          },
                        ),
                        if (authError != null &&
                            authError.trim().isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _ExpertInlineErrorBanner(message: authError),
                        ],
                        const SizedBox(height: 18),
                        SupervisorPrimaryButton(
                          label: _isSubmitting
                              ? 'Updating Password...'
                              : 'Save Password',
                          icon: Icons.lock_outline_rounded,
                          onPressed: _isSubmitting ? null : _submit,
                        ),
                      ],
                    ),
            ),
          ),
          SizedBox(height: keyboardInset > 0 ? keyboardInset + 14 : 0),
        ];
      },
    );
  }
}

class _ExpertSettingsHeroCard extends StatelessWidget {
  const _ExpertSettingsHeroCard({
    required this.displayName,
    required this.roleLabel,
    required this.email,
    required this.siteName,
    required this.siteCode,
    required this.siteStatus,
    required this.membershipsCount,
  });

  final String displayName;
  final String roleLabel;
  final String email;
  final String siteName;
  final String siteCode;
  final String siteStatus;
  final int membershipsCount;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      padding: EdgeInsets.zero,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF7ECE2), Color(0xFFF2E2D5), Color(0xFFF6ECE3)],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -10,
              top: -10,
              child: IgnorePointer(
                child: SizedBox(
                  width: 94,
                  height: 94,
                  child: Stack(
                    children: [
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          width: 74,
                          height: 74,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: SupervisorPalette.primary.withValues(
                              alpha: 0.03,
                            ),
                            border: Border.all(
                              color: SupervisorPalette.primary.withValues(
                                alpha: 0.14,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 18,
                        top: 18,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: SupervisorPalette.primary.withValues(
                                alpha: 0.08,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ExpertHeroPill(
                      icon: Icons.workspace_premium_outlined,
                      label: roleLabel,
                      accent: SupervisorPalette.primary,
                    ),
                    _ExpertHeroPill(
                      icon: Icons.place_outlined,
                      label: siteStatus,
                      accent: SupervisorPalette.textMuted,
                      filled: false,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  displayName,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  email,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ExpertMetaChip(
                      icon: Icons.location_on_outlined,
                      label: siteName,
                    ),
                    _ExpertMetaChip(
                      icon: Icons.grid_view_rounded,
                      label: siteCode,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        height: 38,
                        width: 38,
                        decoration: BoxDecoration(
                          color: SupervisorPalette.primary.withValues(
                            alpha: 0.10,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.layers_outlined,
                          size: 19,
                          color: SupervisorPalette.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              membershipsCount == 1
                                  ? '1 excavation membership available'
                                  : '$membershipsCount excavation memberships available',
                              style: GoogleFonts.poppins(
                                color: SupervisorPalette.textPrimary,
                                fontSize: 13.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Use site switching when you need to move between review contexts.',
                              style: GoogleFonts.poppins(
                                color: SupervisorPalette.textMuted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpertHeroPill extends StatelessWidget {
  const _ExpertHeroPill({
    required this.icon,
    required this.label,
    required this.accent,
    this.filled = true,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: filled ? accent.withValues(alpha: 0.11) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: filled ? 0.18 : 0.10),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: filled ? accent : SupervisorPalette.textMuted,
              fontSize: 11.3,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpertMetaChip extends StatelessWidget {
  const _ExpertMetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: SupervisorPalette.primary),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textPrimary,
                fontSize: 11.7,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpertSettingsInfoRow extends StatelessWidget {
  const _ExpertSettingsInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 40,
            width: 40,
            decoration: BoxDecoration(
              color: SupervisorPalette.border.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(14),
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
                    fontSize: 11.3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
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

class _ExpertPasswordField extends StatelessWidget {
  const _ExpertPasswordField({
    required this.label,
    required this.hintText,
    required this.controller,
    required this.obscureText,
    required this.icon,
    required this.onToggleVisibility,
    this.errorText,
    this.onChanged,
  });

  final String label;
  final String hintText;
  final TextEditingController controller;
  final bool obscureText;
  final IconData icon;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final VoidCallback onToggleVisibility;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 12.8,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: obscureText,
          onChanged: onChanged,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted.withValues(alpha: 0.86),
              fontSize: 12.8,
              fontWeight: FontWeight.w500,
            ),
            errorText: errorText,
            prefixIcon: Icon(icon, color: SupervisorPalette.primary, size: 18),
            suffixIcon: IconButton(
              onPressed: onToggleVisibility,
              icon: Icon(
                obscureText
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: SupervisorPalette.textMuted,
                size: 18,
              ),
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.36),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.92),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.92),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(color: SupervisorPalette.primary),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(
                color: SupervisorPalette.primaryDark,
              ),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(
                color: SupervisorPalette.primaryDark,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ExpertInlineErrorBanner extends StatelessWidget {
  const _ExpertInlineErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: SupervisorPalette.primaryDark.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: SupervisorPalette.primaryDark.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              size: 18,
              color: SupervisorPalette.primaryDark,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.primaryDark,
                fontSize: 12.1,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpertPasswordSuccessState extends StatelessWidget {
  const _ExpertPasswordSuccessState({
    super.key,
    required this.onBackToSettings,
  });

  final VoidCallback onBackToSettings;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 58,
          width: 58,
          decoration: BoxDecoration(
            color: SupervisorPalette.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.check_rounded,
            size: 28,
            color: SupervisorPalette.primary,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Password updated successfully',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your expert review account now uses the new password for future sign-ins.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 12.4,
            fontWeight: FontWeight.w500,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 18),
        SupervisorPrimaryButton(
          label: 'Back To Settings',
          icon: Icons.arrow_back_rounded,
          onPressed: onBackToSettings,
        ),
      ],
    );
  }
}

class _ExpertSettingsDivider extends StatelessWidget {
  const _ExpertSettingsDivider();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 10,
      child: Divider(color: SupervisorPalette.border.withValues(alpha: 0.88)),
    );
  }
}

String _valueOrFallback(String? value, String fallback) {
  final resolved = value?.trim() ?? '';
  return resolved.isEmpty ? fallback : resolved;
}

String _siteStatusLabel(String? value, {required String fallback}) {
  final resolved = value?.trim() ?? '';
  if (resolved.isEmpty) {
    return fallback;
  }

  return resolved
      .replaceAll('_', ' ')
      .split(' ')
      .where((part) => part.isNotEmpty)
      .map(
        (part) => '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}',
      )
      .join(' ');
}
