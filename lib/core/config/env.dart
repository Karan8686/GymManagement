/// Compile-time environment configuration loaded via `--dart-define` or
/// `--dart-define-from-file=dart_defines.json`.
abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String oauthRedirectUrl = String.fromEnvironment(
    'OAUTH_REDIRECT_URL',
    defaultValue: 'com.example.classes://login-callback',
  );

  // Optional compile-time overrides; at runtime these are loaded from
  // `public.app_config` via [AppConfigService].
  static const String cloudinaryCloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: '',
  );

  static const String cloudinaryUploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: '',
  );

  static const String whatsappBackendUrl = String.fromEnvironment(
    'WHATSAPP_BACKEND_URL',
    defaultValue: '',
  );

  static const String defaultSheetExportUrl = String.fromEnvironment(
    'DEFAULT_SHEET_URL',
    defaultValue: '',
  );

  /// Validates that required Supabase bootstrap configuration is present.
  static void validate() {
    final missing = <String>[];
    if (supabaseUrl.trim().isEmpty) missing.add('SUPABASE_URL');
    if (supabaseAnonKey.trim().isEmpty) missing.add('SUPABASE_ANON_KEY');
    if (missing.isNotEmpty) {
      throw StateError(
        'Missing required environment configuration: ${missing.join(', ')}. '
        'Pass them via --dart-define-from-file=dart_defines.json.',
      );
    }
  }
}
