import 'package:classes/core/config/app_motion.dart';
import 'package:classes/core/config/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material3_expressive_loading_indicator/material3_expressive_loading_indicator.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AppMotion.duration', () {
    testWidgets('returns base duration when disableAnimations is false',
        (tester) async {
      late Duration resolved;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: Builder(
            builder: (context) {
              resolved = AppMotion.duration(context, AppMotion.medium);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved, AppMotion.medium);
    });

    testWidgets('returns Duration.zero when disableAnimations is true',
        (tester) async {
      late Duration resolved;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              resolved = AppMotion.duration(context, AppMotion.route);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved, Duration.zero);
    });
  });

  group('SharedAxisPageRoute', () {
    testWidgets('navigates to destination page', (tester) async {
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, _) {
            return MaterialApp(
              theme: AppTheme.darkTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        SharedAxisPageRoute<void>(
                          builder: (_) => const Scaffold(
                            body: Text('Destination Screen'),
                          ),
                        ),
                      );
                    },
                    child: const Text('Go'),
                  ),
                ),
              ),
            );
          },
        ),
      );

      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();

      expect(find.text('Destination Screen'), findsOneWidget);
    });
  });

  group('TactileScale', () {
    testWidgets('invokes onTap callback when tapped', (tester) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: TactileScale(
                onTap: () => tapped = true,
                child: const SizedBox(
                  width: 120,
                  height: 48,
                  child: Text('Press Me'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Press Me'));
      await tester.pumpAndSettle();

      expect(tapped, isTrue);
    });
  });

  group('ExpressiveLoader', () {
    testWidgets('uses light theme primary color in light mode', (tester) async {
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, _) => MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: Center(child: ExpressiveLoader())),
          ),
        ),
      );

      final indicator = tester.widget<ExpressiveLoadingIndicator>(
        find.byType(ExpressiveLoadingIndicator),
      );
      expect(indicator.color, AppTheme.lightColors.primary);
    });

    testWidgets('uses dark theme primary color in dark mode', (tester) async {
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, _) => MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(body: Center(child: ExpressiveLoader())),
          ),
        ),
      );

      final indicator = tester.widget<ExpressiveLoadingIndicator>(
        find.byType(ExpressiveLoadingIndicator),
      );
      expect(indicator.color, AppTheme.darkColors.primary);
    });
  });
}
