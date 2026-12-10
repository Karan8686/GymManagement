import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

/// Application dark Material 3 theme with neon-lime (#C3F400) & #0A0A0A palette.
abstract final class AppTheme {
  static const Color primary = Color(0xFFC3F400);
  static const Color onPrimary = Color(0xFF161E00);
  static const Color background = Color(0xFF0A0A0A);
  static const Color onSurface = Color(0xFFE5E2E1);
  static const Color surfaceContainer = Color(0xFF1A1A1A);
  static const Color surfaceContainerLow = Color(0xFF131313);
  static const Color surfaceContainerHighest = Color(0xFF2A2A2A);
  static const Color outline = Color(0xFF333333);
  static const Color outlineVariant = Color(0xFF444933);
  static const Color mutedText = Color(0xFF8E9379);
  static const Color error = Color(0xFFFFA5A5);

  static ThemeData get darkTheme {
    final darkTextTheme = GoogleFonts.interTextTheme(ThemeData.dark().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: primary,
        onPrimaryContainer: onPrimary,
        surface: background,
        onSurface: onSurface,
        surfaceContainer: surfaceContainer,
        surfaceContainerLow: surfaceContainerLow,
        surfaceContainerHighest: surfaceContainerHighest,
        outline: outline,
        outlineVariant: outlineVariant,
        error: error,
      ),
      scaffoldBackgroundColor: background,
      textTheme: darkTextTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeThroughPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeThroughPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeThroughPageTransitionsBuilder(),
          TargetPlatform.windows: FadeThroughPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: background,
        foregroundColor: primary,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.anton(
          fontSize: 20.sp,
          letterSpacing: 1.5,
          color: primary,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceContainerLow,
        indicatorColor: primary.withValues(alpha: 0.15),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final style = GoogleFonts.jetBrainsMono(
            fontSize: 10.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          );
          if (states.contains(WidgetState.selected)) {
            return style.copyWith(color: primary);
          }
          return style.copyWith(color: mutedText);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: primary);
          }
          return const IconThemeData(color: mutedText);
        }),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.w),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        color: surfaceContainer,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4.w),
          side: const BorderSide(color: Colors.white10, width: 1),
        ),
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        backgroundColor: surfaceContainerLow,
        selectedColor: primary.withValues(alpha: 0.15),
        disabledColor: Colors.transparent,
        secondarySelectedColor: primary.withValues(alpha: 0.15),
        labelStyle: GoogleFonts.jetBrainsMono(
          fontSize: 11.sp,
          fontWeight: FontWeight.bold,
          color: onSurface,
        ),
        secondaryLabelStyle: GoogleFonts.jetBrainsMono(
          fontSize: 11.sp,
          fontWeight: FontWeight.bold,
          color: primary,
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.w),
          side: const BorderSide(color: Colors.white10, width: 1),
        ),
        backgroundColor: surfaceContainer,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.anton(
          fontSize: 20.sp,
          letterSpacing: 1,
          color: Colors.white,
        ),
        contentTextStyle: GoogleFonts.inter(
          fontSize: 14.sp,
          color: onSurface,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.w),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceContainerHighest,
        contentTextStyle: GoogleFonts.inter(
          fontSize: 13.sp,
          color: onSurface,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.w),
        ),
      ),
    );
  }
}
