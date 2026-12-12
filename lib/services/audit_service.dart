import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/logger.dart';

/// Action log for operational mutations.
/// Writes locally to [SharedPreferences] (up to 500 entries) and persists
/// durably to `public.audit_logs` in Supabase when authenticated.
class AuditService {
  static const String _auditKey = 'audit_log';
  static const int _maxEntries = 500;
  static Future<void> _localWriteQueue = Future<void>.value();

  static String? _currentUserId([SupabaseClient? client]) {
    try {
      return (client ?? Supabase.instance.client).auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Log a mutation action locally and to `public.audit_logs` if signed in.
  static Future<void> log(
    String action,
    String details, {
    SupabaseClient? client,
  }) async {
    final userId = _currentUserId(client);
    await (_localWriteQueue = _localWriteQueue.catchError((_) {}).then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final existing = prefs.getStringList(_auditKey) ?? [];

        final entry = jsonEncode({
          'action': action,
          'details': details,
          if (userId != null) 'user_id': userId,
          'timestamp': DateTime.now().toIso8601String(),
        });

        existing.insert(0, entry); // newest first

        if (existing.length > _maxEntries) {
          existing.removeRange(_maxEntries, existing.length);
        }

        await prefs.setStringList(_auditKey, existing);
        Logger.i('Audit', '📋 $action: $details');
      } catch (e) {
        Logger.e('Audit', 'Failed to write local audit log', e);
      }
    }));

    if (userId != null) {
      try {
        await (client ?? Supabase.instance.client).rpc(
          'log_audit_event',
          params: {
            'p_action': action,
            'p_details': details,
          },
        );
      } catch (e) {
        Logger.w('Audit', 'Failed to persist audit log to Supabase', e);
      }
    }
  }

  /// Get the most recent local audit log entries.
  static Future<List<Map<String, dynamic>>> getRecentLogs(int count) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final entries = prefs.getStringList(_auditKey) ?? [];
      final logs = <Map<String, dynamic>>[];

      for (final raw in entries) {
        if (logs.length >= count) break;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            logs.add(decoded);
          } else if (decoded is Map) {
            logs.add(Map<String, dynamic>.from(decoded));
          }
        } catch (e) {
          Logger.w('Audit', 'Skipping malformed local audit log entry', e);
        }
      }

      return logs;
    } catch (e) {
      Logger.e('Audit', 'Failed to read audit log', e);
      return [];
    }
  }

  /// Get total number of locally logged entries.
  static Future<int> getLogCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_auditKey) ?? []).length;
    } catch (e) {
      Logger.e('Audit', 'Failed to read audit log count', e);
      return 0;
    }
  }
}
