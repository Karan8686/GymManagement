import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/env.dart';
import '../../../core/utils/error_message_utils.dart';

/// Exception thrown when a Baileys WhatsApp backend request fails.
class WhatsAppBackendException implements UserFacingException {
  final String message;
  final int? statusCode;

  const WhatsAppBackendException(this.message, {this.statusCode});

  @override
  String get userMessage => message.isNotEmpty
      ? message
      : 'WhatsApp service is currently unavailable.';

  @override
  String toString() => statusCode != null
      ? 'WhatsAppBackendException($statusCode): $message'
      : 'WhatsAppBackendException: $message';
}

/// Connection status returned by `GET /api/whatsapp/status`, `/connect`, `/disconnect`.
class WhatsAppConnectionStatus {
  final String status;
  final bool connected;
  final String? linkedPhone;
  final String? lastError;

  const WhatsAppConnectionStatus({
    required this.status,
    required this.connected,
    this.linkedPhone,
    this.lastError,
  });

  factory WhatsAppConnectionStatus.fromJson(Map<String, dynamic> json) {
    final rawStatus =
        (json['status'] ?? json['state'] ?? 'disconnected').toString();
    final isConnected =
        json['connected'] == true || rawStatus.toLowerCase() == 'connected';
    return WhatsAppConnectionStatus(
      status: rawStatus,
      connected: isConnected,
      linkedPhone: (json['linkedPhone'] ??
              json['linked_phone'] ??
              json['phone'] ??
              json['me'])
          ?.toString(),
      lastError: (json['lastError'] ?? json['last_error'] ?? json['error'])
          ?.toString(),
    );
  }
}

/// Entry from `due_reminder_log` returned by `GET /api/whatsapp/logs`.
class WhatsAppReminderLog {
  final String id;
  final String? memberId;
  final String? memberName;
  final String? phone;
  final String status;
  final String? error;
  final String? channel;
  final DateTime? sentAt;

  const WhatsAppReminderLog({
    required this.id,
    this.memberId,
    this.memberName,
    this.phone,
    required this.status,
    this.error,
    this.channel,
    this.sentAt,
  });

  factory WhatsAppReminderLog.fromJson(Map<String, dynamic> json) {
    final rawDate =
        json['sent_at'] ?? json['sentAt'] ?? json['created_at'] ?? json['createdAt'];
    DateTime? parsedDate;
    if (rawDate is String && rawDate.isNotEmpty) {
      parsedDate = DateTime.tryParse(rawDate)?.toLocal();
    }

    return WhatsAppReminderLog(
      id: (json['id'] ?? '').toString(),
      memberId: (json['member_id'] ?? json['memberId'])?.toString(),
      memberName: (json['member_name'] ?? json['memberName'])?.toString(),
      phone: json['phone']?.toString(),
      status: (json['status'] ?? 'unknown').toString(),
      error: (json['error'] ?? json['error_message'] ?? json['errorMessage'])
          ?.toString(),
      channel: json['channel']?.toString(),
      sentAt: parsedDate,
    );
  }
}

/// Result of `POST /api/whatsapp/send`.
class WhatsAppSendResult {
  final bool ok;
  final int statusCode;
  final String? message;
  final String? error;

  const WhatsAppSendResult({
    required this.ok,
    required this.statusCode,
    this.message,
    this.error,
  });
}

/// Bulk send job progress returned by `POST /api/whatsapp/send-bulk`
/// and `GET /api/whatsapp/bulk-status`.
class BulkSendStatus {
  final bool running;
  final int total;
  final int processed;
  final int sent;
  final int failed;
  final int skipped;
  final String? currentMemberName;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final String? error;

  const BulkSendStatus({
    required this.running,
    required this.total,
    required this.processed,
    required this.sent,
    required this.failed,
    required this.skipped,
    this.currentMemberName,
    this.startedAt,
    this.finishedAt,
    this.error,
  });

