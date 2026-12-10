import 'dart:async';

import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/plans/data/plan_supabase_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakePlanTransformBuilder extends Fake
    implements PostgrestTransformBuilder<PostgrestList> {
  final PostgrestList _rows;

  _FakePlanTransformBuilder(this._rows);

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
  Future<R> then<R>(
    FutureOr<R> Function(PostgrestList value) onValue, {
    Function? onError,
  }) {
    return Future<PostgrestList>.value(_rows).then(onValue, onError: onError);
  }
}

class _FakePlanFilterBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  final PostgrestList _rows;

  _FakePlanFilterBuilder(this._rows);

  @override
  PostgrestTransformBuilder<PostgrestList> order(
    String column, {
    bool ascending = false,
    bool nullsFirst = false,
    String? referencedTable,
  }) {
    return _FakePlanTransformBuilder(_rows);
  }

  @override
  Future<R> then<R>(
    FutureOr<R> Function(PostgrestList value) onValue, {
    Function? onError,
  }) {
    return Future<PostgrestList>.value(_rows).then(onValue, onError: onError);
  }
}

class _FakePlanQueryBuilder extends Fake implements SupabaseQueryBuilder {
  final PostgrestList _rows;

  _FakePlanQueryBuilder(this._rows);

  @override
  PostgrestFilterBuilder<PostgrestList> select([String columns = '*']) {
    return _FakePlanFilterBuilder(_rows);
  }
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  bool fromCalled = false;
  PostgrestList rows = const [];

  @override
  SupabaseQueryBuilder from(String table) {
    fromCalled = true;
    return _FakePlanQueryBuilder(rows);
  }
}

void main() {
  late _FakeSupabaseClient fakeClient;
  late PlanSupabaseRepository repo;

  setUp(() {
    fakeClient = _FakeSupabaseClient();
    repo = PlanSupabaseRepository(fakeClient);
  });

  group('PlanSupabaseRepository.fetchAllPlans', () {
    test('returns empty list when membership_plans table is empty', () async {
      fakeClient.rows = const [];

      final result = await repo.fetchAllPlans();

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, isEmpty);
      expect(fakeClient.fromCalled, isTrue);
    });

    test('maps rows into GymPlan entities', () async {
      fakeClient.rows = [
        {
          'id': 'p1',
          'key': 'Weight_Month',
          'label': 'Weight Monthly',
          'category': 'Weight',
          'fee': 700,
          'months': 1,
          'is_active': true,
          'sort_order': 1,
        },
      ];

      final result = await repo.fetchAllPlans();

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, hasLength(1));
      expect(result.dataOrNull!.first.fee, 700);
    });
  });

  group('PlanSupabaseRepository validation', () {
    test('createPlan rejects empty key, negative fee, and months < 1',
        () async {
      const invalidKey = GymPlan(
        key: '  ',
        label: 'Monthly',
        category: 'Weight',
        fee: 500,
        months: 1,
      );
      const negativeFee = GymPlan(
        key: 'Test_Plan',
        label: 'Monthly',
        category: 'Weight',
        fee: -10,
        months: 1,
      );
      const zeroMonths = GymPlan(
        key: 'Test_Plan',
        label: 'Monthly',
        category: 'Weight',
        fee: 500,
        months: 0,
      );

      expect((await repo.createPlan(invalidKey)).isFailure, isTrue);
      expect((await repo.createPlan(negativeFee)).isFailure, isTrue);
      expect((await repo.createPlan(zeroMonths)).isFailure, isTrue);
      expect(fakeClient.fromCalled, isFalse);
    });

    test('updatePlan rejects invalid fee or months without calling Supabase',
        () async {
      const invalidPlan = GymPlan(
        id: 'p1',
        key: 'Weight_Month',
        label: 'Weight Monthly',
        category: 'Weight',
        fee: -50,
        months: 1,
      );

      final result = await repo.updatePlan(invalidPlan);

      expect(result.isFailure, isTrue);
      expect(fakeClient.fromCalled, isFalse);
    });
  });
}
