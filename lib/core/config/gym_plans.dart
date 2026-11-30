import 'package:flutter/foundation.dart';

/// Immutable definition of a gym membership plan.
@immutable
class GymPlan {
  final String key;
  final String label;
  final String category;
  final double fee;
  final int months;

  const GymPlan({
    required this.key,
    required this.label,
    required this.category,
    required this.fee,
    required this.months,
  });
}

/// Single source of truth for all 8 Lions Gym membership plans.
abstract final class GymPlans {
  static const List<GymPlan> all = [
    GymPlan(
      key: 'Weight_Month',
      label: 'Weight Monthly',
      category: 'Weight',
      fee: 600,
      months: 1,
    ),
    GymPlan(
      key: 'Weight_Quarterly',
      label: 'Weight Quarterly',
      category: 'Weight',
      fee: 1600,
      months: 3,
    ),
    GymPlan(
      key: 'Weight_HalfYear',
      label: 'Weight Half-Yearly',
      category: 'Weight',
      fee: 3200,
      months: 6,
    ),
    GymPlan(
      key: 'Weight_Yearly',
      label: 'Weight Yearly',
      category: 'Weight',
      fee: 6500,
      months: 12,
    ),
    GymPlan(
      key: 'Cardio_Weight_Month',
      label: 'Cardio + Weight Monthly',
      category: 'Cardio + Weight',
      fee: 800,
      months: 1,
    ),
    GymPlan(
      key: 'Cardio_Weight_Quarterly',
      label: 'Cardio + Weight Quarterly',
      category: 'Cardio + Weight',
      fee: 2100,
      months: 3,
    ),
    GymPlan(
      key: 'Cardio_Weight_HalfYear',
      label: 'Cardio + Weight Half-Yearly',
      category: 'Cardio + Weight',
      fee: 4400,
      months: 6,
    ),
    GymPlan(
      key: 'Cardio_Weight_Yearly',
      label: 'Cardio + Weight Yearly',
      category: 'Cardio + Weight',
      fee: 8600,
      months: 12,
    ),
  ];

  static final List<String> keys = all.map((p) => p.key).toList(growable: false);

  static GymPlan? byKey(String key) {
    for (final plan in all) {
      if (plan.key == key) return plan;
    }
    return null;
  }

  static GymPlan? byFee(double fee) {
    for (final plan in all) {
      if (plan.fee == fee) return plan;
    }
    return null;
  }

  /// Resolves the active plan key from rawData columns or falls back to fee matching.
  static String? resolvePlanKey(
    Map<String, dynamic> rawData,
    double membershipFees,
  ) {
    for (final plan in all) {
      final raw = rawData[plan.key]?.toString().trim() ?? '';
      final parsed = double.tryParse(raw) ?? 0.0;
      if (parsed > 0) return plan.key;
    }
    return byFee(membershipFees)?.key;
  }

  /// Resolves the human-readable plan label from rawData or fee.
  static String? resolvePlanLabel(
    Map<String, dynamic> rawData,
    double membershipFees,
  ) {
    final key = resolvePlanKey(rawData, membershipFees);
    if (key != null) return byKey(key)?.label;
    if (membershipFees > 0) return 'Custom (₹${membershipFees.toInt()})';
    return null;
  }
}
