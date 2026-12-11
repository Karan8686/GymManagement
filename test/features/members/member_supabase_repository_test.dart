import 'dart:async';

import 'package:classes/features/members/data/member_supabase_repository.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _RecordedUpsert {
  final List<Map<String, dynamic>> rows;
  final String? onConflict;

  _RecordedUpsert(this.rows, this.onConflict);
}

class _FakePostgrestTransformBuilder extends Fake
    implements PostgrestTransformBuilder<PostgrestList> {
  final PostgrestList _result;

  _FakePostgrestTransformBuilder(this._result);

  @override
  PostgrestTransformBuilder<PostgrestList> order(
    String column, {
    bool ascending = false,
    bool nullsFirst = false,
    String? referencedTable,
  }) {
    return this;
  }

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
    return Future<PostgrestList>.value(_result).then(onValue, onError: onError);
  }
}

class _FakePostgrestFilterBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  final PostgrestList _result;
  final void Function(String filters)? onOr;

  _FakePostgrestFilterBuilder(this._result, {this.onOr});

  @override
  PostgrestFilterBuilder<PostgrestList> or(
    String filters, {
    String? referencedTable,
  }) {
    onOr?.call(filters);
    return this;
  }

  @override
  PostgrestFilterBuilder<PostgrestList> eq(String column, Object value) {
    return this;
  }

  @override
  PostgrestTransformBuilder<PostgrestMap> single() {
    return _FakeSingleTransformBuilder(
      _result.isNotEmpty ? _result.first : <String, dynamic>{},
    );
  }

  @override
  PostgrestTransformBuilder<PostgrestList> order(
    String column, {
    bool ascending = false,
    bool nullsFirst = false,
    String? referencedTable,
  }) {
    return _FakePostgrestTransformBuilder(_result);
  }

  @override
  Future<R> then<R>(
    FutureOr<R> Function(PostgrestList value) onValue, {
    Function? onError,
  }) {
    return Future<PostgrestList>.value(_result).then(onValue, onError: onError);
  }
}

class _FakeSingleTransformBuilder extends Fake
    implements PostgrestTransformBuilder<PostgrestMap> {
  final PostgrestMap _row;
  _FakeSingleTransformBuilder(this._row);

  @override
  Future<R> then<R>(
    FutureOr<R> Function(PostgrestMap value) onValue, {
    Function? onError,
  }) {
    return Future<PostgrestMap>.value(_row).then(onValue, onError: onError);
  }
}

class _FakeSupabaseQueryBuilder extends Fake implements SupabaseQueryBuilder {
  final _FakeSupabaseClient _client;

  _FakeSupabaseQueryBuilder(this._client);

  @override
  PostgrestFilterBuilder<PostgrestList> select([String columns = '*']) {
    _client.selectCalled = true;
    _client.selectedColumns.add(columns);
    return _FakePostgrestFilterBuilder(
      _client.selectResult,
      onOr: (filters) => _client.orFilters.add(filters),
    );
  }

  @override
  PostgrestFilterBuilder<dynamic> upsert(
    Object values, {
    String? onConflict,
    bool ignoreDuplicates = false,
    bool defaultToNull = true,
  }) {
    final rows = (values as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    _client.upsertCalls.add(_RecordedUpsert(rows, onConflict));
    return _FakePostgrestFilterBuilder(const []);
  }

  @override
  PostgrestFilterBuilder<dynamic> insert(
    Object values, {
    bool defaultToNull = true,
  }) {
    final rows = (values as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    _client.insertCalls.add(rows);
    return _FakePostgrestFilterBuilder(const []);
  }
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  bool fromCalled = false;
  bool selectCalled = false;
  bool throwPgrst202OnRpc = false;
  final List<String> orFilters = [];
  final List<String> selectedColumns = [];
  final List<String> rpcNames = [];
  final List<Map<String, dynamic>> rpcParams = [];
  final List<_RecordedUpsert> upsertCalls = [];
  final List<List<Map<String, dynamic>>> insertCalls = [];
  PostgrestList selectResult = const [];

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get = false,
  }) {
    rpcNames.add(fn);
    if (params != null) rpcParams.add(params);
    if (throwPgrst202OnRpc) {
      throw const PostgrestException(message: 'RPC not found', code: 'PGRST202');
    }
    return _FakePostgrestFilterBuilderGeneric<T>();
  }

  @override
  SupabaseQueryBuilder from(String table) {
    fromCalled = true;
    return _FakeSupabaseQueryBuilder(this);
  }
}

class _FakePostgrestFilterBuilderGeneric<T> extends Fake
    implements PostgrestFilterBuilder<T> {
  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    return Future<T>.value(null as T).then(onValue, onError: onError);
  }
}

