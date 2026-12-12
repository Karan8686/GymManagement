import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences key storing the user's selected [ThemeMode].
const String themeModePrefKey = 'theme_mode';

/// Persisted [ThemeMode] controller (defaults to [ThemeMode.dark]).
class ThemeModeNotifier extends AsyncNotifier<ThemeMode> {
  ThemeMode? _pendingOverride;
  Future<void> _writeQueue = Future<void>.value();

  @override
  Future<ThemeMode> build() async {
    final prefs = await SharedPreferences.getInstance();
    final override = _pendingOverride;
    _pendingOverride = null;
    if (override != null) {
      return override;
    }
    return _decode(prefs.getString(themeModePrefKey));
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _pendingOverride = mode;
    state = AsyncData(mode);
    final queuedWrite = _writeQueue
        .catchError((Object _) {})
        .then((_) async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(themeModePrefKey, _encode(mode));
        });
    _writeQueue = queuedWrite.catchError((Object _) {});
    await queuedWrite;
  }

  static ThemeMode _decode(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  static String _encode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.system:
        return 'system';
      case ThemeMode.dark:
        return 'dark';
    }
  }
}

final themeModeProvider = AsyncNotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
