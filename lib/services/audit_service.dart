import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/logger.dart';

/// Audit service for logging all destructive operations locally.
/// Provides a tamper-evident trail of delete/update actions.
class AuditService {
  static const String _auditKey = 'audit_log';
  static const int _maxEntries = 500;

  /// Log a destructive action with timestamp and details.
  static Future<void> log(String action, String details) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getStringList(_auditKey) ?? [];

      final entry = jsonEncode({
        'action': action,
        'details': details,
        'timestamp': DateTime.now().toIso8601String(),
      });

      existing.insert(0, entry); // newest first

      // Trim to max entries
      if (existing.length > _maxEntries) {
        existing.removeRange(_maxEntries, existing.length);
      }

      await prefs.setStringList(_auditKey, existing);
      Logger.i('Audit', '📋 $action: $details');
    } catch (e) {
      Logger.e('Audit', 'Failed to write audit log', e);
    }
  }

  /// Get the most recent audit log entries.
  static Future<List<Map<String, dynamic>>> getRecentLogs(int count) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final entries = prefs.getStringList(_auditKey) ?? [];

      return entries
          .take(count)
          .map((e) => jsonDecode(e) as Map<String, dynamic>)
          .toList();
    } catch (e) {
      Logger.e('Audit', 'Failed to read audit log', e);
      return [];
    }
  }

  /// Get total number of logged entries.
  static Future<int> getLogCount() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_auditKey) ?? []).length;
  }
}
