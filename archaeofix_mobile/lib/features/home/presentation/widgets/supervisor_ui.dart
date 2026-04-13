import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SupervisorPalette {
  static const background = Color(0xFFF6EFE7);
  static const primary = Color(0xFFCB5F32);
  static const primaryDark = Color(0xFF8F452C);
  static const cardSurface = Color(0xFFF3E9DE);
  static const textPrimary = Color(0xFF3A2A22);
  static const textMuted = Color(0xFF7D6A5E);
  static const border = Color(0xFFEFE2D4);
  static const shadow = Color(0xFFB9A08E);
  static const success = Color(0xFF6F7B52);
  static const successSurface = Color(0xFFE2E6D6);
  static const warning = Color(0xFFA0713F);
  static const warningSurface = Color(0xFFF0E4CF);
  static const mutedSurface = Color(0xFFEDE3DA);
}

class SupervisorHeaderBar extends StatelessWidget {
  const SupervisorHeaderBar({
    super.key,
    required this.title,
    this.onBackPressed,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBackPressed;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (onBackPressed != null)
            Positioned(
              left: 0,
              child: _HeaderIconButton(
                icon: Icons.arrow_back_rounded,
                onPressed: onBackPressed!,
              ),
            ),
          if (trailing != null) Positioned(right: 0, child: trailing!),
        ],
      ),
    );
  }
}

class SupervisorSectionLabel extends StatelessWidget {
  const SupervisorSectionLabel({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textMuted,
        fontSize: 11.2,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.8,
      ),
    );
  }
}

