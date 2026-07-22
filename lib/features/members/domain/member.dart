import 'package:flutter/foundation.dart';

@immutable
class MemberModel {
  final String id;
  final String srNo;
  final String name;
  final String contactNumber;
  final double membershipFees;
  final DateTime? admissionDate;
  final DateTime? joiningDate;
  final DateTime? membershipExpiryDate;
  final DateTime? paymentDate;
  final String? imageUrl;
  final Map<String, dynamic> rawData;

  const MemberModel({
    required this.id,
    required this.srNo,
    required this.name,
    required this.contactNumber,
    required this.membershipFees,
    this.admissionDate,
    this.joiningDate,
    this.membershipExpiryDate,
    this.paymentDate,
    this.imageUrl,
    this.rawData = const {},
  });

  factory MemberModel.fromSupabase(Map<String, dynamic> json) {
    DateTime? parseDateTime(dynamic value) {
      if (value == null) return null;
      if (value is DateTime) return value;
      return DateTime.tryParse(value.toString());
    }

    final feeRaw = json['membership_fees'];
    final fee = feeRaw != null ? (double.tryParse(feeRaw.toString()) ?? 0.0) : 0.0;

    final rawDataMap = json['raw_data'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(json['raw_data'] as Map)
        : <String, dynamic>{};

    return MemberModel(
      id: json['id']?.toString() ?? '',
      srNo: json['sr_no']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unknown',
      contactNumber: json['phone_no']?.toString() ?? '',
      membershipFees: fee,
      admissionDate: parseDateTime(json['admission_date'] ?? json['joining_date']),
      joiningDate: parseDateTime(json['start_date']),
      membershipExpiryDate: parseDateTime(json['end_date'] ?? json['due_date']),
      paymentDate: parseDateTime(json['payment_date']),
      imageUrl: json['image_url']?.toString(),
      rawData: rawDataMap,
    );
  }

  Map<String, dynamic> toSupabase() {
    return {
      if (id.isNotEmpty) 'id': id,
      'sr_no': srNo,
      'name': name,
      'phone_no': contactNumber,
      'membership_fees': membershipFees,
      'admission_date': admissionDate?.toIso8601String(),
      'start_date': joiningDate?.toIso8601String(),
      'end_date': membershipExpiryDate?.toIso8601String(),
      'due_date': membershipExpiryDate?.toIso8601String(),
      'payment_date': paymentDate?.toIso8601String(),
      'image_url': imageUrl,
      'raw_data': rawData,
    };
  }

  MemberModel copyWith({
    String? id,
    String? srNo,
    String? name,
    String? contactNumber,
    double? membershipFees,
    DateTime? admissionDate,
    DateTime? joiningDate,
    DateTime? membershipExpiryDate,
    DateTime? paymentDate,
    String? imageUrl,
    Map<String, dynamic>? rawData,
  }) {
    return MemberModel(
      id: id ?? this.id,
      srNo: srNo ?? this.srNo,
      name: name ?? this.name,
      contactNumber: contactNumber ?? this.contactNumber,
      membershipFees: membershipFees ?? this.membershipFees,
      admissionDate: admissionDate ?? this.admissionDate,
      joiningDate: joiningDate ?? this.joiningDate,
      membershipExpiryDate: membershipExpiryDate ?? this.membershipExpiryDate,
      paymentDate: paymentDate ?? this.paymentDate,
      imageUrl: imageUrl ?? this.imageUrl,
      rawData: rawData ?? this.rawData,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MemberModel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
