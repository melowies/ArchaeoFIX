import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/data/models/user_model.dart';
import '../../../auth/providers/auth_provider.dart';
import '../../../home/presentation/widgets/field_staff_ui.dart';
import '../../../home/presentation/widgets/supervisor_ui.dart';

final _fieldStaffSettingsStore = _FieldStaffSettingsStore();

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AccountSettingsPage();
  }
}

class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage({super.key});

  @override
  State<AccountSettingsPage> createState() => _AccountSettingsPageState();
}

class _AccountSettingsPageState extends State<AccountSettingsPage> {
  Future<void> _showChangeNameDialog(_FieldStaffAccountProfile profile) async {
    final updatedName = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.14),
      builder: (dialogContext) {
        return FieldStaffChangeNameDialog(initialName: profile.fullName);
      },
    );

    if (updatedName == null || updatedName.trim().isEmpty || !mounted) {
      return;
    }

    final authProvider = context.read<AuthProvider>();
    authProvider.clearError();
    final updatedUser = await authProvider.updateProfile(
      fullName: updatedName.trim(),
    );
    if (!mounted) {
      return;
    }

    if (updatedUser == null) {
      final message =
          authProvider.errorMessage ?? 'Unable to update your name right now.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    _fieldStaffSettingsStore.updateName(updatedUser.fullName);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Name updated.')));
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.14),
      builder: (dialogContext) {
        return const FieldStaffConfirmationDialog(
          title: 'Sign Out',
          message:
              'Sign out of this excavation session on this device? You can sign back in at any time.',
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
    _fieldStaffSettingsStore.seedFromUser(
      context.read<AuthProvider>().currentUser,
    );

    return FieldStaffDetailScaffold(
      title: 'Account Settings',
      fallbackRoute: AppRoutes.home,
      childrenBuilder: (context, compact) {
        return [
          ValueListenableBuilder<_FieldStaffAccountProfile>(
            valueListenable: _fieldStaffSettingsStore.profile,
            builder: (context, profile, child) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SupervisorSectionLabel(title: 'Account Info'),
                  const SizedBox(height: 8),
                  _FieldStaffAccountInfoCard(profile: profile),
                  const SizedBox(height: 14),
                  const SupervisorSectionLabel(title: 'Actions'),
                  const SizedBox(height: 8),
                  FieldStaffSettingsSection(
                    children: [
                      FieldStaffSettingsRow(
                        icon: Icons.edit_outlined,
                        title: 'Change Name',
                        subtitle:
                            'Update the full name shown across your field session.',
                        onTap: () => _showChangeNameDialog(profile),
                      ),
                      FieldStaffSettingsRow(
                        icon: Icons.lock_reset_rounded,
                        title: 'Change Password',
                        subtitle:
                            'Open the password form for this field staff account.',
                        onTap: () =>
                            context.push(AppRoutes.settingsChangePassword),
                      ),
                      FieldStaffSettingsRow(
                        icon: Icons.logout_rounded,
                        title: 'Sign Out',
                        subtitle:
                            'End the current session on this device and return to sign in.',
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
                ],
              );
            },
          ),
        ];
      },
    );
  }
}

class FieldStaffChangePasswordPage extends StatefulWidget {
  const FieldStaffChangePasswordPage({super.key});

  @override
  State<FieldStaffChangePasswordPage> createState() =>
      _FieldStaffChangePasswordPageState();
}

