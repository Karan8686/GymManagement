import 'package:flutter/foundation.dart';

class Logger {
  static void d(String tag, String message, [dynamic error]) {
    if (!kDebugMode) return;
    debugPrint('[$tag] DEBUG: $message${error != null ? '\nError: $error' : ''}');
  }

  static void i(String tag, String message) {
    if (!kDebugMode) return;
    debugPrint('[$tag] INFO: $message');
  }

  static void w(String tag, String message, [dynamic error]) {
    if (!kDebugMode) return;
    debugPrint('[$tag] WARN: $message${error != null ? '\nError: $error' : ''}');
  }

  static void e(String tag, String message, dynamic error, [StackTrace? stackTrace]) {
    if (!kDebugMode) return;
    debugPrint('[$tag] ERROR: $message');
    if (error != null) debugPrint('Error: $error');
    if (stackTrace != null) debugPrint('StackTrace: $stackTrace');
  }
}
