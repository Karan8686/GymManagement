import 'dart:async';

import 'package:classes/services/audit_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeGoTrueClient extends Fake implements GoTrueClient {
  final User? _user;
  _FakeGoTrueClient(this._user);

  @override
  User? get currentUser => _user;
}

class _FakeAuditFilterBuilder<T> extends Fake
    implements PostgrestFilterBuilder<T> {
  final Object? error;
  _FakeAuditFilterBuilder({this.error});

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    if (error != null) {
      return Future<T>.error(error!).then(onValue, onError: onError);
    }
    return Future<T>.value(null as T).then(onValue, onError: onError);
  }
}

class _FakeAuditSupabaseClient extends Fake implements SupabaseClient {
  final User? user;
  final Object? rpcError;
  final List<Map<String, dynamic>> rpcCalls = [];

  _FakeAuditSupabaseClient(this.user, {this.rpcError});

  @override
  GoTrueClient get auth => _FakeGoTrueClient(user);

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get = false,
  }) {
    rpcCalls.add({
      'fn': fn,
      'params': params == null ? null : Map<String, dynamic>.from(params),
    });
    return _FakeAuditFilterBuilder<T>(error: rpcError);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AuditService', () {
    test('returns empty list and zero count initially', () async {
      expect(await AuditService.getLogCount(), 0);
      expect(await AuditService.getRecentLogs(10), isEmpty);
    });

    test('log records action, details, and timestamp newest-first', () async {
      await AuditService.log('DELETE_MEMBER', 'Deleted member #1');
      await AuditService.log('UPDATE_MEMBER', 'Updated member #2');

      expect(await AuditService.getLogCount(), 2);

      final logs = await AuditService.getRecentLogs(10);
      expect(logs, hasLength(2));
      expect(logs[0]['action'], 'UPDATE_MEMBER');
      expect(logs[0]['details'], 'Updated member #2');
      expect(DateTime.tryParse(logs[0]['timestamp'] as String), isNotNull);

      expect(logs[1]['action'], 'DELETE_MEMBER');
      expect(logs[1]['details'], 'Deleted member #1');
    });

    test('getRecentLogs respects the requested count', () async {
      await AuditService.log('ACTION_1', 'First');
      await AuditService.log('ACTION_2', 'Second');
      await AuditService.log('ACTION_3', 'Third');

      final recent = await AuditService.getRecentLogs(2);
      expect(recent, hasLength(2));
      expect(recent[0]['action'], 'ACTION_3');
      expect(recent[1]['action'], 'ACTION_2');
    });

    test('enforces the 500-entry cap keeping the newest entries', () async {
      for (var i = 0; i < 505; i++) {
        await AuditService.log('ACTION_$i', 'Entry $i');
      }

      expect(await AuditService.getLogCount(), 500);

      final logs = await AuditService.getRecentLogs(500);
      expect(logs, hasLength(500));
      expect(logs.first['action'], 'ACTION_504');
      expect(logs.last['action'], 'ACTION_5');
    });

    test('persists via log_audit_event RPC when authenticated', () async {
      const fakeUser = User(
        id: 'admin-uuid-1',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final fakeClient = _FakeAuditSupabaseClient(fakeUser);

      await AuditService.log(
        'DELETE_MEMBER',
        'Deleted member m-1',
        client: fakeClient,
      );

      expect(fakeClient.rpcCalls, hasLength(1));
      expect(fakeClient.rpcCalls.first, {
        'fn': 'log_audit_event',
        'params': {
          'p_action': 'DELETE_MEMBER',
          'p_details': 'Deleted member m-1',
        },
      });
      final local = await AuditService.getRecentLogs(1);
      expect(local.first['user_id'], 'admin-uuid-1');
    });

    test('does not throw when log_audit_event RPC fails', () async {
      const fakeUser = User(
        id: 'admin-uuid-1',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final fakeClient = _FakeAuditSupabaseClient(
        fakeUser,
        rpcError: const PostgrestException(message: 'RPC failed'),
      );

      await AuditService.log(
        'UPDATE_MEMBER',
        'Updated member m-2',
        client: fakeClient,
      );

      expect(fakeClient.rpcCalls, hasLength(1));
      final local = await AuditService.getRecentLogs(1);
      expect(local.first['action'], 'UPDATE_MEMBER');
    });

    test('getRecentLogs skips malformed JSON entries instead of aborting',
        () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('audit_log', [
        '{"action":"VALID_NEW","details":"newest"}',
        '{corrupted json',
        '"not a map"',
        '{"action":"VALID_OLD","details":"older"}',
      ]);

      final logs = await AuditService.getRecentLogs(2);
      expect(logs, hasLength(2));
      expect(logs[0]['action'], 'VALID_NEW');
      expect(logs[1]['action'], 'VALID_OLD');
    });
  });
}
