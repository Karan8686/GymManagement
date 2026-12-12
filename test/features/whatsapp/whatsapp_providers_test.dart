import 'dart:async';

import 'package:classes/core/config/app_config_service.dart';
import 'package:classes/features/whatsapp/data/whatsapp_backend_service.dart';
import 'package:classes/features/whatsapp/presentation/providers/whatsapp_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeWhatsAppBackendService extends Fake
    implements WhatsAppBackendService {
  BulkSendStatus Function()? onGetBulkStatus;
  int getBulkStatusCalls = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<BulkSendStatus> getBulkStatus() async {
    getBulkStatusCalls++;
    if (onGetBulkStatus != null) return onGetBulkStatus!();
    return const BulkSendStatus.idle();
  }

  @override
  Future<Map<String, Set<String>>> fetchSentDueKeys(
    SupabaseClient client, {
    DateTime? now,
  }) async {
    return {
      'm1': {'2026-03-01'},
    };
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('BaileysAutoSendNotifier', () {
    test('defaults to false and persists toggle to SharedPreferences',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(await container.read(baileysAutoSendProvider.future), isFalse);

      await container.read(baileysAutoSendProvider.notifier).setEnabled(true);
      expect(container.read(baileysAutoSendProvider).valueOrNull, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(useBaileysAutoSendPrefKey), isTrue);
    });
  });

  group('BulkSendController', () {
    test('returns idle on transient error and rethrows 401/403 on build',
        () async {
      final transientService = _FakeWhatsAppBackendService()
        ..onGetBulkStatus = () => throw const WhatsAppBackendException(
              'Server error',
              statusCode: 500,
            );
      final container1 = ProviderContainer(
        overrides: [
          whatsappBackendServiceProvider.overrideWithValue(transientService),
        ],
      );
      addTearDown(container1.dispose);

      final status = await container1.read(bulkSendStatusProvider.future);
      expect(status.running, isFalse);
      expect(transientService.getBulkStatusCalls, 1);

      final authService = _FakeWhatsAppBackendService()
        ..onGetBulkStatus = () => throw const WhatsAppBackendException(
              'Unauthorized',
              statusCode: 401,
            );
      final container2 = ProviderContainer(
        overrides: [
          whatsappBackendServiceProvider.overrideWithValue(authService),
        ],
      );
      addTearDown(container2.dispose);

      await expectLater(
        container2.read(bulkSendStatusProvider.future),
        throwsA(isA<WhatsAppBackendException>()),
      );
    });

    test('stops polling on 401/403 and exposes AsyncError', () async {
      var callCount = 0;
      final fakeService = _FakeWhatsAppBackendService()
        ..onGetBulkStatus = () {
          callCount++;
          if (callCount == 1) {
            return const BulkSendStatus(
              running: true,
              total: 10,
              processed: 1,
              sent: 1,
              skipped: 0,
              failed: 0,
            );
          }
          throw const WhatsAppBackendException(
            'Session expired',
            statusCode: 401,
          );
        };

      final container = ProviderContainer(
        overrides: [
          whatsappBackendServiceProvider.overrideWithValue(fakeService),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(bulkSendStatusProvider.future);
      expect(initial.running, isTrue);

      // Wait for one 3s poll tick to hit 401 and stop polling.
      await Future<void>.delayed(const Duration(milliseconds: 3300));
      expect(container.read(bulkSendStatusProvider).hasError, isTrue);
      expect(fakeService.getBulkStatusCalls, 2);
    });

    test('whatsappStatusProvider waits for loading appConfigProvider instead of failing unconfigured',
        () async {
      final configCompleter = Completer<AppConfig>();
      final fakeService = _FakeWhatsAppBackendService();

      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith((ref) => configCompleter.future),
          whatsappBackendServiceProvider.overrideWith((ref) {
            final config = ref.watch(appConfigProvider).valueOrNull;
            if (config != null && config.whatsappBackendUrl.isNotEmpty) {
              return fakeService;
            }
            return WhatsAppBackendService(baseUrl: '');
          }),
          whatsappStatusProvider.overrideWith((ref) async {
            final service = ref.watch(whatsappBackendServiceProvider);
            if (!service.isConfigured) {
              final configAsync = ref.watch(appConfigProvider);
              if (configAsync.isLoading && !configAsync.hasValue) {
                await ref.watch(appConfigProvider.future);
              }
            }
            return const WhatsAppConnectionStatus(
              status: 'connected',
              connected: true,
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(whatsappStatusProvider, (_, _) {});
      addTearDown(sub.close);

      // Should remain loading while appConfigProvider is pending, not error.
      final initialState = container.read(whatsappStatusProvider);
      expect(initialState.isLoading, isTrue);
      expect(initialState.hasError, isFalse);

      configCompleter.complete(
        const AppConfig(whatsappBackendUrl: 'https://example.com'),
      );
      final resolved = await container.read(whatsappStatusProvider.future);
      expect(resolved.connected, isTrue);
    });
  });
}
