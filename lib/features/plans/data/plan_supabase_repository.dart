import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/gym_plans.dart';
import '../../../core/supabase/result.dart';
import '../../../services/audit_service.dart';
import '../../../utils/logger.dart';

/// Repository for managing admin-configurable membership plans in Supabase.
class PlanSupabaseRepository {
  final SupabaseClient _client;
  static const String _tableName = 'membership_plans';

  PlanSupabaseRepository(this._client);

  /// Fetches all plans ordered by `sort_order` then `label`.
  /// Returns [Result.failure] if the query fails.
  Future<Result<List<GymPlan>>> fetchAllPlans() async {
    try {
      Logger.d('PlanRepo', 'Fetching all plans from $_tableName');
      final response = await _client
          .from(_tableName)
          .select()
          .order('sort_order', ascending: true)
          .order('label', ascending: true);

      final plans = (response as List)
          .map((json) => GymPlan.fromSupabase(Map<String, dynamic>.from(json as Map)))
          .toList(growable: false);

      Logger.i('PlanRepo', 'Fetched ${plans.length} plans from Supabase');
      return Result.success(plans);
    } on PostgrestException catch (e) {
      Logger.e('PlanRepo', 'PostgrestException fetching plans', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('PlanRepo', 'Error fetching plans', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  String? _validatePlan(GymPlan plan) {
    if (plan.key.trim().isEmpty) return 'Plan key cannot be empty';
    if (plan.label.trim().isEmpty) return 'Plan label cannot be empty';
    if (plan.category.trim().isEmpty) return 'Plan category cannot be empty';
    if (plan.fee < 0) return 'Plan fee must be non-negative';
    if (plan.months < 1) return 'Plan duration must be at least 1 month';
    return null;
  }

  /// Creates a new membership plan in Supabase.
  Future<Result<GymPlan>> createPlan(GymPlan plan) async {
    final validationError = _validatePlan(plan);
    if (validationError != null) {
      return Result.failure(Failure(message: validationError));
    }
    try {
      final payload = plan.toSupabase()..remove('id');
      final response = await _client
          .from(_tableName)
          .insert(payload)
          .select()
          .single();

      final created = GymPlan.fromSupabase(Map<String, dynamic>.from(response));
      await AuditService.log('CREATE_PLAN', 'Created plan ${created.key}');
      return Result.success(created);
    } on PostgrestException catch (e) {
      Logger.e('PlanRepo', 'PostgrestException creating plan', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('PlanRepo', 'Unexpected error creating plan', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  /// Updates an existing membership plan in Supabase.
  Future<Result<GymPlan>> updatePlan(GymPlan plan) async {
    final planId = plan.id?.trim();
    if (planId == null || planId.isEmpty) {
      return const Result.failure(
        Failure(message: 'Cannot update plan with empty ID'),
      );
    }
    final validationError = _validatePlan(plan);
    if (validationError != null) {
      return Result.failure(Failure(message: validationError));
    }
    try {
      final payload = plan.toSupabase()
        ..remove('id')
        ..remove('key')
        ..['updated_at'] = DateTime.now().toUtc().toIso8601String();

      final response = await _client
          .from(_tableName)
          .update(payload)
          .eq('id', planId)
          .select()
          .single();

      final updated = GymPlan.fromSupabase(Map<String, dynamic>.from(response));
      await AuditService.log('UPDATE_PLAN', 'Updated plan ${updated.key}');
      return Result.success(updated);
    } on PostgrestException catch (e) {
      Logger.e('PlanRepo', 'PostgrestException updating plan', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('PlanRepo', 'Unexpected error updating plan', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  /// Archives or reactivates a membership plan by toggling `is_active`.
  Future<Result<GymPlan>> togglePlanActive(GymPlan plan) async {
    try {
      final payload = <String, dynamic>{
        'is_active': !plan.isActive,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      final query = _client.from(_tableName).update(payload);
      final response = (plan.id != null && plan.id!.isNotEmpty)
          ? await query.eq('id', plan.id!).select().single()
          : await query.eq('key', plan.key).select().single();

      final updated = GymPlan.fromSupabase(Map<String, dynamic>.from(response));
      await AuditService.log(
        'TOGGLE_PLAN',
        'Set plan ${updated.key} active=${updated.isActive}',
      );
      return Result.success(updated);
    } on PostgrestException catch (e) {
      Logger.e('PlanRepo', 'PostgrestException toggling plan active', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('PlanRepo', 'Unexpected error toggling plan active', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }
}
