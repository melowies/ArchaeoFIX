import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../providers/auth_provider.dart';

class NoExcavationAccessScreen extends StatelessWidget {
  const NoExcavationAccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const NoExcavationAccessPage();
  }
}

class NoExcavationAccessPage extends StatefulWidget {
  const NoExcavationAccessPage({super.key});

  @override
  State<NoExcavationAccessPage> createState() => _NoExcavationAccessPageState();
}

class _NoExcavationAccessPageState extends State<NoExcavationAccessPage> {
  bool _isRefreshing = false;

  Future<void> _refreshAccess() async {
    if (_isRefreshing) {
      return;
    }

    setState(() => _isRefreshing = true);
    final authProvider = context.read<AuthProvider>();
    authProvider.clearError();
    await authProvider.refreshCurrentUser();
    if (!mounted) {
      return;
    }

    final user = authProvider.currentUser;
    setState(() => _isRefreshing = false);

    if (user?.hasActiveMembership == true) {
      final destination = user!.isSupervisor
          ? AppRoutes.supervisorDashboard
          : user.isExpertArchaeologist
          ? AppRoutes.expertDashboard
          : AppRoutes.home;
      context.go(destination);
      return;
    }

    final message = authProvider.errorMessage?.trim().isNotEmpty == true
        ? authProvider.errorMessage!
        : 'No active excavation access is available for this account yet.';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _signOut() async {
    await context.read<AuthProvider>().logout();
    if (!mounted) {
      return;
    }
    context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;
    final membershipCount = user?.siteMemberships.length ?? 0;
    final guidance = membershipCount > 0
        ? 'This account has site memberships on record, but none are active right now. Ask a supervisor to reactivate access or switch you to an active site.'
        : 'Ask your site supervisor to invite ${user?.email ?? 'this account email'}, or submit an excavation access request for admin review.';

    return Scaffold(
      backgroundColor: _NoAccessPalette.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
                decoration: BoxDecoration(
                  color: _NoAccessPalette.cardSurface,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _NoAccessPalette.shadow.withValues(alpha: 0.12),
                      blurRadius: 32,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 56,
                      width: 56,
                      decoration: BoxDecoration(
                        color: _NoAccessPalette.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.lock_person_outlined,
                        size: 28,
                        color: _NoAccessPalette.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'No Excavation Access Yet',
                      style: GoogleFonts.poppins(
                        color: _NoAccessPalette.textPrimary,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      guidance,
                      style: GoogleFonts.poppins(
                        color: _NoAccessPalette.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _InfoRow(
                      label: 'Signed in as',
                      value: user?.email ?? 'Authenticated user',
                    ),
                    const SizedBox(height: 10),
                    _InfoRow(
                      label: 'Stored memberships',
                      value: membershipCount == 1
                          ? '1 membership'
                          : '$membershipCount memberships',
                    ),
                    const SizedBox(height: 10),
                    _InfoRow(
                      label: 'What to do next',
                      value:
                          'Wait for a supervisor invitation or activation, then tap Refresh Access to reload the session.',
                    ),
                    const SizedBox(height: 22),
                    _PrimaryButton(
                      label: _isRefreshing
                          ? 'Refreshing Access...'
                          : 'Refresh Access',
                      onPressed: _isRefreshing ? null : _refreshAccess,
                    ),
                    const SizedBox(height: 10),
                    _PrimaryButton(
                      label: 'Set Up Excavation Access',
                      onPressed: () =>
                          context.go(AppRoutes.setupExcavationAccess),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: TextButton(
                        onPressed: _signOut,
                        style: TextButton.styleFrom(
                          foregroundColor: _NoAccessPalette.textPrimary,
                          textStyle: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: const Text('Sign Out'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              color: _NoAccessPalette.textMuted,
              fontSize: 11.4,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.poppins(
              color: _NoAccessPalette.textPrimary,
              fontSize: 13.2,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _NoAccessPalette.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

class _NoAccessPalette {
  static const background = Color(0xFFF6EFE7);
  static const primary = Color(0xFFCB5F32);
  static const primaryDark = Color(0xFF8F452C);
  static const cardSurface = Color(0xFFF3E9DE);
  static const textPrimary = Color(0xFF3A2A22);
  static const textMuted = Color(0xFF7D6A5E);
  static const shadow = Color(0xFFB9A08E);
}
