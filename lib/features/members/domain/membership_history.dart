import 'package:flutter/foundation.dart';
import '../../../core/utils/date_utils.dart';

/// Immutable record of a single membership period or renewal for a [Member].
@immutable
class MembershipHistory {
  final String id;
  final String memberId;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime? paymentDate;
  final double membershipFees;
  final String? planName;
  final String? notes;
  final DateTime? createdAt;

  const MembershipHistory({
    required this.id,
    required this.memberId,
    required this.startDate,
    required this.endDate,
    this.paymentDate,
    required this.membershipFees,
    this.planName,
    this.notes,
    this.createdAt,
  });

  factory MembershipHistory.fromSupabase(Map<String, dynamic> json) {
    final feeRaw = json['membership_fees'];
    final fee =
        feeRaw != null ? (double.tryParse(feeRaw.toString()) ?? 0.0) : 0.0;

    return MembershipHistory(
      id: json['id']?.toString() ?? '',
      memberId: json['member_id']?.toString() ?? '',
      startDate: GymDateUtils.parseDate(json['start_date']) ?? DateTime.now(),
      endDate: GymDateUtils.parseDate(json['end_date']) ?? DateTime.now(),
      paymentDate: GymDateUtils.parseDate(json['payment_date']),
      membershipFees: fee,
      planName: json['plan_name']?.toString(),
      notes: json['notes']?.toString(),
      createdAt: GymDateUtils.parseDate(json['created_at']),
    );
  }

  Map<String, dynamic> toSupabase() {
    return {
      if (id.isNotEmpty) 'id': id,
      'member_id': memberId,
      'start_date': startDate.toIso8601String(),
      'end_date': endDate.toIso8601String(),
      'payment_date': paymentDate?.toIso8601String(),
      'membership_fees': membershipFees,
      if (planName != null) 'plan_name': planName,
      if (notes != null) 'notes': notes,
    };
  }
}