  const BulkSendStatus.idle()
      : running = false,
        total = 0,
        processed = 0,
        sent = 0,
        failed = 0,
        skipped = 0,
        currentMemberName = null,
        startedAt = null,
        finishedAt = null,
        error = null;

  double get progress =>
      total > 0 ? (processed / total).clamp(0.0, 1.0) : 0.0;

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _toDate(dynamic value) {
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }

  factory BulkSendStatus.fromJson(Map<String, dynamic> json) {
    return BulkSendStatus(
      running: json['running'] == true,
      total: _toInt(json['total']),
      processed: _toInt(json['processed']),
      sent: _toInt(json['sent']),
      failed: _toInt(json['failed']),
      skipped: _toInt(json['skipped']),
      currentMemberName:
          (json['currentMemberName'] ?? json['current_member_name'])?.toString(),
      startedAt: _toDate(json['startedAt'] ?? json['started_at']),
      finishedAt: _toDate(json['finishedAt'] ?? json['finished_at']),
      error: json['error']?.toString(),
    );
  }
}

/// HTTP client for the Baileys WhatsApp Automation backend.
class WhatsAppBackendService {
  static const Duration _timeout = Duration(seconds: 20);

  final http.Client _client;
  final String _baseUrl;
  final String? Function() _accessTokenProvider;

  WhatsAppBackendService({
    http.Client? client,
    String? baseUrl,
    String? Function()? accessTokenProvider,
  })  : _client = client ?? http.Client(),
        _baseUrl = _stripTrailingSlash(baseUrl ?? Env.whatsappBackendUrl),
        _accessTokenProvider = accessTokenProvider ?? _defaultTokenProvider;

  void dispose() => _client.close();

  static String _stripTrailingSlash(String url) {
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  static String? _defaultTokenProvider() {
    return Supabase.instance.client.auth.currentSession?.accessToken;
  }

  static Future<String?> _defaultAsyncTokenProvider() async {
    final auth = Supabase.instance.client.auth;
    final session = auth.currentSession;
    if (session == null) return null;
    if (session.isExpired) {
      try {
        final refreshed = await auth.refreshSession();
        return refreshed.session?.accessToken;
      } catch (_) {
        throw const WhatsAppBackendException(
          'Session expired, please sign in again',
          statusCode: 401,
        );
      }
    }
    return session.accessToken;
  }

  Future<http.Response> _getWithRetry(
    Uri uri,
    Map<String, String> headers, {
    int maxRetries = 2,
  }) async {
    var attempt = 0;
    while (true) {
      try {
        final response = await _client.get(uri, headers: headers).timeout(_timeout);
        if (response.statusCode >= 500 && attempt < maxRetries) {
          attempt++;
          await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
          continue;
        }
        return response;
      } on TimeoutException {
        if (attempt >= maxRetries) rethrow;
        attempt++;
        await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
      } on SocketException {
        if (attempt >= maxRetries) rethrow;
        attempt++;
        await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
      }
    }
  }

  /// Whether a non-empty backend URL has been configured.
  bool get isConfigured => _baseUrl.trim().isNotEmpty;

  /// Web QR page URL for linking the gym WhatsApp account.
  String get webQrUrl => _uri('/qr', const {'account': 'gym'}).toString();

  Future<Map<String, String>> _authHeaders() async {
    final token = _accessTokenProvider != _defaultTokenProvider
        ? _accessTokenProvider()
        : await _defaultAsyncTokenProvider();
    if (token == null || token.isEmpty) {
      throw const WhatsAppBackendException(
        'Not authenticated: missing Supabase session token',
        statusCode: 401,
      );
    }
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    if (_baseUrl.trim().isEmpty) {
      throw const WhatsAppBackendException(
        'WhatsApp backend URL is not configured. Set whatsapp_backend_url in Supabase app_config.',
      );
    }
    final uri = Uri.parse('$_baseUrl$path');
    if (uri.host.isEmpty) {
      throw WhatsAppBackendException(
        'Invalid WhatsApp backend URL: $_baseUrl',
      );
    }
    if (queryParameters == null || queryParameters.isEmpty) return uri;
    return uri.replace(queryParameters: queryParameters);
  }

  Map<String, dynamic> _decodeObject(String body) {
    if (body.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      return <String, dynamic>{'data': decoded};
    } on FormatException {
      throw const WhatsAppBackendException(
        'Invalid JSON response from WhatsApp backend',
      );
    }
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final map = _decodeObject(response.body);
      final err = map['error'] ?? map['message'] ?? map['detail'];
      if (err != null && err.toString().isNotEmpty) return err.toString();
    } catch (_) {
      // Ignore JSON parse errors on error responses.
    }
    return 'Request failed (${response.statusCode})';
  }

