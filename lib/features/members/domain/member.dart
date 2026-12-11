import 'package:flutter/foundation.dart';
import '../../../core/config/gym_plans.dart';
import '../../../core/utils/date_utils.dart';

/// Lifecycle status of a gym member based on their membership expiry date.
enum MemberStatus {
  active,
  expiringSoon,
  expired,
  inactive,
}

/// Unified, immutable domain entity representing a gym member.
@immutable
class Member {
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
  final String? planId;
  final Map<String, dynamic> rawData;

  const Member({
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
    this.planId,
    this.rawData = const {},
  });

  /// Days remaining until [membershipExpiryDate] relative to [now]
  /// (negative when expired, null if unset).
  int? daysUntilExpiryAt(DateTime now) {
    final expiry = membershipExpiryDate;
    if (expiry == null) return null;
    final localExpiry = expiry.toLocal();
    final today = DateTime.utc(now.year, now.month, now.day);
    final expiryDay =
        DateTime.utc(localExpiry.year, localExpiry.month, localExpiry.day);
    return expiryDay.difference(today).inDays;
  }

  /// Days remaining until [membershipExpiryDate] (negative when expired, null if unset).
  int? get daysUntilExpiry => daysUntilExpiryAt(DateTime.now());

  /// Number of days since [membershipExpiryDate] passed relative to [now]
  /// (0 if active or unset).
  int daysExpiredAt(DateTime now) {
    final until = daysUntilExpiryAt(now);
    if (until == null || until >= 0) return 0;
    return -until;
  }

  /// Number of days since [membershipExpiryDate] passed (0 if active or unset).
  int get daysExpired => daysExpiredAt(DateTime.now());

  /// Current membership status derived from [daysUntilExpiry].
  MemberStatus get status {
    final until = daysUntilExpiry;
    if (until == null) return MemberStatus.expired;
    if (until <= -90) return MemberStatus.inactive;
    if (until < 0) return MemberStatus.expired;
    if (until <= 7) return MemberStatus.expiringSoon;
    return MemberStatus.active;
  }

  /// Human-readable name of the active membership plan.
  String? get activePlanName =>
      GymPlans.resolvePlanLabel(rawData, membershipFees, planId: planId);

  /// Human-readable name of the active membership plan resolved against [plans].
  String? activePlanNameFor(List<GymPlan> plans) => GymPlans.resolvePlanLabel(
        rawData,
        membershipFees,
        plans: plans,
        planId: planId,
      );

  factory Member.fromSupabase(Map<String, dynamic> json) {
    final feeRaw = json['membership_fees'];
    final fee =
        feeRaw != null ? (double.tryParse(feeRaw.toString()) ?? 0.0) : 0.0;

    final rawDataMap = json['raw_data'] is Map
        ? Map<String, dynamic>.from(json['raw_data'] as Map)
        : <String, dynamic>{};

    final imageUrlCol = json['image_url']?.toString().trim();
    final rawImage = (imageUrlCol != null && imageUrlCol.isNotEmpty)
        ? imageUrlCol
        : rawDataMap['Image']?.toString();

    return Member(
      id: json['id']?.toString() ?? '',
      srNo: json['sr_no']?.toString() ?? '',
      name: json['name']?.toString().trim() ?? 'Unknown',
      contactNumber: json['phone_no']?.toString().trim() ?? '',
      membershipFees: fee,
      admissionDate: GymDateUtils.parseDate(
        json['admission_date'] ?? json['joining_date'] ?? json['start_date'],
      ),
      joiningDate: GymDateUtils.parseDate(
        json['start_date'] ?? json['joining_date'],
      ),
      membershipExpiryDate: GymDateUtils.parseDate(
        json['end_date'] ?? json['due_date'],
      ),
      paymentDate: GymDateUtils.parseDate(json['payment_date']),
      imageUrl: _normalizeImageUrl(rawImage),
      planId: json['plan_id']?.toString(),
      rawData: Map<String, dynamic>.unmodifiable(rawDataMap),
    );
  }

  Map<String, dynamic> toSupabase() {
    return {
      if (id.isNotEmpty) 'id': id,
      'sr_no': srNo.trim().isEmpty ? null : srNo.trim(),
      'name': name,
      'phone_no': contactNumber,
      'membership_fees': membershipFees,
      'start_date':
          joiningDate?.toIso8601String() ?? admissionDate?.toIso8601String(),
      'due_date': membershipExpiryDate?.toIso8601String(),
      'payment_date': paymentDate?.toIso8601String(),
      'image_url': imageUrl,
      if (planId != null && planId!.isNotEmpty) 'plan_id': planId,
      'raw_data': rawData,
    };
  }

  Member copyWith({
    String? id,
    String? srNo,
    String? name,
    String? contactNumber,
    double? membershipFees,
    DateTime? admissionDate,
    DateTime? joiningDate,
    DateTime? membershipExpiryDate,
    DateTime? paymentDate,
    bool clearPaymentDate = false,
    String? imageUrl,
    bool clearImageUrl = false,
    String? planId,
    bool clearPlanId = false,
    Map<String, dynamic>? rawData,
  }) {
    return Member(
      id: id ?? this.id,
      srNo: srNo ?? this.srNo,
      name: name ?? this.name,
      contactNumber: contactNumber ?? this.contactNumber,
      membershipFees: membershipFees ?? this.membershipFees,
      admissionDate: admissionDate ?? this.admissionDate,
      joiningDate: joiningDate ?? this.joiningDate,
      membershipExpiryDate: membershipExpiryDate ?? this.membershipExpiryDate,
      paymentDate: clearPaymentDate ? null : (paymentDate ?? this.paymentDate),
      imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
      planId: clearPlanId ? null : (planId ?? this.planId),
      rawData: rawData != null
          ? Map<String, dynamic>.unmodifiable(rawData)
          : this.rawData,
    );
  }

  static String? _normalizeImageUrl(String? rawValue) {
    final raw = rawValue?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Member &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          srNo == other.srNo &&
          name == other.name &&
          contactNumber == other.contactNumber &&
          membershipFees == other.membershipFees &&
          admissionDate == other.admissionDate &&
          joiningDate == other.joiningDate &&
          membershipExpiryDate == other.membershipExpiryDate &&
          paymentDate == other.paymentDate &&
          imageUrl == other.imageUrl &&
          planId == other.planId &&
          mapEquals(rawData, other.rawData);

  @override
  int get hashCode => Object.hash(
        id,
        srNo,
        name,
        contactNumber,
        membershipFees,
        admissionDate,
        joiningDate,
        membershipExpiryDate,
        paymentDate,
        imageUrl,
        planId,
        Object.hashAllUnordered(
          rawData.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  @override
  String toString() {
    return 'Member(id: $id, srNo: $srNo, name: $name, '
        'contact: $contactNumber, fees: ₹$membershipFees, '
        'status: $status)';
  }
}
