class Logger {
  static void d(String tag, String message, [dynamic error]) {
    print('[$tag] DEBUG: $message${error != null ? '\nError: $error' : ''}');
  }

  static void i(String tag, String message) {
    print('[$tag] INFO: $message');
  }

  static void w(String tag, String message, [dynamic error]) {
    print('[$tag] WARN: $message${error != null ? '\nError: $error' : ''}');
  }

  static void e(String tag, String message, dynamic error, [StackTrace? stackTrace]) {
    print('[$tag] ERROR: $message');
    if (error != null) print('Error: $error');
    if (stackTrace != null) print('StackTrace: $stackTrace');
  }
}

