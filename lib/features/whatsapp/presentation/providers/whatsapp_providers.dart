import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/config/app_config_service.dart';
import '../../../../core/supabase/supabase_client_provider.dart';
import '../../data/whatsapp_backend_service.dart';

/// SharedPreferences key controlling whether WhatsApp taps auto-send via Baileys.
const String useBaileysAutoSendPrefKey = 'use_baileys_auto_send';

/// Provides the [WhatsAppBackendService] instance.
final whatsappBackendServiceProvider = Provider<WhatsAppBackendService>((ref) {
  final config = ref.watch(appConfigProvider).valueOrNull;
  final baseUrl = config?.whatsappBackendUrl;
  final service = WhatsAppBackendService(
    baseUrl: (baseUrl != null && baseUrl.isNotEmpty) ? baseUrl : null,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Persisted toggle for "Use Baileys Auto-Send" (defaults to `false`).
class BaileysAutoSendNotifier extends AsyncNotifier<bool> {
  bool? _pendingOverride;
  Future<void> _writeQueue = Future<void>.value();

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    final override = _pendingOverride;
    _pendingOverride = null;
    if (override != null) {
      return override;
    }
    return prefs.getBool(useBaileysAutoSendPrefKey) ?? false;
  }

  Future<void> setEnabled(bool enabled) async {
    _pendingOverride = enabled;
    state = AsyncData(enabled);
    final writeFuture = _writeQueue
        .catchError((Object _) {})
        .then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(useBaileysAutoSendPrefKey, enabled);
    });
    _writeQueue = writeFuture.catchError((Object _) {});
    await writeFuture;
  }
}

final baileysAutoSendProvider =
    AsyncNotifierProvider<BaileysAutoSendNotifier, bool>(
  BaileysAutoSendNotifier.new,
);

Future<WhatsAppBackendService> _resolveConfiguredService(
  Ref ref,
  WhatsAppBackendService current,
) async {
  if (!current.isConfigured) {
    final configAsync = ref.watch(appConfigProvider);
    if (configAsync.isLoading && !configAsync.hasValue) {
      await ref.watch(appConfigProvider.future);
      return ref.read(whatsappBackendServiceProvider);
    }
  }
  return current;
}

/// Live WhatsApp Baileys connection status.
final whatsappStatusProvider =
    FutureProvider.autoDispose<WhatsAppConnectionStatus>((ref) async {
  final service = await _resolveConfiguredService(
    ref,
    ref.watch(whatsappBackendServiceProvider),
  );
  return service.getStatus();
});

/// Recent `due_reminder_log` entries from the backend.
final whatsappLogsProvider =
    FutureProvider.autoDispose<List<WhatsAppReminderLog>>((ref) async {
  final service = await _resolveConfiguredService(
    ref,
    ref.watch(whatsappBackendServiceProvider),
  );
  return service.getLogs(limit: 50);
});

/// Formats a [DateTime] as `YYYY-MM-DD` for `due_reminder_log.due_date` keys.
String formatDueDateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Maps `member_id -> Set<YYYY-MM-DD>` for all `due_reminder_log` rows with `status == 'sent'`.
final sentMemberDueKeysProvider =
    FutureProvider<Map<String, Set<String>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  final service = ref.watch(whatsappBackendServiceProvider);
  return service.fetchSentDueKeys(client);
});

/// Controller for bulk WhatsApp reminder jobs with automatic 3s polling while running.
class BulkSendController extends AsyncNotifier<BulkSendStatus> {
  static const Duration _pollInterval = Duration(seconds: 3);
  static const int _maxConsecutivePollErrors = 5;
  Timer? _pollTimer;
  int _consecutiveErrors = 0;
  bool _disposed = false;
  bool _isPollingRequest = false;

  WhatsAppBackendService get _service => ref.read(whatsappBackendServiceProvider);

  @override
  Future<BulkSendStatus> build() async {
    _disposed = false;
    final service = ref.watch(whatsappBackendServiceProvider);
    ref.onDispose(() {
      _disposed = true;
      _stopPolling();
    });
    try {
      final resolvedService = await _resolveConfiguredService(ref, service);
      final status = await resolvedService.getBulkStatus();
      if (_disposed) return status;
      if (status.running) {
        _startPolling();
      }
      return status;
    } on WhatsAppBackendException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        rethrow;
      }
      return const BulkSendStatus.idle();
    } catch (_) {
      return const BulkSendStatus.idle();
    }
  }

  void _startPolling() {
    if (_disposed) return;
    _consecutiveErrors = 0;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _poll() async {
    if (_disposed || _isPollingRequest) return;
    _isPollingRequest = true;
    try {
      final prev = state.valueOrNull;
      final status = await _service.getBulkStatus();
      if (_disposed) return;
      _consecutiveErrors = 0;
      state = AsyncData(status);

      final progressed = prev == null ||
          status.processed > prev.processed ||
          status.sent > prev.sent ||
          !status.running;
      if (progressed) {
        ref.invalidate(sentMemberDueKeysProvider);
      }
      if (!status.running) {
        _stopPolling();
        ref.invalidate(whatsappLogsProvider);
      }
    } on WhatsAppBackendException catch (e, st) {
      if (_disposed) return;
      _consecutiveErrors++;
      if (e.statusCode == 401 ||
          e.statusCode == 403 ||
          _consecutiveErrors >= _maxConsecutivePollErrors) {
        _stopPolling();
        state = AsyncError(e, st);
      }
    } catch (e, st) {
      if (_disposed) return;
      _consecutiveErrors++;
      if (_consecutiveErrors >= _maxConsecutivePollErrors) {
        _stopPolling();
        state = AsyncError(e, st);
      }
    } finally {
      _isPollingRequest = false;
    }
  }

  Future<BulkSendStatus> startBulk(List<String> memberIds) async {
    final status = await _service.startBulkSend(memberIds);
    if (_disposed) return status;
    state = AsyncData(status);
    ref.invalidate(sentMemberDueKeysProvider);
    if (status.running) {
      _startPolling();
    } else {
      _stopPolling();
    }
    return status;
  }

  Future<void> resetSent({List<String>? memberIds}) async {
    await _service.resetSentStatus(memberIds: memberIds);
    if (_disposed) return;
    ref.invalidate(sentMemberDueKeysProvider);
    ref.invalidate(whatsappLogsProvider);
  }
}

final bulkSendStatusProvider =
    AsyncNotifierProvider<BulkSendController, BulkSendStatus>(
  BulkSendController.new,
);
