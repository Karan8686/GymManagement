import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';

class NoNetworkScreen extends StatelessWidget {
  final VoidCallback? onRetry;

  const NoNetworkScreen({super.key, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.all(24.w),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 48.w).clamp(0.0, double.infinity),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                StaggeredEntrance(
                  index: 0,
                  child: Container(
                    width: 112.w,
                    height: 112.w,
                    decoration: BoxDecoration(
                      color: context.appColors.surfaceContainer,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: context.appColors.error.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: context.appColors.error.withValues(alpha: 0.12),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.wifi_off_rounded,
                      size: 52.w,
                      color: context.appColors.error,
                    ),
                  ),
                ),
                SizedBox(height: 28.h),
                StaggeredEntrance(
                  index: 1,
                  child: Text(
                    'NO INTERNET CONNECTION',
                    style: GoogleFonts.anton(
                      fontSize: 24.sp,
                      letterSpacing: 1.2,
                      color: context.appColors.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                SizedBox(height: 12.h),
                StaggeredEntrance(
                  index: 2,
                  child: Text(
                    'Please check your internet connection and try again.\nYou can still view cached data if available.',
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: context.appColors.mutedText,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                SizedBox(height: 40.h),
                if (onRetry != null) ...[
                  TactileScale(
                    child: SizedBox(
                      width: double.infinity,
                      height: 50.h,
                      child: ElevatedButton.icon(
                        onPressed: onRetry,
                        icon: Icon(Icons.refresh_rounded, size: 20.w),
                        label: Text(
                          'RETRY CONNECTION',
                          style: GoogleFonts.anton(
                            fontSize: 15.sp,
                            letterSpacing: 1,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.appColors.primary,
                          foregroundColor: context.appColors.onPrimary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.w),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 14.h),
                ],
                if (Navigator.of(context).canPop())
                  SizedBox(
                    width: double.infinity,
                    height: 50.h,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.offline_bolt_outlined, size: 20.w),
                      label: Text(
                        'CONTINUE OFFLINE',
                        style: GoogleFonts.anton(
                          fontSize: 15.sp,
                          letterSpacing: 1,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.appColors.onSurface,
                        side: BorderSide(
                          color: context.appColors.subtleBorder,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.w),
                        ),
                      ),
                    ),
                  ),
              ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
