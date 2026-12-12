import 'dart:async';
import 'dart:convert';

import 'package:classes/core/config/app_config_service.dart';
import 'package:classes/core/supabase/supabase_client_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeConfigFilterBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  final PostgrestList? rows;
  final Object? error;

  _FakeConfigFilterBuilder({this.rows, this.error});

  @override
  Future<PostgrestList> timeout(
    Duration timeLimit, {
    FutureOr<PostgrestList> Function()? onTimeout,
  }) {
    if (error != null) {
      return Future<PostgrestList>.error(error!);
    }
    return Future<PostgrestList>.value(rows ?? const []);
  }

  @override
  Future<R> then<R>(
    FutureOr<R> Function(PostgrestList value) onValue, {
    Function? onError,
  }) {
    if (error != null) {
      return Future<PostgrestList>.error(error!)
          .then(onValue, onError: onError);
    }
    return Future<PostgrestList>.value(rows ?? const [])
        .then(onValue, onError: onError);
  }
}

class _FakeConfigQueryBuilder extends Fake implements SupabaseQueryBuilder {
  final PostgrestList? rows;
  final Object? error;

  _FakeConfigQueryBuilder({this.rows, this.error});

  @override
  PostgrestFilterBuilder<PostgrestList> select([String columns = '*']) {
    return _FakeConfigFilterBuilder(rows: rows, error: error);
  }
}

class _FakeConfigSupabaseClient extends Fake implements SupabaseClient {
  PostgrestList? rows;
  Object? error;

