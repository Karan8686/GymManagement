import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:classes/features/whatsapp/data/whatsapp_backend_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeDueLogFilterBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  final _FakeDueLogSupabaseClient _client;
  _FakeDueLogFilterBuilder(this._client);

  @override
  PostgrestFilterBuilder<PostgrestList> eq(String column, Object value) {
    return this;
  }

  @override
  PostgrestFilterBuilder<PostgrestList> gte(String column, Object value) {
    _client.gteColumn = column;
    _client.gteValue = value.toString();
    return this;
  }

  @override
  PostgrestTransformBuilder<PostgrestList> order(
    String column, {
    bool ascending = false,
    bool nullsFirst = false,
    String? referencedTable,
  }) {
    return _FakeDueLogTransformBuilder(_client.rows);
  }

  @override
  PostgrestTransformBuilder<PostgrestList> range(
    int from,
    int to, {
    String? referencedTable,
  }) {
    return _FakeDueLogTransformBuilder(_client.rows);
  }
}

class _FakeDueLogTransformBuilder extends Fake
    implements PostgrestTransformBuilder<PostgrestList> {
  final PostgrestList _rows;
  _FakeDueLogTransformBuilder(this._rows);

  @override
  PostgrestTransformBuilder<PostgrestList> range(
    int from,
    int to, {
    String? referencedTable,
  }) {
    return this;
  }

  @override
  Future<R> then<R>(
    FutureOr<R> Function(PostgrestList value) onValue, {
    Function? onError,
  }) {
    return Future<PostgrestList>.value(_rows).then(onValue, onError: onError);
  }
}

class _FakeDueLogQueryBuilder extends Fake implements SupabaseQueryBuilder {
  final _FakeDueLogSupabaseClient _client;
  _FakeDueLogQueryBuilder(this._client);

  @override
  PostgrestFilterBuilder<PostgrestList> select([String columns = '*']) {
    return _FakeDueLogFilterBuilder(_client);
  }
}

class _FakeDueLogSupabaseClient extends Fake implements SupabaseClient {
  final PostgrestList rows;
  String? gteColumn;
  String? gteValue;

  _FakeDueLogSupabaseClient(this.rows);

  @override
  SupabaseQueryBuilder from(String table) => _FakeDueLogQueryBuilder(this);
}

