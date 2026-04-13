import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';

class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ForgotPasswordPage();
  }
}

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  static const _brandLogoAssetPath = 'assets/images/logo.png';

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _emailFocusNode = FocusNode();

  bool _isSuccess = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _emailFocusNode.dispose();
    super.dispose();
  }

  Future<void> _sendResetLink() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSubmitting = true);
    final authProvider = context.read<AuthProvider>();
    authProvider.clearError();

    final success = await authProvider.requestPasswordReset(
      email: _emailController.text.trim(),
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isSubmitting = false;
      _isSuccess = success;
    });

    if (!success) {
      _showNotice(
        authProvider.errorMessage ??
            'Unable to request a password reset right now.',
      );
    }
  }

  void _backToSignIn() {
    FocusScope.of(context).unfocus();
    context.go(AppRoutes.login);
  }

  Future<void> _resendLink() async {
    if (_isSubmitting) {
      return;
    }
    await _sendResetLink();
    if (!mounted || !_isSuccess) {
      return;
    }
    _showNotice(
      'If the account exists, another password reset email has been requested.',
    );
  }

  void _showNotice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          backgroundColor: _ForgotPalette.cardSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: _ForgotPalette.border.withValues(alpha: 0.9),
            ),
          ),
          content: Text(
            message,
            style: GoogleFonts.poppins(
              color: _ForgotPalette.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ForgotPalette.background,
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
                  ? 42.0
                  : width < 430
                  ? 52.0
                  : 58.0;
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
                          maxWidth: 520,
                          minHeight: minContentHeight,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _ArtifactLogo(
                              size: isCompact ? 132 : 146,
                              assetPath: _brandLogoAssetPath,
                            ),
                            const SizedBox(height: 2),
                            _BrandWordmark(size: brandTitleSize),
                            SizedBox(height: isCompact ? 20 : 24),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 280),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              child: _PageHeadingBlock(
                                key: ValueKey(_isSuccess),
                                isSuccess: _isSuccess,
                                compact: isCompact,
                              ),
                            ),
                            SizedBox(height: isCompact ? 18 : 22),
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
                                        onResendLink: _resendLink,
                                      )
                                    : Form(
                                        key: _formKey,
                                        child: AutofillGroup(
                                          key: const ValueKey('default'),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              _ArchaeoInputField(
                                                label: 'Email',
                                                controller: _emailController,
                                                focusNode: _emailFocusNode,
                                                hintText: 'name@archaeofix.org',
                                                keyboardType:
                                                    TextInputType.emailAddress,
                                                textInputAction:
                                                    TextInputAction.done,
                                                autofillHints: const [
                                                  AutofillHints.username,
                                                  AutofillHints.email,
                                                ],
                                                prefixIcon:
                                                    Icons.mail_outline_rounded,
                                                validator: Validators.email,
                                                onFieldSubmitted: (_) =>
                                                    _sendResetLink(),
                                              ),
                                              const SizedBox(height: 18),
                                              _FieldworkButton(
                                                label: 'Send Reset Link',
                                                isLoading: _isSubmitting,
                                                onPressed: _sendResetLink,
                                              ),
                                              const SizedBox(height: 10),
                                              Center(
                                                child: _SecondaryTextButton(
                                                  label: 'Back to Log In',
                                                  onPressed: _backToSignIn,
                                                ),
                                              ),
                                            ],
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
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ForgotPalette {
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
              color: _ForgotPalette.textPrimary,
              fontSize: size,
              fontWeight: FontWeight.w600,
              height: 0.96,
              letterSpacing: -1.4,
            ),
          ),
          TextSpan(
            text: 'FIX',
            style: GoogleFonts.poppins(
              color: _ForgotPalette.primary,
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
    required this.compact,
  });

  final bool isSuccess;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      children: [
        Text(
          isSuccess ? 'Check your email' : 'Reset Password',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: _ForgotPalette.textPrimary,
            fontSize: compact ? 27 : 31,
            fontWeight: FontWeight.w700,
            height: 1.08,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          isSuccess
              ? 'If an active ArchaeoFIX account exists for this address, a password reset email has been requested. In local development, check the backend console output.'
              : 'Enter your registered email to request a password reset link.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: _ForgotPalette.textMuted,
            fontSize: compact ? 13 : 14,
            fontWeight: FontWeight.w500,
            height: 1.55,
          ),
        ),
      ],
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
            _ForgotPalette.cardSurface,
            Color(0xFFF0E4D7),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
        boxShadow: [
          BoxShadow(
            color: _ForgotPalette.shadow.withValues(alpha: 0.12),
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

class _ArchaeoInputField extends StatelessWidget {
  const _ArchaeoInputField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.prefixIcon,
    required this.validator,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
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
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: _ForgotPalette.textPrimary,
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
                color: _ForgotPalette.shadow.withValues(alpha: 0.07),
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
            textInputAction: textInputAction,
            autofillHints: autofillHints,
            onFieldSubmitted: onFieldSubmitted,
            onTapOutside: (_) => focusNode.unfocus(),
            scrollPadding: const EdgeInsets.only(bottom: 180),
            textAlignVertical: TextAlignVertical.center,
            style: GoogleFonts.poppins(
              color: _ForgotPalette.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            cursorColor: _ForgotPalette.primary,
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: GoogleFonts.poppins(
                color: _ForgotPalette.textMuted.withValues(alpha: 0.72),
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
              contentPadding: const EdgeInsets.fromLTRB(14, 16, 18, 16),
              errorStyle: GoogleFonts.poppins(
                color: _ForgotPalette.primaryDark,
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
                  color: _ForgotPalette.primary,
                  width: 1.4,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _ForgotPalette.primaryDark,
                  width: 1.2,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(
                  color: _ForgotPalette.primaryDark,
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

class _InputIconBadge extends StatelessWidget {
  const _InputIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      width: 40,
      decoration: BoxDecoration(
        color: _ForgotPalette.border.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
        boxShadow: [
          BoxShadow(
            color: _ForgotPalette.shadow.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: _ForgotPalette.primary),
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
              color: _ForgotPalette.primaryDark.withValues(alpha: 0.18),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: _ForgotPalette.shadow.withValues(alpha: 0.22),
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
                  colors: [_ForgotPalette.primary, _ForgotPalette.primaryDark],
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
        foregroundColor: _ForgotPalette.textPrimary,
        textStyle: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        overlayColor: _ForgotPalette.primary.withValues(alpha: 0.08),
      ),
      child: Text(label),
    );
  }
}

class _SuccessCardContent extends StatelessWidget {
  const _SuccessCardContent({
    super.key,
    required this.onBackToSignIn,
    required this.onResendLink,
  });

  final VoidCallback onBackToSignIn;
  final VoidCallback onResendLink;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SuccessBadge(),
        const SizedBox(height: 18),
        _FieldworkButton(
          label: 'Back to Log In',
          isLoading: false,
          onPressed: onBackToSignIn,
        ),
        const SizedBox(height: 10),
        _SecondaryTextButton(label: 'Resend Link', onPressed: onResendLink),
      ],
    );
  }
}

class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      width: 64,
      decoration: BoxDecoration(
        color: _ForgotPalette.border.withValues(alpha: 0.94),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: _ForgotPalette.shadow.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.mark_email_read_outlined,
        color: _ForgotPalette.primary,
        size: 28,
      ),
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
                      _ForgotPalette.background,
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
      ..color = _ForgotPalette.stone.withValues(alpha: 0.18)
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
      ..color = _ForgotPalette.stone.withValues(alpha: 0.18)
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

    final terracottaPaint = Paint()..color = _ForgotPalette.primary;
    final darkTerracottaPaint = Paint()..color = _ForgotPalette.primaryDark;
    final limestonePaint = Paint()..color = const Color(0xFFF6EEE3);
    final chipPaint = Paint()
      ..color = _ForgotPalette.primaryDark.withValues(alpha: 0.26);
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
      _ForgotPalette.primaryDark.withValues(alpha: 0.42),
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
      ..color = _ForgotPalette.primary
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
      ..color = _ForgotPalette.stone.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    final dotPaint = Paint()
      ..color = _ForgotPalette.primary.withValues(alpha: 0.22);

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
      ..color = _ForgotPalette.primary.withValues(alpha: 0.34)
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
      ..color = _ForgotPalette.primary.withValues(alpha: 0.28);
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
      ..color = _ForgotPalette.textMuted.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final hatchPaint = Paint()
      ..color = _ForgotPalette.textMuted.withValues(alpha: 0.18)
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
      ..color = _ForgotPalette.textMuted.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final accentPaint = Paint()
      ..color = _ForgotPalette.primary.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final dustPaint = Paint()
      ..color = _ForgotPalette.primary.withValues(alpha: 0.18);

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
