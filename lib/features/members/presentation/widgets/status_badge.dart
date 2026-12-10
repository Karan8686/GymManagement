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
    final style = _styleFor(status);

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

  _BadgeStyle _styleFor(MemberStatus status) {
    switch (status) {
      case MemberStatus.active:
        return const _BadgeStyle(
          label: 'ACTIVE',
          foreground: AppTheme.primary,
          background: Color(0xFF1F3A22),
        );
      case MemberStatus.expiringSoon:
        return const _BadgeStyle(
          label: 'EXPIRING',
          foreground: Color(0xFFFFB74D),
          background: Color(0xFF3A2B16),
        );
      case MemberStatus.expired:
        return const _BadgeStyle(
          label: 'EXPIRED',
          foreground: AppTheme.error,
          background: Color(0xFF3A1F1F),
        );
      case MemberStatus.inactive:
        return const _BadgeStyle(
          label: 'INACTIVE',
          foreground: AppTheme.mutedText,
          background: AppTheme.surfaceContainerHighest,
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