void main() {
  const testBaseUrl = 'https://pavsheer-foods-whatsapp-backend.onrender.com';
  const testToken = 'test-jwt-token';

  group('WhatsAppBackendService', () {
    test('webQrUrl points to /qr?account=gym', () {
      final service = WhatsAppBackendService(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      expect(service.webQrUrl, '$testBaseUrl/qr?account=gym');
    });

    test('throws WhatsAppBackendException(401) when token is missing', () async {
      final service = WhatsAppBackendService(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => null,
      );

      await expectLater(
        service.getStatus(),
        throwsA(
          isA<WhatsAppBackendException>().having(
            (e) => e.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
    });

    test('getStatus parses connected status and sends Bearer token', () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode({
              'status': 'connected',
              'connected': true,
              'linkedPhone': '+919876543210',
              'lastError': null,
            }),
            200,
          );
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final status = await service.getStatus();

      expect(capturedRequest.method, 'GET');
      expect(capturedRequest.url.toString(), '$testBaseUrl/api/whatsapp/status');
      expect(capturedRequest.headers['Authorization'], 'Bearer $testToken');
      expect(status.status, 'connected');
      expect(status.connected, isTrue);
      expect(status.linkedPhone, '+919876543210');
      expect(status.lastError, isNull);
    });

    test('getStatus throws WhatsAppBackendException on HTTP error', () async {
      final service = WhatsAppBackendService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'error': 'Unauthorized'}),
            401,
          ),
        ),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      await expectLater(
        service.getStatus(),
        throwsA(
          isA<WhatsAppBackendException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.message, 'message', 'Unauthorized'),
        ),
      );
    });

    test('connect calls POST /api/whatsapp/connect', () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode({'status': 'qr_ready', 'connected': false}),
            200,
          );
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final status = await service.connect();

      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.url.toString(),
        '$testBaseUrl/api/whatsapp/connect',
      );
      expect(status.status, 'qr_ready');
      expect(status.connected, isFalse);
    });

    test('disconnect calls POST /api/whatsapp/disconnect', () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode({
              'status': 'disconnected',
              'connected': false,
              'lastError': 'Logged out',
            }),
            200,
          );
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final status = await service.disconnect();

      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.url.toString(),
        '$testBaseUrl/api/whatsapp/disconnect',
      );
      expect(status.status, 'disconnected');
      expect(status.connected, isFalse);
      expect(status.lastError, 'Logged out');
    });

    test('sendToMember posts member_id, phone, attachQr and handles 200 & 503',
        () async {
      late http.Request capturedRequest;
      final okService = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(jsonEncode({'message': 'Sent'}), 200);
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final okResult = await okService.sendToMember(
        memberId: 'mem-123',
        phone: '919876543210',
      );

      expect(capturedRequest.method, 'POST');
      expect(capturedRequest.url.toString(), '$testBaseUrl/api/whatsapp/send');
      expect(jsonDecode(capturedRequest.body), {
        'member_id': 'mem-123',
        'phone': '919876543210',
        'attachQr': true,
      });
      expect(okResult.ok, isTrue);
      expect(okResult.statusCode, 200);

      final failService = WhatsAppBackendService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'error': 'WhatsApp not connected'}),
            503,
          ),
        ),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final failResult = await failService.sendToMember(
        memberId: 'mem-123',
        phone: '919876543210',
      );

      expect(failResult.ok, isFalse);
      expect(failResult.statusCode, 503);
      expect(failResult.error, 'WhatsApp not connected');
    });

    test('sendDueReminders posts to /api/whatsapp/send-reminders?async=true',
        () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(jsonEncode({'queued': true}), 202);
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final result = await service.sendDueReminders();

      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.url.toString(),
        '$testBaseUrl/api/whatsapp/send-reminders?async=true',
      );
      expect(result['queued'], isTrue);
    });

    test('fetchSentDueKeys applies 120-day due_date filter and maps sent rows',
        () async {
      final fakeSupabase = _FakeDueLogSupabaseClient([
        {'member_id': 'm1', 'due_date': '2026-11-15'},
        {'member_id': 'm1', 'due_date': '2026-12-01T00:00:00Z'},
        {'member_id': '', 'due_date': '2026-12-01'},
      ]);
      final service = WhatsAppBackendService(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final result = await service.fetchSentDueKeys(
        fakeSupabase,
        now: DateTime(2026, 12, 10),
      );

      expect(fakeSupabase.gteColumn, 'due_date');
      expect(fakeSupabase.gteValue, '2026-08-12');
      expect(result, {
        'm1': {'2026-11-15', '2026-12-01'},
      });
    });

    test('getLogs fetches /api/whatsapp/logs?limit=50 and parses log entries',
        () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode({
              'logs': [
                {
                  'id': 'log-1',
                  'member_id': 'mem-1',
                  'member_name': 'Rahul',
                  'phone': '919876543210',
                  'status': 'sent',
                  'sent_at': '2026-12-04T10:00:00Z',
                },
                {
                  'id': 'log-2',
                  'member_id': 'mem-2',
                  'member_name': 'Amit',
                  'phone': '919811112222',
                  'status': 'failed',
                  'error': 'Session closed',
                },
              ],
            }),
            200,
          );
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final logs = await service.getLogs();

      expect(capturedRequest.method, 'GET');
      expect(
        capturedRequest.url.toString(),
        '$testBaseUrl/api/whatsapp/logs?limit=50',
      );
      expect(logs, hasLength(2));
      expect(logs[0].memberName, 'Rahul');
      expect(logs[0].status, 'sent');
      expect(logs[0].sentAt, isNotNull);
      expect(logs[1].status, 'failed');
      expect(logs[1].error, 'Session closed');
    });

    test('sendToMember treats ok:false on HTTP 200 as failure', () async {
      final service = WhatsAppBackendService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'ok': false, 'error': 'WhatsApp not connected'}),
            200,
          ),
        ),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final result = await service.sendToMember(
        memberId: 'mem-1',
        phone: '919876543210',
      );

      expect(result.ok, isFalse);
      expect(result.statusCode, 200);
      expect(result.error, 'WhatsApp not connected');
    });

    test('BulkSendStatus.fromJson parses progress fields and calculates progress',
        () {
      final status = BulkSendStatus.fromJson({
        'running': true,
        'total': 10,
        'processed': 4,
        'sent': 3,
        'failed': 1,
        'skipped': 0,
        'currentMemberName': 'Rahul',
        'startedAt': '2026-12-05T10:00:00Z',
        'finishedAt': null,
        'error': null,
      });

      expect(status.running, isTrue);
      expect(status.total, 10);
      expect(status.processed, 4);
      expect(status.sent, 3);
      expect(status.failed, 1);
      expect(status.skipped, 0);
      expect(status.currentMemberName, 'Rahul');
      expect(status.startedAt, isNotNull);
      expect(status.finishedAt, isNull);
      expect(status.error, isNull);
      expect(status.progress, closeTo(0.4, 0.0001));

      const idle = BulkSendStatus.idle();
      expect(idle.running, isFalse);
      expect(idle.progress, 0.0);
    });

    test('startBulkSend posts memberIds to /api/whatsapp/send-bulk', () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode({
              'running': true,
              'total': 2,
              'processed': 0,
              'sent': 0,
              'failed': 0,
              'skipped': 0,
              'currentMemberName': null,
              'startedAt': '2026-12-05T10:00:00Z',
            }),
            202,
          );
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final status = await service.startBulkSend(['mem-1', 'mem-2']);

      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.url.toString(),
        '$testBaseUrl/api/whatsapp/send-bulk',
      );
      expect(jsonDecode(capturedRequest.body), {
        'memberIds': ['mem-1', 'mem-2'],
      });
      expect(status.running, isTrue);
      expect(status.total, 2);
    });

    test('startBulkSend throws WhatsAppBackendException on 409 conflict',
        () async {
      final service = WhatsAppBackendService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'error': 'Bulk send already running'}),
            409,
          ),
        ),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      await expectLater(
        service.startBulkSend(['mem-1']),
        throwsA(
          isA<WhatsAppBackendException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.message, 'message', 'Bulk send already running'),
        ),
      );
    });

    test('getBulkStatus fetches /api/whatsapp/bulk-status', () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode({
              'running': false,
              'total': 5,
              'processed': 5,
              'sent': 4,
              'failed': 0,
              'skipped': 1,
              'finishedAt': '2026-12-05T10:05:00Z',
            }),
            200,
          );
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final status = await service.getBulkStatus();

      expect(capturedRequest.method, 'GET');
      expect(
        capturedRequest.url.toString(),
        '$testBaseUrl/api/whatsapp/bulk-status',
      );
      expect(status.running, isFalse);
      expect(status.sent, 4);
      expect(status.skipped, 1);
      expect(status.finishedAt, isNotNull);
    });

    test('resetSentStatus posts to /api/whatsapp/reset-sent', () async {
      late http.Request capturedRequest;
      final service = WhatsAppBackendService(
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(jsonEncode({'ok': true, 'deleted': 3}), 200);
        }),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final res = await service.resetSentStatus(memberIds: ['mem-1', 'mem-2']);

      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.url.toString(),
        '$testBaseUrl/api/whatsapp/reset-sent',
      );
      expect(jsonDecode(capturedRequest.body), {
        'memberIds': ['mem-1', 'mem-2'],
      });
      expect(res['deleted'], 3);
    });

    test('fetchSentDueKeys wraps SocketException and TimeoutException as WhatsAppBackendException',
        () async {
      final service = WhatsAppBackendService(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: testBaseUrl,
        accessTokenProvider: () => testToken,
      );

      final socketClient = _ThrowingDueLogSupabaseClient(
        const SocketException('No route to host'),
      );
      await expectLater(
        service.fetchSentDueKeys(socketClient),
        throwsA(isA<WhatsAppBackendException>()),
      );

      final timeoutClient = _ThrowingDueLogSupabaseClient(
        TimeoutException('Timed out'),
      );
      await expectLater(
        service.fetchSentDueKeys(timeoutClient),
        throwsA(isA<WhatsAppBackendException>()),
      );
    });
  });
}

class _ThrowingDueLogSupabaseClient extends Fake implements SupabaseClient {
  final Object error;
  _ThrowingDueLogSupabaseClient(this.error);

  @override
  SupabaseQueryBuilder from(String table) => _ThrowingDueLogQueryBuilder(error);
}

class _ThrowingDueLogQueryBuilder extends Fake implements SupabaseQueryBuilder {
  final Object error;
  _ThrowingDueLogQueryBuilder(this.error);

  @override
  PostgrestFilterBuilder<PostgrestList> select([String columns = '*']) {
    throw error;
  }
}
