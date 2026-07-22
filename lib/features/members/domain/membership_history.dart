import 'package:flutter/foundation.dart';

@immutable
class MembershipHistoryModel {
  final String id;
  final String memberId;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime? paymentDate;
  final double membershipFees;
  final String? planName;
  final String? notes;
  final DateTime? createdAt;

  const MembershipHistoryModel({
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

  factory MembershipHistoryModel.fromSupabase(Map<String, dynamic> json) {
    DateTime? parseDateTime(dynamic value) {
      if (value == null) return null;
      if (value is DateTime) return value;
      return DateTime.tryParse(value.toString());
    }

    final feeRaw = json['membership_fees'];
    final fee = feeRaw != null ? (double.tryParse(feeRaw.toString()) ?? 0.0) : 0.0;

    return MembershipHistoryModel(
      id: json['id']?.toString() ?? '',
      memberId: json['member_id']?.toString() ?? '',
      startDate: parseDateTime(json['start_date']) ?? DateTime.now(),
      endDate: parseDateTime(json['end_date']) ?? DateTime.now(),
      paymentDate: parseDateTime(json['payment_date']),
      membershipFees: fee,
      planName: json['plan_name']?.toString(),
      notes: json['notes']?.toString(),
      createdAt: parseDateTime(json['created_at']),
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
