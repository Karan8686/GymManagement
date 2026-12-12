import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../domain/member.dart';

/// Compact status pill displaying a [MemberStatus] with dark neon-lime palette colors.
class StatusBadge extends StatelessWidget {
  final MemberStatus status;
  final bool compact;

  const StatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(context, status);

    return AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.fast),
      curve: AppMotion.standardCurve,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6.w : 8.w,
        vertical: compact ? 2.h : 3.h,
      ),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(4.w),
        border: Border.all(
          color: style.foreground.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Text(
        style.label,
        style: GoogleFonts.jetBrainsMono(
          fontSize: compact ? 9.sp : 10.sp,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: style.foreground,
        ),
      ),
    );
  }

  _BadgeStyle _styleFor(BuildContext context, MemberStatus status) {
    final colors = context.appColors;
    switch (status) {
      case MemberStatus.active:
        return _BadgeStyle(
          label: 'ACTIVE',
          foreground: colors.primary,
          background: colors.primary.withValues(alpha: 0.14),
        );
      case MemberStatus.expiringSoon:
        return _BadgeStyle(
          label: 'EXPIRING',
          foreground: colors.warning,
          background: colors.warning.withValues(alpha: 0.14),
        );
      case MemberStatus.expired:
        return _BadgeStyle(
          label: 'EXPIRED',
          foreground: colors.error,
          background: colors.error.withValues(alpha: 0.14),
        );
      case MemberStatus.inactive:
        return _BadgeStyle(
          label: 'INACTIVE',
          foreground: colors.mutedText,
          background: colors.surfaceContainerHighest,
        );
    }
  }
}

class _BadgeStyle {
  final String label;
  final Color foreground;
  final Color background;

  const _BadgeStyle({
    required this.label,
    required this.foreground,
    required this.background,
  });
}