Member _makeMember({
  String id = '',
  String srNo = '1',
  String name = 'Test Member',
  String phone = '9999999999',
}) {
  return Member(
    id: id,
    srNo: srNo,
    name: name,
    contactNumber: phone,
    membershipFees: 500,
  );
}

void main() {
  late _FakeSupabaseClient fakeClient;
  late MemberSupabaseRepository repo;

  setUp(() {
    fakeClient = _FakeSupabaseClient();
    repo = MemberSupabaseRepository(fakeClient);
  });

  group('MemberSupabaseRepository.fetchAllMembers & fetchMemberById', () {
    test('fetchAllMembers excludes raw_data and fetchMemberById selects all columns',
        () async {
      fakeClient.selectResult = [
        {
          'id': 'm1',
          'sr_no': '1',
          'name': 'Slim User',
          'phone_no': '919876543210',
          'membership_fees': 600,
          'plan_id': 'plan-1',
          'raw_data': {'Months': '1'},
        },
      ];

      final listResult = await repo.fetchAllMembers();
      expect(listResult.isSuccess, isTrue);
      expect(fakeClient.selectedColumns.first, isNot(contains('raw_data')));
      expect(fakeClient.selectedColumns.first, contains('plan_id'));

      final detailResult = await repo.fetchMemberById('m1');
      expect(detailResult.isSuccess, isTrue);
      expect(fakeClient.selectedColumns.last, '*');
      expect(detailResult.dataOrNull?.rawData['Months'], '1');
    });
  });

  group('MemberSupabaseRepository.updateMember', () {
    test('returns failure when member id is empty without calling Supabase',
        () async {
      final result = await repo.updateMember(_makeMember(id: ''));

      expect(result.isFailure, isTrue);
      expect(
        result.failureOrNull?.message,
        'Cannot update member with empty ID',
      );
      expect(fakeClient.fromCalled, isFalse);
    });
  });

  group('MemberSupabaseRepository.bulkUpsertMembers', () {
    test('returns success immediately for empty list without calling Supabase',
        () async {
      final result = await repo.bulkUpsertMembers(const []);

      expect(result.isSuccess, isTrue);
      expect(fakeClient.fromCalled, isFalse);
    });

    test('calls bulk_upsert_members RPC with deduplicated sr_no and null empty sr_no',
        () async {
      final members = <Member>[
        _makeMember(srNo: '1', name: 'Member 1'),
        _makeMember(srNo: ' 1 ', name: 'Member 1 Updated'),
        _makeMember(srNo: '', name: 'No SrNo'),
      ];

      final result = await repo.bulkUpsertMembers(members);

      expect(result.isSuccess, isTrue);
      expect(fakeClient.rpcNames, ['bulk_upsert_members']);
      final pMembers =
          fakeClient.rpcParams.first['p_members'] as List<Map<String, dynamic>>;
      expect(pMembers, hasLength(2));
      expect(pMembers[0]['name'], 'Member 1 Updated');
      expect(pMembers[1]['sr_no'], isNull);
    });

    test(
        'deduplicates sr_no globally across batches and inserts empty sr_no separately on PGRST202 fallback',
        () async {
      fakeClient.throwPgrst202OnRpc = true;
      final members = <Member>[
        for (var i = 1; i <= 150; i++)
          _makeMember(srNo: '$i', name: 'Member $i'),
        // Duplicate of sr_no '1' beyond the 100-row batch boundary
        _makeMember(srNo: ' 1 ', name: 'Member 1 Updated'),
        // Empty and whitespace-only sr_no should go to insert()
        _makeMember(srNo: '', name: 'No SrNo 1'),
        _makeMember(srNo: '   ', name: 'No SrNo 2'),
      ];

      final result = await repo.bulkUpsertMembers(members);

      expect(result.isSuccess, isTrue);
      expect(fakeClient.upsertCalls, hasLength(2));
      expect(fakeClient.upsertCalls[0].rows, hasLength(100));
      expect(fakeClient.upsertCalls[1].rows, hasLength(50));
      expect(fakeClient.upsertCalls[0].onConflict, 'sr_no');
      expect(fakeClient.upsertCalls[1].onConflict, 'sr_no');

      final allUpserted = [
        ...fakeClient.upsertCalls[0].rows,
        ...fakeClient.upsertCalls[1].rows,
      ];
      final srOneRows = allUpserted.where((r) => r['sr_no'].toString().trim() == '1').toList();
      expect(srOneRows, hasLength(1));
      expect(srOneRows.first['name'], 'Member 1 Updated');

      expect(fakeClient.insertCalls, hasLength(1));
      expect(fakeClient.insertCalls[0], hasLength(2));
      expect(fakeClient.insertCalls[0][0].containsKey('id'), isFalse);
      expect(fakeClient.insertCalls[0][1].containsKey('id'), isFalse);
    });
  });
}