  Future<WhatsAppConnectionStatus> getStatus() async {
    final headers = await _authHeaders();
    final response = await _getWithRetry(_uri('/api/whatsapp/status'), headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }
    return WhatsAppConnectionStatus.fromJson(_decodeObject(response.body));
  }

  Future<WhatsAppConnectionStatus> connect() async {
    final headers = await _authHeaders();
    final response = await _client
        .post(_uri('/api/whatsapp/connect'), headers: headers)
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }
    return WhatsAppConnectionStatus.fromJson(_decodeObject(response.body));
  }

  Future<WhatsAppConnectionStatus> disconnect() async {
    final headers = await _authHeaders();
    final response = await _client
        .post(_uri('/api/whatsapp/disconnect'), headers: headers)
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }
    return WhatsAppConnectionStatus.fromJson(_decodeObject(response.body));
  }

  Future<WhatsAppSendResult> sendToMember({
    required String memberId,
    required String phone,
    String? message,
    bool attachQr = true,
  }) async {
    try {
      final headers = await _authHeaders();
      final response = await _client
          .post(
            _uri('/api/whatsapp/send'),
            headers: headers,
            body: jsonEncode({
              'member_id': memberId,
              'phone': phone,
              if (message != null && message.trim().isNotEmpty)
                'message': message,
              'attachQr': attachQr,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final map = _decodeObject(response.body);
        if (map['ok'] == false) {
          final err = map['error'] ?? map['message'] ?? 'Send failed';
          return WhatsAppSendResult(
            ok: false,
            statusCode: response.statusCode,
            error: err.toString(),
          );
        }
        return WhatsAppSendResult(
          ok: true,
          statusCode: response.statusCode,
          message: map['message']?.toString(),
        );
      }

      return WhatsAppSendResult(
        ok: false,
        statusCode: response.statusCode,
        error: _extractErrorMessage(response),
      );
    } on WhatsAppBackendException catch (e) {
      return WhatsAppSendResult(
        ok: false,
        statusCode: e.statusCode ?? 0,
        error: e.message,
      );
    } on TimeoutException {
      return const WhatsAppSendResult(
        ok: false,
        statusCode: 0,
        error: 'Request to WhatsApp backend timed out',
      );
    } on SocketException {
      return const WhatsAppSendResult(
        ok: false,
        statusCode: 0,
        error: 'Unable to reach WhatsApp backend',
      );
    } on http.ClientException catch (e) {
      return WhatsAppSendResult(
        ok: false,
        statusCode: 0,
        error: e.message,
      );
    }
  }

  Future<Map<String, dynamic>> sendDueReminders() async {
    final headers = await _authHeaders();
    final response = await _client
        .post(
          _uri('/api/whatsapp/send-reminders', {'async': 'true'}),
          headers: headers,
        )
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }
    return _decodeObject(response.body);
  }

  Future<List<WhatsAppReminderLog>> getLogs({int limit = 50}) async {
    final headers = await _authHeaders();
    final response = await _getWithRetry(
      _uri('/api/whatsapp/logs', {'limit': limit.toString()}),
      headers,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }

    if (response.body.trim().isEmpty) return const [];
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const WhatsAppBackendException(
        'Invalid JSON response from WhatsApp backend',
      );
    }
    final List<dynamic> rawList;
    if (decoded is List<dynamic>) {
      rawList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      final logs = decoded['logs'] ?? decoded['data'] ?? decoded['items'];
      rawList = logs is List<dynamic> ? logs : const [];
    } else {
      rawList = const [];
    }

    return rawList
        .whereType<Map<String, dynamic>>()
        .map(WhatsAppReminderLog.fromJson)
        .toList();
  }

  Future<BulkSendStatus> startBulkSend(List<String> memberIds) async {
    final headers = await _authHeaders();
    final response = await _client
        .post(
          _uri('/api/whatsapp/send-bulk'),
          headers: headers,
          body: jsonEncode({'memberIds': memberIds}),
        )
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }
    final map = _decodeObject(response.body);
    final statusMap =
        map['status'] is Map<String, dynamic> ? map['status'] as Map<String, dynamic> : map;
    return BulkSendStatus.fromJson(statusMap);
  }

  Future<BulkSendStatus> getBulkStatus() async {
    final headers = await _authHeaders();
    final response =
        await _getWithRetry(_uri('/api/whatsapp/bulk-status'), headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }
    final map = _decodeObject(response.body);
    final statusMap =
        map['status'] is Map<String, dynamic> ? map['status'] as Map<String, dynamic> : map;
    return BulkSendStatus.fromJson(statusMap);
  }

  Future<Map<String, dynamic>> resetSentStatus({List<String>? memberIds}) async {
    final headers = await _authHeaders();
    final response = await _client
        .post(
          _uri('/api/whatsapp/reset-sent'),
          headers: headers,
          body: jsonEncode({
            if (memberIds != null) 'memberIds': memberIds,
          }),
        )
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WhatsAppBackendException(
        _extractErrorMessage(response),
        statusCode: response.statusCode,
      );
    }
    return _decodeObject(response.body);
  }

  /// Fetches `(member_id, due_date)` pairs from `due_reminder_log` where
  /// `status == 'sent'` within the last 120 days, paginating in 1000-row chunks.
  Future<Map<String, Set<String>>> fetchSentDueKeys(
    SupabaseClient client, {
    DateTime? now,
  }) async {
    const pageSize = 1000;
    final cutoff = (now ?? DateTime.now()).subtract(const Duration(days: 120));
    final cutoffKey =
        '${cutoff.year.toString().padLeft(4, '0')}-'
        '${cutoff.month.toString().padLeft(2, '0')}-'
        '${cutoff.day.toString().padLeft(2, '0')}';

    final result = <String, Set<String>>{};
    var from = 0;

    try {
      while (true) {
        final rows = await client
            .from('due_reminder_log')
            .select('member_id, due_date')
            .eq('status', 'sent')
            .gte('due_date', cutoffKey)
            .order('id', ascending: true)
            .range(from, from + pageSize - 1);

        final list = rows as List;
        for (final row in list) {
          final memberId = row['member_id']?.toString();
          final dueKey = _normalizeDueDateKey(row['due_date']);
          if (memberId == null || memberId.isEmpty || dueKey == null) continue;
          result.putIfAbsent(memberId, () => <String>{}).add(dueKey);
        }

        if (list.length < pageSize) break;
        from += pageSize;
      }
    } on PostgrestException catch (e) {
      throw WhatsAppBackendException(
        'Failed to fetch sent reminder logs: ${e.message}',
      );
    } on TimeoutException {
      throw const WhatsAppBackendException(
        'Timed out while fetching sent reminder logs',
      );
    } on SocketException {
      throw const WhatsAppBackendException(
        'Unable to reach database for sent reminder logs',
      );
    } on http.ClientException catch (e) {
      throw WhatsAppBackendException(
        'Failed to fetch sent reminder logs: ${e.message}',
      );
    }

    return result;
  }

  static String? _normalizeDueDateKey(dynamic raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    if (str.isEmpty) return null;
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(str)) {
      return str.substring(0, 10);
    }
    final parsed = DateTime.tryParse(str);
    if (parsed == null) return null;
    final y = parsed.year.toString().padLeft(4, '0');
    final m = parsed.month.toString().padLeft(2, '0');
    final d = parsed.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