class _FieldStaffChangePasswordPageState
    extends State<FieldStaffChangePasswordPage> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? _currentPasswordError;
  String? _newPasswordError;
  String? _confirmPasswordError;
  bool _showCurrentPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;
  bool _isSaving = false;
  bool _isSuccess = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _clearErrors({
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

  Future<void> _savePassword() async {
    FocusScope.of(context).unfocus();

    final currentPassword = _currentPasswordController.text.trim();
    final newPassword = _newPasswordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    final currentError = currentPassword.isEmpty
        ? 'Enter your current password.'
        : null;
    final newError = newPassword.length < 8
        ? 'Password must be at least 8 characters.'
        : newPassword == currentPassword && currentPassword.isNotEmpty
        ? 'New password must be different from the current password.'
        : null;
    final confirmError = confirmPassword.isEmpty
        ? 'Confirm your new password.'
        : confirmPassword != newPassword
        ? 'New password and confirmation do not match.'
        : null;

    setState(() {
      _currentPasswordError = currentError;
      _newPasswordError = newError;
      _confirmPasswordError = confirmError;
    });

    if (currentError != null || newError != null || confirmError != null) {
      return;
    }

    final authProvider = context.read<AuthProvider>();
    authProvider.clearError();

    setState(() => _isSaving = true);

    final success = await authProvider.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isSaving = false;
      _isSuccess = success;
    });

    if (success) {
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authError = context.watch<AuthProvider>().errorMessage;

    return FieldStaffDetailScaffold(
      title: 'Change Password',
      fallbackRoute: AppRoutes.settingsAccount,
      childrenBuilder: (context, compact) {
        return [
          SupervisorSurfaceCard(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _isSuccess
                  ? _FieldStaffPasswordSuccessCard(
                      key: const ValueKey('password-success'),
                      onBackPressed: () => context.pop(),
                    )
                  : Column(
                      key: const ValueKey('password-form'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Update your password for this field staff account.',
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textMuted,
                            fontSize: compact ? 12.2 : 12.8,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _FieldStaffPasswordField(
                          label: 'Current Password',
                          hintText: 'Enter your current password',
                          controller: _currentPasswordController,
                          obscureText: !_showCurrentPassword,
                          icon: Icons.lock_outline_rounded,
                          errorText: _currentPasswordError,
                          onChanged: (_) => _clearErrors(clearCurrent: true),
                          onToggleVisibility: () {
                            setState(() {
                              _showCurrentPassword = !_showCurrentPassword;
                            });
                          },
                        ),
                        const SizedBox(height: 14),
                        _FieldStaffPasswordField(
                          label: 'New Password',
                          hintText: 'Enter your new password',
                          controller: _newPasswordController,
                          obscureText: !_showNewPassword,
                          icon: Icons.key_rounded,
                          errorText: _newPasswordError,
                          onChanged: (_) => _clearErrors(clearNew: true),
                          onToggleVisibility: () {
                            setState(() {
                              _showNewPassword = !_showNewPassword;
                            });
                          },
                        ),
                        const SizedBox(height: 14),
                        _FieldStaffPasswordField(
                          label: 'Confirm New Password',
                          hintText: 'Confirm your new password',
                          controller: _confirmPasswordController,
                          obscureText: !_showConfirmPassword,
                          icon: Icons.verified_user_outlined,
                          errorText: _confirmPasswordError,
                          onChanged: (_) => _clearErrors(clearConfirm: true),
                          onToggleVisibility: () {
                            setState(() {
                              _showConfirmPassword = !_showConfirmPassword;
                            });
                          },
                        ),
                        if (authError != null &&
                            authError.trim().isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _FieldStaffInlineErrorBanner(message: authError),
                        ],
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 16),
          if (!_isSuccess) ...[
            SupervisorPrimaryButton(
              label: _isSaving ? 'Saving Password...' : 'Save Password',
              icon: Icons.lock_reset_rounded,
              onPressed: _isSaving ? null : _savePassword,
            ),
            const SizedBox(height: 10),
            Center(
              child: SupervisorTextButton(
                label: 'Cancel',
                onPressed: () => context.pop(),
              ),
            ),
          ],
        ];
      },
    );
  }
}

class FieldStaffSettingsSection extends StatelessWidget {
  const FieldStaffSettingsSection({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class FieldStaffSettingsRow extends StatelessWidget {
  const FieldStaffSettingsRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final accentColor = destructive
        ? SupervisorPalette.primaryDark
        : SupervisorPalette.primary;
    final titleColor = destructive
        ? SupervisorPalette.primaryDark
        : SupervisorPalette.textPrimary;

    return Opacity(
      opacity: enabled ? 1 : 0.58,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.34),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 40,
                  width: 40,
                  decoration: BoxDecoration(
                    color: destructive
                        ? SupervisorPalette.primaryDark.withValues(alpha: 0.10)
                        : SupervisorPalette.border.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 19, color: accentColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.poppins(
                            color: titleColor,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textMuted,
                            fontSize: 11.9,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child:
                      trailing ??
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: SupervisorPalette.textMuted,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FieldStaffChangeNameDialog extends StatefulWidget {
  const FieldStaffChangeNameDialog({super.key, required this.initialName});

  final String initialName;

  @override
  State<FieldStaffChangeNameDialog> createState() =>
      _FieldStaffChangeNameDialogState();
}

class _FieldStaffChangeNameDialogState
    extends State<FieldStaffChangeNameDialog> {
  late final TextEditingController _nameController;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _nameError = 'Enter your full name.');
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: SupervisorSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  height: 46,
                  width: 46,
                  decoration: BoxDecoration(
                    color: SupervisorPalette.border.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.edit_outlined,
                    size: 22,
                    color: SupervisorPalette.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Change Name',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Update the name shown across your field staff account.',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.6,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            _FieldStaffTextField(
              label: 'Full Name',
              hintText: 'Enter your full name',
              controller: _nameController,
              icon: Icons.person_outline_rounded,
              errorText: _nameError,
              onChanged: (_) {
                if (_nameError != null) {
                  setState(() => _nameError = null);
                }
              },
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _FieldStaffDialogButton(
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _FieldStaffDialogButton(
                    label: 'Save',
                    filled: true,
                    onTap: _save,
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

class FieldStaffConfirmationDialog extends StatelessWidget {
  const FieldStaffConfirmationDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.icon,
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final IconData icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final accentColor = destructive
        ? SupervisorPalette.primaryDark
        : SupervisorPalette.primary;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: SupervisorSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  height: 46,
                  width: 46,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 22, color: accentColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              message,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.6,
                fontWeight: FontWeight.w500,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _FieldStaffDialogButton(
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _FieldStaffDialogButton(
                    label: confirmLabel,
                    filled: true,
                    destructive: destructive,
                    onTap: () => Navigator.of(context).pop(true),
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

class _FieldStaffAccountInfoCard extends StatelessWidget {
  const _FieldStaffAccountInfoCard({required this.profile});

  final _FieldStaffAccountProfile profile;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        children: [
          _FieldStaffInfoRow(label: 'Full Name', value: profile.fullName),
          const SizedBox(height: 10),
          _FieldStaffInfoRow(label: 'Email', value: profile.email),
          const SizedBox(height: 10),
          _FieldStaffInfoRow(label: 'Role', value: profile.roleLabel),
          const SizedBox(height: 10),
          _FieldStaffInfoRow(label: 'Active Site', value: profile.activeSite),
          const SizedBox(height: 10),
          _FieldStaffInfoRow(label: 'Site Code', value: profile.siteCode),
        ],
      ),
    );
  }
}

class _FieldStaffInfoRow extends StatelessWidget {
  const _FieldStaffInfoRow({required this.label, required this.value});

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
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 11.4,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 13.6,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldStaffPasswordField extends StatelessWidget {
  const _FieldStaffPasswordField({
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
  final VoidCallback onToggleVisibility;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return _FieldStaffTextField(
      label: label,
      hintText: hintText,
      controller: controller,
      obscureText: obscureText,
      icon: icon,
      errorText: errorText,
      onChanged: onChanged,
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
    );
  }
}

class _FieldStaffTextField extends StatelessWidget {
  const _FieldStaffTextField({
    required this.label,
    required this.hintText,
    required this.controller,
    required this.icon,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
    this.obscureText = false,
    this.suffixIcon,
  });

  final String label;
  final String hintText;
  final TextEditingController controller;
  final IconData icon;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool obscureText;
  final Widget? suffixIcon;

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
            fontSize: 14.2,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted.withValues(alpha: 0.66),
              fontSize: 13.8,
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
              child: _FieldStaffInputBadge(icon: icon),
            ),
            prefixIconConstraints: const BoxConstraints.tightFor(
              width: 58,
              height: 52,
            ),
            suffixIcon: suffixIcon,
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

class _FieldStaffPasswordSuccessCard extends StatelessWidget {
  const _FieldStaffPasswordSuccessCard({
    super.key,
    required this.onBackPressed,
  });

  final VoidCallback onBackPressed;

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
          'Your password has been changed through the authenticated field staff session.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        SupervisorPrimaryButton(
          label: 'Back to Account',
          icon: Icons.person_outline_rounded,
          onPressed: onBackPressed,
        ),
      ],
    );
  }
}

class _FieldStaffInlineErrorBanner extends StatelessWidget {
  const _FieldStaffInlineErrorBanner({required this.message});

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

class _FieldStaffDialogButton extends StatelessWidget {
  const _FieldStaffDialogButton({
    required this.label,
    required this.onTap,
    this.filled = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool filled;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final accentColor = destructive
        ? SupervisorPalette.primaryDark
        : SupervisorPalette.primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: filled ? accentColor : Colors.white.withValues(alpha: 0.32),
            border: Border.all(
              color: filled
                  ? accentColor
                  : Colors.white.withValues(alpha: 0.88),
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                color: filled ? Colors.white : SupervisorPalette.textPrimary,
                fontSize: 13.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldStaffInputBadge extends StatelessWidget {
  const _FieldStaffInputBadge({required this.icon});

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

class _FieldStaffSettingsStore {
  final ValueNotifier<_FieldStaffAccountProfile> profile =
      ValueNotifier<_FieldStaffAccountProfile>(
        const _FieldStaffAccountProfile.empty(),
      );

  String? _seededUserKey;

  void seedFromUser(User? user) {
    final userKey =
        '${user?.id ?? 'mock'}|${user?.fullName ?? ''}|${user?.email ?? ''}|'
        '${user?.activeSiteId ?? ''}|${user?.activeSiteStatus ?? ''}';
    if (_seededUserKey == userKey) {
      return;
    }

    _seededUserKey = userKey;
    profile.value = _FieldStaffAccountProfile.fromUser(user);
  }

  void updateName(String fullName) {
    profile.value = profile.value.copyWith(fullName: fullName.trim());
  }
}

class _FieldStaffAccountProfile {
  const _FieldStaffAccountProfile({
    required this.fullName,
    required this.email,
    required this.roleLabel,
    required this.activeSite,
    required this.siteCode,
    required this.siteStatus,
    required this.siteStatusLabel,
    required this.permitStatusLine,
  });

  const _FieldStaffAccountProfile.empty()
    : fullName = 'Not available',
      email = 'Not available',
      roleLabel = 'Not available',
      activeSite = 'No active site',
      siteCode = 'Not available',
      siteStatus = 'UNKNOWN',
      siteStatusLabel = 'Unknown',
      permitStatusLine = 'Permit information unavailable';

  final String fullName;
  final String email;
  final String roleLabel;
  final String activeSite;
  final String siteCode;
  final String siteStatus;
  final String siteStatusLabel;
  final String permitStatusLine;

  String get initials {
    final parts = fullName
        .split(RegExp(r'\s+'))
        .where((part) => part.trim().isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) {
      return 'AF';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  _FieldStaffAccountProfile copyWith({String? fullName}) {
    return _FieldStaffAccountProfile(
      fullName: fullName ?? this.fullName,
      email: email,
      roleLabel: roleLabel,
      activeSite: activeSite,
      siteCode: siteCode,
      siteStatus: siteStatus,
      siteStatusLabel: siteStatusLabel,
      permitStatusLine: permitStatusLine,
    );
  }

  factory _FieldStaffAccountProfile.fromUser(User? user) {
    if (user == null) {
      return const _FieldStaffAccountProfile.empty();
    }

    final status = _normalizedStatus(user.activeSiteStatus);
    final statusLabel = supervisorStatusVisual(status).label;
    final permitExpiry = _parsePermitDate(
      user.activeMembership?.permitExpiresAt,
    );

    return _FieldStaffAccountProfile(
      fullName: _fallback(user.displayName, 'Not available'),
      email: _fallback(user.email, 'Not available'),
      roleLabel: _fallback(user.activeMembership?.role, 'Not available'),
      activeSite: _fallback(user.activeSiteName, 'No active site'),
      siteCode: _fallback(user.activeSiteCode, 'Not available'),
      siteStatus: status,
      siteStatusLabel: statusLabel,
      permitStatusLine: permitExpiry == null
          ? 'Permit information unavailable'
          : 'Permit $statusLabel | Valid until ${formatSupervisorDate(permitExpiry)}',
    );
  }

  static DateTime? _parsePermitDate(String? rawValue) {
    if (rawValue == null || rawValue.trim().isEmpty) {
      return null;
    }
    return DateTime.tryParse(rawValue);
  }

  static String _normalizedStatus(String? rawStatus) {
    final trimmed = rawStatus?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return 'UNKNOWN';
    }
    return trimmed;
  }

  static String _fallback(String? value, String fallback) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? fallback : trimmed;
  }
}
