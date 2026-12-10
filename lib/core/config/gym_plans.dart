import 'package:flutter/foundation.dart';

/// Immutable definition of a gym membership plan.
@immutable
class GymPlan {
  final String? id;
  final String key;
  final String label;
  final String category;
  final double fee;
  final int months;
  final bool isActive;
  final int sortOrder;

  const GymPlan({
    this.id,
    required this.key,
    required this.label,
    required this.category,
    required this.fee,
    required this.months,
    this.isActive = true,
    this.sortOrder = 0,
  });

  factory GymPlan.fromSupabase(Map<String, dynamic> json) {
    final feeRaw = json['fee'];
    final fee = feeRaw is num
        ? feeRaw.toDouble()
        : (double.tryParse(feeRaw?.toString() ?? '') ?? 0.0);
    final monthsRaw = json['months'];
    final months = monthsRaw is int
        ? monthsRaw
        : (int.tryParse(monthsRaw?.toString() ?? '') ?? 1);
    final sortRaw = json['sort_order'];
    final sortOrder = sortRaw is int
        ? sortRaw
        : (int.tryParse(sortRaw?.toString() ?? '') ?? 0);

    return GymPlan(
      id: json['id']?.toString(),
      key: json['key']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      fee: fee,
      months: months < 1 ? 1 : months,
      isActive: json['is_active'] is bool ? json['is_active'] as bool : true,
      sortOrder: sortOrder,
    );
  }

  Map<String, dynamic> toSupabase() {
    return {
      if (id != null && id!.isNotEmpty) 'id': id,
      'key': key,
      'label': label,
      'category': category,
      'fee': fee,
      'months': months,
      'is_active': isActive,
      'sort_order': sortOrder,
    };
  }

  GymPlan copyWith({
    String? id,
    String? key,
    String? label,
    String? category,
    double? fee,
    int? months,
    bool? isActive,
    int? sortOrder,
  }) {
    return GymPlan(
      id: id ?? this.id,
      key: key ?? this.key,
      label: label ?? this.label,
      category: category ?? this.category,
      fee: fee ?? this.fee,
      months: months ?? this.months,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }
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

  static GymPlan? byId(String? id, {List<GymPlan>? plans}) {
    final trimmed = id?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final source = plans ?? all;
    for (final plan in source) {
      if (plan.id == trimmed) return plan;
    }
    return null;
  }

  static GymPlan? byKey(String key, {List<GymPlan>? plans}) {
    final source = plans ?? all;
    for (final plan in source) {
      if (plan.key == key) return plan;
    }
    return null;
  }

  static GymPlan? byFee(double fee, {List<GymPlan>? plans}) {
    if (fee <= 0) return null;
    final source = plans ?? all;
    for (final plan in source) {
      if (plan.fee == fee) return plan;
    }
    return null;
  }

  /// Resolves the active plan key from [planId], rawData columns, or fee matching.
  static String? resolvePlanKey(
    Map<String, dynamic> rawData,
    double membershipFees, {
    List<GymPlan>? plans,
    String? planId,
  }) {
    final source = plans ?? all;
    final matchedById = byId(planId, plans: source);
    if (matchedById != null) return matchedById.key;

    for (final plan in source) {
      final raw = rawData[plan.key]?.toString().trim() ?? '';
      if (raw.isEmpty) continue;
      final parsed = double.tryParse(raw);
      if (parsed == null) continue;
      if (parsed > 0 || (plan.fee == 0 && parsed == 0)) {
        return plan.key;
      }
    }
    if (membershipFees <= 0) return null;
    return byFee(membershipFees, plans: source)?.key;
  }

  /// Resolves the human-readable plan label from [planId], rawData, or fee.
  static String? resolvePlanLabel(
    Map<String, dynamic> rawData,
    double membershipFees, {
    List<GymPlan>? plans,
    String? planId,
  }) {
    final source = plans ?? all;
    final matchedById = byId(planId, plans: source);
    if (matchedById != null) return matchedById.label;

    final key = resolvePlanKey(
      rawData,
      membershipFees,
      plans: source,
      planId: planId,
    );
    if (key != null) return byKey(key, plans: source)?.label;
    if (membershipFees > 0) {
      final formatted = membershipFees == membershipFees.roundToDouble()
          ? membershipFees.toInt().toString()
          : membershipFees.toString();
      return 'Custom (₹$formatted)';
    }
    return null;
  }
}