class SupervisorSurfaceCard extends StatelessWidget {
  const SupervisorSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF7EFE6),
            SupervisorPalette.cardSurface,
            Color(0xFFF0E4D7),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
        boxShadow: [
          BoxShadow(
            color: SupervisorPalette.shadow.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 16),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.72),
            blurRadius: 16,
            spreadRadius: -8,
            offset: const Offset(-6, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: const _CardTexture())),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class SupervisorBackdrop extends StatelessWidget {
  const SupervisorBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;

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
                      SupervisorPalette.background,
                      const Color(0xFFF2E7DA),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: width * 0.08,
              top: height * 0.14,
              child: const _BackdropGlow(diameter: 180),
            ),
            Positioned(
              right: width * 0.06,
              top: height * 0.4,
              child: const _BackdropGlow(diameter: 160),
            ),
            Positioned(
              left: -24,
              top: 22,
              child: Opacity(
                opacity: 0.28,
                child: CustomPaint(
                  size: const Size(130, 170),
                  painter: const _GridMotifPainter(),
                ),
              ),
            ),
            Positioned(
              right: -8,
              top: -4,
              child: Opacity(
                opacity: 0.48,
                child: CustomPaint(
                  size: const Size(148, 136),
                  painter: const _ContourMotifPainter(),
                ),
              ),
            ),
            Positioned(
              left: -26,
              bottom: 54,
              child: Opacity(
                opacity: 0.22,
                child: CustomPaint(
                  size: const Size(138, 172),
                  painter: const _ShardMotifPainter(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class SupervisorPrimaryButton extends StatelessWidget {
  const SupervisorPrimaryButton({
    super.key,
    required this.label,
    this.icon = Icons.arrow_forward_rounded,
    this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final enabled = onPressed != null;
        final compact = constraints.maxWidth < 250;
        final badgeSize = compact ? 30.0 : 34.0;
        final iconSize = compact ? 16.0 : 18.0;
        final labelSize = compact ? 14.8 : 16.4;
        final horizontalPadding = compact ? 14.0 : 18.0;
        final gap = compact ? 10.0 : 12.0;

        return Opacity(
          opacity: enabled ? 1 : 0.62,
          child: DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: SupervisorPalette.shadow.withValues(alpha: 0.18),
                  blurRadius: 22,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(28),
                child: Ink(
                  height: compact ? 56 : 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFD98358),
                        SupervisorPalette.primary,
                        SupervisorPalette.primaryDark,
                      ],
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                    ),
                    child: Row(
                      children: [
                        Container(
                          height: badgeSize,
                          width: badgeSize,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            icon,
                            size: iconSize,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: gap),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: labelSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SizedBox(width: gap),
                        Container(
                          height: badgeSize,
                          width: badgeSize,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: Colors.white,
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
      },
    );
  }
}

class SupervisorTextButton extends StatelessWidget {
  const SupervisorTextButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: SupervisorPalette.primary,
        textStyle: GoogleFonts.poppins(
          fontSize: 13.2,
          fontWeight: FontWeight.w700,
        ),
        overlayColor: SupervisorPalette.primary.withValues(alpha: 0.08),
      ),
      child: Text(label),
    );
  }
}

class SupervisorConfirmationDialog extends StatelessWidget {
  const SupervisorConfirmationDialog({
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
                  child: _SupervisorDialogButton(
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SupervisorDialogButton(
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

class SupervisorStatusChip extends StatelessWidget {
  const SupervisorStatusChip({super.key, required this.status, this.label});

  final String status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final visual = supervisorStatusVisual(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: visual.background.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(visual.icon, size: 15, color: visual.foreground),
          const SizedBox(width: 6),
          Text(
            label ?? visual.label,
            style: GoogleFonts.poppins(
              color: visual.foreground,
              fontSize: 11.8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class SupervisorAsyncLoading extends StatelessWidget {
  const SupervisorAsyncLoading({
    super.key,
    this.label = 'Loading excavation data...',
  });

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SupervisorSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              height: 28,
              width: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: SupervisorPalette.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              label,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SupervisorAsyncError extends StatelessWidget {
  const SupervisorAsyncError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SupervisorSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 54,
              width: 54,
              decoration: BoxDecoration(
                color: SupervisorPalette.border.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(18),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.error_outline_rounded,
                color: SupervisorPalette.primaryDark,
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Unable to load this page',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textPrimary,
                fontSize: 15.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.4,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            SupervisorPrimaryButton(
              label: 'Try Again',
              icon: Icons.refresh_rounded,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

class SupervisorEmptyState extends StatelessWidget {
  const SupervisorEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inventory_2_outlined,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SupervisorSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 54,
              width: 54,
              decoration: BoxDecoration(
                color: SupervisorPalette.border.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(18),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: SupervisorPalette.primary, size: 28),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textPrimary,
                fontSize: 15.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.4,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SupervisorBottomNavItemData {
  const SupervisorBottomNavItemData({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

class SupervisorBottomNav extends StatelessWidget {
  const SupervisorBottomNav({
    super.key,
    required this.items,
    required this.activeIndex,
    required this.onSelected,
  });

  final List<SupervisorBottomNavItemData> items;
  final int activeIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onSelected(i),
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 7,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: i == activeIndex
                                ? SupervisorPalette.primary.withValues(
                                    alpha: 0.14,
                                  )
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            items[i].icon,
                            size: 21,
                            color: i == activeIndex
                                ? SupervisorPalette.primary
                                : SupervisorPalette.textMuted,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: i == activeIndex
                                ? SupervisorPalette.textPrimary
                                : SupervisorPalette.textMuted,
                            fontSize: 12.2,
                            fontWeight: i == activeIndex
                                ? FontWeight.w700
                                : FontWeight.w600,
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
    );
  }
}

class _SupervisorDialogButton extends StatelessWidget {
  const _SupervisorDialogButton({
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

class StatusVisual {
  const StatusVisual({
    required this.label,
    required this.foreground,
    required this.background,
    required this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData icon;
}

StatusVisual supervisorStatusVisual(String status) {
  final normalized = status.trim().toLowerCase();
  switch (normalized) {
    case 'active':
    case 'accepted':
      return const StatusVisual(
        label: 'Active',
        foreground: SupervisorPalette.success,
        background: SupervisorPalette.successSurface,
        icon: Icons.check_circle_outline_rounded,
      );
    case 'in_review':
    case 'in review':
    case 'pending':
    case 'pending_approval':
    case 'pending approval':
      return const StatusVisual(
        label: 'Pending',
        foreground: SupervisorPalette.warning,
        background: SupervisorPalette.warningSurface,
        icon: Icons.schedule_rounded,
      );
    case 'expired':
    case 'archived':
      return const StatusVisual(
        label: 'Expired',
        foreground: SupervisorPalette.primaryDark,
        background: SupervisorPalette.mutedSurface,
        icon: Icons.inventory_2_outlined,
      );
    default:
      return const StatusVisual(
        label: 'Status',
        foreground: SupervisorPalette.textMuted,
        background: SupervisorPalette.mutedSurface,
        icon: Icons.info_outline_rounded,
      );
  }
}

String formatSupervisorDate(
  DateTime? value, {
  String fallback = 'Not available',
}) {
  if (value == null) {
    return fallback;
  }

  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final localValue = value.toLocal();
  return '${localValue.day.toString().padLeft(2, '0')} ${months[localValue.month - 1]} ${localValue.year}';
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          height: 40,
          width: 40,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.46),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: SupervisorPalette.border.withValues(alpha: 0.9),
            ),
          ),
          child: Icon(icon, size: 19, color: SupervisorPalette.textMuted),
        ),
      ),
    );
  }
}

class _BackdropGlow extends StatelessWidget {
  const _BackdropGlow({required this.diameter});

  final double diameter;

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
              const Color(0xFFF1CEB1).withValues(alpha: 0.12),
              const Color(0xFFF1CEB1).withValues(alpha: 0.05),
              Colors.transparent,
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
      ),
    );
  }
}

class _CardTexture extends CustomPainter {
  const _CardTexture();

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              const Color(0xFFE8D4C1).withValues(alpha: 0.34),
              const Color(0xFFE8D4C1).withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.42, size.height * 0.52),
              radius: size.shortestSide * 0.8,
            ),
          );
    canvas.drawRect(Offset.zero & size, glowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GridMotifPainter extends CustomPainter {
  const _GridMotifPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = SupervisorPalette.border.withValues(alpha: 0.52)
      ..strokeWidth = 1;
    final dotPaint = Paint()
      ..color = SupervisorPalette.primary.withValues(alpha: 0.16);

    const spacing = 24.0;
    for (double x = 0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = 0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    for (final dot in [
      const Offset(18, 24),
      const Offset(52, 38),
      const Offset(82, 74),
      const Offset(38, 118),
    ]) {
      canvas.drawCircle(dot, 2.6, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ContourMotifPainter extends CustomPainter {
  const _ContourMotifPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final contourPaint = Paint()
      ..color = SupervisorPalette.primary.withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    for (var i = 0; i < 4; i++) {
      final inset = i * 14.0;
      final path = Path()
        ..moveTo(size.width * 0.16, inset)
        ..cubicTo(
          size.width * 0.02,
          size.height * 0.12 + inset,
          size.width * 0.06,
          size.height * 0.34 + inset,
          size.width * 0.24,
          size.height * 0.48 + inset * 0.25,
        )
        ..cubicTo(
          size.width * 0.46,
          size.height * 0.7,
          size.width * 0.74,
          size.height * 0.52,
          size.width,
          size.height * 0.66,
        );
      canvas.drawPath(path, contourPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ShardMotifPainter extends CustomPainter {
  const _ShardMotifPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final outlinePaint = Paint()
      ..color = SupervisorPalette.textMuted.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final hatchPaint = Paint()
      ..color = SupervisorPalette.textMuted.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final shard = Path()
      ..moveTo(size.width * 0.18, size.height * 0.12)
      ..lineTo(size.width * 0.76, size.height * 0.08)
      ..lineTo(size.width * 0.9, size.height * 0.3)
      ..lineTo(size.width * 0.8, size.height * 0.68)
      ..lineTo(size.width * 0.46, size.height * 0.94)
      ..lineTo(size.width * 0.1, size.height * 0.74)
      ..lineTo(size.width * 0.06, size.height * 0.38)
      ..close();
    canvas.drawPath(shard, outlinePaint);

    for (var i = 0; i < 6; i++) {
      final start = Offset(size.width * (0.2 + i * 0.09), size.height * 0.22);
      final end = Offset(size.width * (0.12 + i * 0.1), size.height * 0.74);
      canvas.drawLine(start, end, hatchPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
