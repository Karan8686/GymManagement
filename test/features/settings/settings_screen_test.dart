import 'dart:async';

import 'package:classes/core/config/app_theme.dart';
import 'package:classes/core/config/theme_mode_provider.dart';
import 'package:classes/features/auth/presentation/auth_providers.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/presentation/providers/member_providers.dart';
import 'package:classes/features/settings/presentation/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SlowMemberListNotifier extends MemberListNotifier {
  final Completer<void> refreshCompleter;

  _SlowMemberListNotifier(this.refreshCompleter);

  @override
  Future<List<Member>> build() async => const [];

  @override
  Future<void> refresh() => refreshCompleter.future;
}

Widget _wrapWithApp(Widget child) {
  return ProviderScope(
    overrides: [
      currentUserProvider.overrideWithValue(null),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        final mode =
            ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.dark;
        return ScreenUtilInit(
          designSize: const Size(360, 690),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (context, _) => MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            home: child,
          ),
        );
      },
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('SettingsScreen renders all sections and switches to Light mode',
      (tester) async {
    await tester.pumpWidget(_wrapWithApp(const SettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('APPEARANCE'), findsOneWidget);

    // Default theme is dark
    final contextDark = tester.element(find.byType(SettingsScreen));
    expect(Theme.of(contextDark).brightness, Brightness.dark);

    // Tap Light segment
    await tester.ensureVisible(find.text('Light'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    final contextLight = tester.element(find.byType(SettingsScreen));
    expect(Theme.of(contextLight).brightness, Brightness.light);

    await tester.scrollUntilVisible(find.text('GYM & OPERATIONS'), 200);
    expect(find.text('GYM & OPERATIONS'), findsOneWidget);
    expect(find.text('Manage Plans'), findsOneWidget);
    expect(find.text('WhatsApp Automation'), findsOneWidget);
    expect(find.text('Import CSV / Google Sheet'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('DATA & CACHE'), 200);
    expect(find.text('DATA & CACHE'), findsOneWidget);
    expect(find.text('Reload Members'), findsOneWidget);
    expect(find.text('Clear Image Cache'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('SESSION'), 200);
    expect(find.text('SESSION'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets('popping SettingsScreen while Reload Members is in flight does not throw',
      (tester) async {
    final refreshCompleter = Completer<void>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          memberListProvider.overrideWith(
            () => _SlowMemberListNotifier(refreshCompleter),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(360, 690),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (context, _) => MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    ),
                    child: const Text('Open Settings'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Reload Members'), 200);
    await tester.tap(find.text('Reload Members'));
    await tester.pump();

    // Pop SettingsScreen before refresh() completes.
    await tester.pageBack();
    await tester.pumpAndSettle();

    refreshCompleter.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Open Settings'), findsOneWidget);
  });
}
