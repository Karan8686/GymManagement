import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../utils/logger.dart';
import '../supabase/supabase_client_provider.dart';
import 'env.dart';

/// Runtime application configuration fetched from `public.app_config`
/// with `SharedPreferences` offline caching and compile-time [Env] overrides.
@immutable
class AppConfig {
  final String cloudinaryCloudName;
  final String cloudinaryUploadPreset;
  final String whatsappBackendUrl;
  final String defaultSheetExportUrl;

  const AppConfig({
    this.cloudinaryCloudName = '',
    this.cloudinaryUploadPreset = '',
    this.whatsappBackendUrl = '',
    this.defaultSheetExportUrl = '',
  });

  factory AppConfig.fromEnv() {
    return const AppConfig(
      cloudinaryCloudName: Env.cloudinaryCloudName,
      cloudinaryUploadPreset: Env.cloudinaryUploadPreset,
      whatsappBackendUrl: Env.whatsappBackendUrl,
      defaultSheetExportUrl: Env.defaultSheetExportUrl,
    );
  }

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    return AppConfig(
      cloudinaryCloudName: json['cloudinaryCloudName']?.toString() ?? '',
      cloudinaryUploadPreset: json['cloudinaryUploadPreset']?.toString() ?? '',
      whatsappBackendUrl: json['whatsappBackendUrl']?.toString() ?? '',
      defaultSheetExportUrl: json['defaultSheetExportUrl']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'cloudinaryCloudName': cloudinaryCloudName,
      'cloudinaryUploadPreset': cloudinaryUploadPreset,
      'whatsappBackendUrl': whatsappBackendUrl,
      'defaultSheetExportUrl': defaultSheetExportUrl,
    };
  }
}

/// Service that loads runtime configuration from Supabase `public.app_config`
/// with stale-while-revalidate caching in [SharedPreferences].
class AppConfigService {
  final SupabaseClient _client;
  static const String _tableName = 'app_config';
  static const String cacheKey = 'app_config_cache_v1';
  static const Duration _fetchTimeout = Duration(seconds: 5);

  const AppConfigService(this._client);

  static String _pick(String envVal, String? fallback) =>
      envVal.trim().isNotEmpty ? envVal.trim() : (fallback ?? '').trim();

  static AppConfig _mergeWithEnv(AppConfig base) {
    return AppConfig(
      cloudinaryCloudName:
          _pick(Env.cloudinaryCloudName, base.cloudinaryCloudName),
      cloudinaryUploadPreset:
          _pick(Env.cloudinaryUploadPreset, base.cloudinaryUploadPreset),
      whatsappBackendUrl:
          _pick(Env.whatsappBackendUrl, base.whatsappBackendUrl),
      defaultSheetExportUrl:
          _pick(Env.defaultSheetExportUrl, base.defaultSheetExportUrl),
    );
  }

  Future<AppConfig?> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(cacheKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppConfig.fromJson(decoded);
      }
      if (decoded is Map) {
        return AppConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (e) {
      Logger.w('AppConfig', 'Failed to read cached AppConfig', e);
    }
    return null;
  }

  Future<void> _writeCache(AppConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cacheKey, jsonEncode(config.toJson()));
    } catch (e) {
      Logger.w('AppConfig', 'Failed to cache AppConfig', e);
    }
  }

  Future<AppConfig> fetchConfig() async {
    final cached = await _readCache();
    try {
      final rows = await _client
          .from(_tableName)
          .select('key, value')
          .timeout(_fetchTimeout);
      final map = <String, String>{};
      for (final row in rows) {
        final key = row['key']?.toString().trim();
        final value = row['value']?.toString().trim() ?? '';
        if (key != null && key.isNotEmpty) {
          map[key] = value;
        }
      }

      final fresh = _mergeWithEnv(
        AppConfig(
          cloudinaryCloudName: map['cloudinary_cloud_name'] ?? '',
          cloudinaryUploadPreset: map['cloudinary_upload_preset'] ?? '',
          whatsappBackendUrl: map['whatsapp_backend_url'] ?? '',
          defaultSheetExportUrl: map['default_sheet_url'] ?? '',
        ),
      );
      await _writeCache(fresh);
      return fresh;
    } catch (e) {
      Logger.w('AppConfig', 'Failed to load runtime config from Supabase', e);
      if (cached != null) {
        return _mergeWithEnv(cached);
      }
      return AppConfig.fromEnv();
    }
  }
}

final appConfigServiceProvider = Provider<AppConfigService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return AppConfigService(client);
});

final appConfigProvider = FutureProvider<AppConfig>((ref) async {
  return ref.watch(appConfigServiceProvider).fetchConfig();
});
