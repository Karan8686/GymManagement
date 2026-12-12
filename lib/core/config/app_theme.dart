import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

/// Semantic color tokens exposed via [ThemeExtension] for dark and light modes.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.primary,
    required this.onPrimary,
    required this.background,
    required this.onSurface,
    required this.surfaceContainer,
    required this.surfaceContainerLow,
    required this.surfaceContainerHighest,
    required this.outline,
    required this.outlineVariant,
    required this.mutedText,
    required this.error,
    required this.subtleBorder,
    required this.divider,
    required this.dialogTitle,
    required this.success,
    required this.warning,
  });

  final Color primary;
  final Color onPrimary;
  final Color background;
  final Color onSurface;
  final Color surfaceContainer;
  final Color surfaceContainerLow;
  final Color surfaceContainerHighest;
  final Color outline;
  final Color outlineVariant;
  final Color mutedText;
  final Color error;
  final Color subtleBorder;
  final Color divider;
  final Color dialogTitle;
  final Color success;
  final Color warning;

  @override
  AppColors copyWith({
    Color? primary,
    Color? onPrimary,
    Color? background,
    Color? onSurface,
    Color? surfaceContainer,
    Color? surfaceContainerLow,
    Color? surfaceContainerHighest,
    Color? outline,
    Color? outlineVariant,
    Color? mutedText,
    Color? error,
    Color? subtleBorder,
    Color? divider,
    Color? dialogTitle,
    Color? success,
    Color? warning,
  }) {
    return AppColors(
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      background: background ?? this.background,
      onSurface: onSurface ?? this.onSurface,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainerHighest:
          surfaceContainerHighest ?? this.surfaceContainerHighest,
      outline: outline ?? this.outline,
      outlineVariant: outlineVariant ?? this.outlineVariant,
      mutedText: mutedText ?? this.mutedText,
      error: error ?? this.error,
      subtleBorder: subtleBorder ?? this.subtleBorder,
      divider: divider ?? this.divider,
      dialogTitle: dialogTitle ?? this.dialogTitle,
      success: success ?? this.success,
      warning: warning ?? this.warning,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      background: Color.lerp(background, other.background, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      surfaceContainer: Color.lerp(surfaceContainer, other.surfaceContainer, t)!,
      surfaceContainerLow:
          Color.lerp(surfaceContainerLow, other.surfaceContainerLow, t)!,
      surfaceContainerHighest: Color.lerp(
        surfaceContainerHighest,
        other.surfaceContainerHighest,
        t,
      )!,
      outline: Color.lerp(outline, other.outline, t)!,
      outlineVariant: Color.lerp(outlineVariant, other.outlineVariant, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      error: Color.lerp(error, other.error, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      dialogTitle: Color.lerp(dialogTitle, other.dialogTitle, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

/// Convenience accessor for [AppColors] from any [BuildContext].
extension AppColorsContext on BuildContext {
  AppColors get appColors {
    final theme = Theme.of(this);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.light
            ? AppTheme.lightColors
            : AppTheme.darkColors);
  }
}

/// Application Material 3 themes (dark neon-lime & light athletic olive-lime).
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

  static const AppColors darkColors = AppColors(
    primary: primary,
    onPrimary: onPrimary,
    background: background,
    onSurface: onSurface,
    surfaceContainer: surfaceContainer,
    surfaceContainerLow: surfaceContainerLow,
    surfaceContainerHighest: surfaceContainerHighest,
    outline: outline,
    outlineVariant: outlineVariant,
    mutedText: mutedText,
    error: error,
    subtleBorder: Color(0x14FFFFFF),
    divider: Color(0x0DFFFFFF),
    dialogTitle: Colors.white,
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
  );

  static const AppColors lightColors = AppColors(
    primary: Color(0xFF4D6600),
    onPrimary: Color(0xFFFFFFFF),
    background: Color(0xFFF6F7F4),
    onSurface: Color(0xFF141612),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFBFCF9),
    surfaceContainerHighest: Color(0xFFE6E8DF),
    outline: Color(0xFFD0D4C6),
    outlineVariant: Color(0xFFE1E4D8),
    mutedText: Color(0xFF5C6152),
    error: Color(0xFFBA1A1A),
    subtleBorder: Color(0x14000000),
    divider: Color(0x12000000),
    dialogTitle: Color(0xFF141612),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
  );

  static ThemeData get darkTheme => _buildTheme(
        brightness: Brightness.dark,
        colors: darkColors,
        baseTextTheme: ThemeData.dark().textTheme,
      );

  static ThemeData get lightTheme => _buildTheme(
        brightness: Brightness.light,
        colors: lightColors,
        baseTextTheme: ThemeData.light().textTheme,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required AppColors colors,
    required TextTheme baseTextTheme,
  }) {
    final textTheme = GoogleFonts.interTextTheme(baseTextTheme).apply(
      bodyColor: colors.onSurface,
      displayColor: colors.onSurface,
    );

    final colorScheme = brightness == Brightness.dark
        ? ColorScheme.dark(
            primary: colors.primary,
            onPrimary: colors.onPrimary,
            primaryContainer: colors.primary,
            onPrimaryContainer: colors.onPrimary,
            surface: colors.background,
            onSurface: colors.onSurface,
            surfaceContainer: colors.surfaceContainer,
            surfaceContainerLow: colors.surfaceContainerLow,
            surfaceContainerHighest: colors.surfaceContainerHighest,
            outline: colors.outline,
            outlineVariant: colors.outlineVariant,
            error: colors.error,
          )
        : ColorScheme.light(
            primary: colors.primary,
            onPrimary: colors.onPrimary,
            primaryContainer: const Color(0xFFD9F97A),
            onPrimaryContainer: const Color(0xFF161E00),
            surface: colors.background,
            onSurface: colors.onSurface,
            surfaceContainer: colors.surfaceContainer,
            surfaceContainerLow: colors.surfaceContainerLow,
            surfaceContainerHighest: colors.surfaceContainerHighest,
            outline: colors.outline,
            outlineVariant: colors.outlineVariant,
            error: colors.error,
          );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      extensions: <ThemeExtension<dynamic>>[colors],
      scaffoldBackgroundColor: colors.background,
      textTheme: textTheme,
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
        backgroundColor: colors.background,
        foregroundColor: colors.primary,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.anton(
          fontSize: 20.sp,
          letterSpacing: 1.5,
          color: colors.primary,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceContainerLow,
        indicatorColor: colors.primary.withValues(alpha: 0.15),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final style = GoogleFonts.jetBrainsMono(
            fontSize: 10.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          );
          if (states.contains(WidgetState.selected)) {
            return style.copyWith(color: colors.primary);
          }
          return style.copyWith(color: colors.mutedText);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colors.primary);
          }
          return IconThemeData(color: colors.mutedText);
        }),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.w),
          side: BorderSide(color: colors.subtleBorder, width: 1),
        ),
        color: colors.surfaceContainer,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4.w),
          side: BorderSide(color: colors.subtleBorder, width: 1),
        ),
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        backgroundColor: colors.surfaceContainerLow,
        selectedColor: colors.primary.withValues(alpha: 0.15),
        disabledColor: Colors.transparent,
        secondarySelectedColor: colors.primary.withValues(alpha: 0.15),
        labelStyle: GoogleFonts.jetBrainsMono(
          fontSize: 11.sp,
          fontWeight: FontWeight.bold,
          color: colors.onSurface,
        ),
        secondaryLabelStyle: GoogleFonts.jetBrainsMono(
          fontSize: 11.sp,
          fontWeight: FontWeight.bold,
          color: colors.primary,
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.w),
          side: BorderSide(color: colors.subtleBorder, width: 1),
        ),
        backgroundColor: colors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.anton(
          fontSize: 20.sp,
          letterSpacing: 1,
          color: colors.dialogTitle,
        ),
        contentTextStyle: GoogleFonts.inter(
          fontSize: 14.sp,
          color: colors.onSurface,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.w),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.surfaceContainerHighest,
        contentTextStyle: GoogleFonts.inter(
          fontSize: 13.sp,
          color: colors.onSurface,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.w),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.divider,
        thickness: 1,
      ),
    );
  }
}