  @override
  SupabaseQueryBuilder from(String table) {
    return _FakeConfigQueryBuilder(rows: rows, error: error);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppConfig serialization', () {
    test('supports toJson and fromJson round-trip', () {
      const config = AppConfig(
        cloudinaryCloudName: 'demo-cloud',
        cloudinaryUploadPreset: 'demo-preset',
        whatsappBackendUrl: 'https://wa.example.com',
        defaultSheetExportUrl: 'https://docs.google.com/spreadsheets/d/abc/export?format=csv',
      );

      final restored = AppConfig.fromJson(config.toJson());
      expect(restored.cloudinaryCloudName, 'demo-cloud');
      expect(restored.cloudinaryUploadPreset, 'demo-preset');
      expect(restored.whatsappBackendUrl, 'https://wa.example.com');
      expect(
        restored.defaultSheetExportUrl,
        'https://docs.google.com/spreadsheets/d/abc/export?format=csv',
      );
    });
  });

  group('AppConfigService', () {
    test('fetches from Supabase and persists to SharedPreferences cache',
        () async {
      final client = _FakeConfigSupabaseClient()
        ..rows = [
          {'key': 'cloudinary_cloud_name', 'value': 'cloud-1'},
          {'key': 'cloudinary_upload_preset', 'value': 'preset-1'},
          {'key': 'whatsapp_backend_url', 'value': 'https://bot.example.com'},
          {'key': 'default_sheet_url', 'value': 'https://sheet.example.com'},
        ];
      final service = AppConfigService(client);

      final config = await service.fetchConfig();
      expect(config.cloudinaryCloudName, 'cloud-1');
      expect(config.cloudinaryUploadPreset, 'preset-1');
      expect(config.whatsappBackendUrl, 'https://bot.example.com');
      expect(config.defaultSheetExportUrl, 'https://sheet.example.com');

      final prefs = await SharedPreferences.getInstance();
      final cachedRaw = prefs.getString(AppConfigService.cacheKey);
      expect(cachedRaw, isNotNull);
      final cached = AppConfig.fromJson(
        Map<String, dynamic>.from(jsonDecode(cachedRaw!) as Map),
      );
      expect(cached.cloudinaryCloudName, 'cloud-1');
    });

    test('falls back to cached SharedPreferences config when offline or erroring',
        () async {
      SharedPreferences.setMockInitialValues({
        AppConfigService.cacheKey: jsonEncode(const AppConfig(
          cloudinaryCloudName: 'cached-cloud',
          cloudinaryUploadPreset: 'cached-preset',
          whatsappBackendUrl: 'https://cached.example.com',
        ).toJson()),
      });

      final client = _FakeConfigSupabaseClient()
        ..error = Exception('Network unreachable');
      final service = AppConfigService(client);

      final config = await service.fetchConfig();
      expect(config.cloudinaryCloudName, 'cached-cloud');
      expect(config.cloudinaryUploadPreset, 'cached-preset');
      expect(config.whatsappBackendUrl, 'https://cached.example.com');
    });

    test('appConfigProvider notifies watchers when background refresh updates config',
        () async {
      SharedPreferences.setMockInitialValues({
        AppConfigService.cacheKey: jsonEncode(const AppConfig(
          cloudinaryCloudName: 'cached-cloud',
          cloudinaryUploadPreset: 'cached-preset',
          whatsappBackendUrl: 'https://cached.example.com',
        ).toJson()),
      });

      final client = _FakeConfigSupabaseClient()
        ..rows = [
          {'key': 'cloudinary_cloud_name', 'value': 'fresh-cloud'},
          {'key': 'cloudinary_upload_preset', 'value': 'fresh-preset'},
          {'key': 'whatsapp_backend_url', 'value': 'https://fresh.example.com'},
          {'key': 'default_sheet_url', 'value': 'https://fresh-sheet.example.com'},
        ];

      final container = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);

      final emitted = <AppConfig>[];
      container.listen<AsyncValue<AppConfig>>(
        appConfigProvider,
        (_, next) {
          if (next.hasValue) {
            emitted.add(next.requireValue);
          }
        },
        fireImmediately: true,
      );

      final initial = await container.read(appConfigProvider.future);
      expect(initial.cloudinaryCloudName, 'cached-cloud');

      // Allow background refreshConfig() microtasks/async work to complete.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final updated = await container.read(appConfigProvider.future);
      expect(updated.cloudinaryCloudName, 'fresh-cloud');
      expect(updated.whatsappBackendUrl, 'https://fresh.example.com');
      expect(emitted.map((c) => c.cloudinaryCloudName),
          containsAllInOrder(['cached-cloud', 'fresh-cloud']));
    });

    test('does not overwrite valid cached config when Supabase returns 0 rows',
        () async {
      SharedPreferences.setMockInitialValues({
        AppConfigService.cacheKey: jsonEncode(const AppConfig(
          cloudinaryCloudName: 'cached-cloud',
          cloudinaryUploadPreset: 'cached-preset',
          whatsappBackendUrl: 'https://cached.example.com',
        ).toJson()),
      });

      final client = _FakeConfigSupabaseClient()..rows = const [];
      final service = AppConfigService(client);

      final refreshed = await service.refreshConfig();
      expect(refreshed, isNull);

      final prefs = await SharedPreferences.getInstance();
      final cachedRaw = prefs.getString(AppConfigService.cacheKey);
      expect(cachedRaw, isNotNull);
      final cached = AppConfig.fromJson(
        Map<String, dynamic>.from(jsonDecode(cachedRaw!) as Map),
      );
      expect(cached.cloudinaryCloudName, 'cached-cloud');
      expect(cached.whatsappBackendUrl, 'https://cached.example.com');
    });

    test('ref.invalidate(appConfigProvider) re-fetches after background update',
        () async {
      SharedPreferences.setMockInitialValues({
        AppConfigService.cacheKey: jsonEncode(const AppConfig(
          cloudinaryCloudName: 'cached-cloud',
        ).toJson()),
      });

      final client = _FakeConfigSupabaseClient()
        ..rows = [
          {'key': 'cloudinary_cloud_name', 'value': 'v1-cloud'},
        ];

      final container = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);

      // Keep provider alive so background update applies.
      final sub = container.listen(appConfigProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(appConfigProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        (await container.read(appConfigProvider.future)).cloudinaryCloudName,
        'v1-cloud',
      );

      // Clear cache and update remote to verify invalidate actually re-fetches.
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConfigService.cacheKey);
      client.rows = [
        {'key': 'cloudinary_cloud_name', 'value': 'v2-cloud'},
      ];

      container.invalidate(appConfigProvider);
      final reloaded = await container.read(appConfigProvider.future);
      expect(reloaded.cloudinaryCloudName, 'v2-cloud');
    });
  });
}
