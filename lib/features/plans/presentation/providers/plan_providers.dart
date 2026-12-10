import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/gym_plans.dart';
import '../../../../core/supabase/result.dart';
import '../../../../core/supabase/supabase_client_provider.dart';
import '../../data/plan_supabase_repository.dart';

/// Repository provider for membership plan persistence.
final planRepositoryProvider = Provider<PlanSupabaseRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return PlanSupabaseRepository(client);
});

/// Async list of all membership plans (active and archived), ordered by `sort_order`, `label`.
final plansProvider = AsyncNotifierProvider<PlansNotifier, List<GymPlan>>(
  PlansNotifier.new,
);

class PlansNotifier extends AsyncNotifier<List<GymPlan>> {
  PlanSupabaseRepository get _repository => ref.read(planRepositoryProvider);

  @override
  Future<List<GymPlan>> build() async {
    return _fetchAll();
  }

  Future<List<GymPlan>> _fetchAll() async {
    final result = await _repository.fetchAllPlans();
    return result.when(
      success: (data) => data.isEmpty ? List<GymPlan>.from(GymPlans.all) : data,
      failure: (failure) => throw failure,
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetchAll);
  }

  Future<Result<GymPlan>> createPlan(GymPlan plan) async {
    final result = await _repository.createPlan(plan);
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }

  Future<Result<GymPlan>> updatePlan(GymPlan plan) async {
    final result = await _repository.updatePlan(plan);
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }

  Future<Result<GymPlan>> togglePlanActive(GymPlan plan) async {
    final result = await _repository.togglePlanActive(plan);
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }
}

/// Active membership plans with [GymPlans.all] fallback while loading or unseeded.
final activePlansProvider = Provider<List<GymPlan>>((ref) {
  final plansAsync = ref.watch(plansProvider);
  final allPlans = plansAsync.valueOrNull;
  if (allPlans == null || allPlans.isEmpty) {
    return GymPlans.all;
  }
  return allPlans.where((plan) => plan.isActive).toList(growable: false);
});
