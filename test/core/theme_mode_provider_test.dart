import 'package:classes/core/config/theme_mode_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ThemeModeNotifier', () {
    test('defaults to ThemeMode.dark when no preference is stored', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(await container.read(themeModeProvider.future), ThemeMode.dark);
    });

    test('persists light, system, and dark modes to SharedPreferences',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(themeModeProvider.future);

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(container.read(themeModeProvider).valueOrNull, ThemeMode.light);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(themeModePrefKey), 'light');

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.system);
      expect(container.read(themeModeProvider).valueOrNull, ThemeMode.system);
      expect(prefs.getString(themeModePrefKey), 'system');

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      expect(container.read(themeModeProvider).valueOrNull, ThemeMode.dark);
      expect(prefs.getString(themeModePrefKey), 'dark');
    });

    test('reads persisted theme mode on startup', () async {
      SharedPreferences.setMockInitialValues({themeModePrefKey: 'light'});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(await container.read(themeModeProvider.future), ThemeMode.light);
    });
  });
}
