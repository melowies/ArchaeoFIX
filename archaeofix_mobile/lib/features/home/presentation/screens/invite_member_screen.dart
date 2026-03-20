import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class InviteMemberPage extends StatefulWidget {
  const InviteMemberPage({super.key});

  @override
  State<InviteMemberPage> createState() => _InviteMemberPageState();
}

class _InviteMemberPageState extends State<InviteMemberPage> {
  final _emailController = TextEditingController();
  final _messageController = TextEditingController();

  String _selectedRole = 'FIELD_STAFF';
  bool _isSubmitting = false;
  bool _isSuccess = false;
  String? _errorText;

  @override
  void dispose() {
    _emailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _emailController.text.trim().isNotEmpty && !_isSubmitting;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

    if (!emailPattern.hasMatch(email)) {
      setState(() => _errorText = 'Enter a valid email address.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    try {
      await context.read<SupervisorRepository>().createInvitation(
        email: email,
        role: _selectedRole,
        message: _messageController.text.trim(),
      );

      if (!mounted) {
        return;
      }

      setState(() => _isSuccess = true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _errorText = error.toString());
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _reset() {
    setState(() {
      _emailController.clear();
      _messageController.clear();
      _selectedRole = 'FIELD_STAFF';
      _errorText = null;
      _isSuccess = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          Navigator.of(context).pop(_isSuccess);
        }
      },
      child: Scaffold(
        backgroundColor: SupervisorPalette.background,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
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
                              title: 'Invite Member',
                              onBackPressed: () =>
                                  Navigator.of(context).pop(_isSuccess),
                            ),
                            SizedBox(height: compact ? 18 : 20),
                            Text(
                              _isSuccess
                                  ? 'Invitation Sent'
                                  : 'Send Team Invitation',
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
                                  ? 'The site invitation was created successfully.'
                                  : 'Invite a new member through the live site invitation API.',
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
                                        onBackToTeam: () =>
                                            Navigator.of(context).pop(true),
                                        onSendAnother: _reset,
                                      )
                                    : Column(
                                        key: const ValueKey('form'),
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _InputField(
                                            label: 'Member Email',
                                            controller: _emailController,
                                            hintText: 'name@example.com',
                                            icon: Icons.mail_outline_rounded,
                                          ),
                                          const SizedBox(height: 14),
                                          _RoleSelector(
                                            value: _selectedRole,
                                            onChanged: (value) {
                                              setState(
                                                () => _selectedRole = value,
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 14),
                                          _InputField(
                                            label: 'Optional Message',
                                            controller: _messageController,
                                            hintText:
                                                'Add a short note for the invited member',
                                            icon: Icons.edit_note_rounded,
                                            maxLines: 3,
                                          ),
                                          if (_errorText != null) ...[
                                            const SizedBox(height: 12),
                                            Text(
                                              _errorText!,
                                              style: GoogleFonts.poppins(
                                                color: SupervisorPalette
                                                    .primaryDark,
                                                fontSize: 12.2,
                                                fontWeight: FontWeight.w600,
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
                                    ? 'Sending Invitation...'
                                    : 'Send Invitation',
                                icon: Icons.send_rounded,
                                onPressed: _canSubmit ? _submit : null,
                              ),
                              const SizedBox(height: 10),
                              Center(
                                child: SupervisorTextButton(
                                  label: 'Back',
                                  onPressed: () =>
                                      Navigator.of(context).pop(_isSuccess),
                                ),
                              ),
                            ],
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
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final IconData icon;
  final int maxLines;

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
          maxLines: maxLines,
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
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.74),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(
                color: SupervisorPalette.primary,
                width: 1.3,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoleSelector extends StatelessWidget {
  const _RoleSelector({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Role Selection',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: value,
          items: const [
            DropdownMenuItem(value: 'FIELD_STAFF', child: Text('Field Staff')),
            DropdownMenuItem(
              value: 'EXPERT_ARCHAEOLOGIST',
              child: Text('Expert Archaeologist'),
            ),
          ],
          onChanged: (selected) {
            if (selected != null) {
              onChanged(selected);
            }
          },
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF5EEE5),
            prefixIcon: const Padding(
              padding: EdgeInsets.fromLTRB(10, 8, 8, 8),
              child: _IconBadge(icon: Icons.badge_outlined),
            ),
            prefixIconConstraints: BoxConstraints.tightFor(
              width: 58,
              height: 52,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.74),
              ),
            ),
          ),
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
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
  const _SuccessState({
    super.key,
    required this.onBackToTeam,
    required this.onSendAnother,
  });

  final VoidCallback onBackToTeam;
  final VoidCallback onSendAnother;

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
            Icons.mail_outline_rounded,
            size: 28,
            color: SupervisorPalette.success,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Invitation Sent',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'The invited member can join the site after accepting the live invitation.',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 13.2,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        SupervisorPrimaryButton(
          label: 'Back to Team',
          icon: Icons.groups_rounded,
          onPressed: onBackToTeam,
        ),
        const SizedBox(height: 8),
        Center(
          child: SupervisorTextButton(
            label: 'Send Another Invitation',
            onPressed: onSendAnother,
          ),
        ),
      ],
    );
  }
}
