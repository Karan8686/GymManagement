import 'package:flutter/foundation.dart';

@immutable
class Member {
  final String id;
  final String name;
  final String contactNumber;
  final double membershipFees;
  final DateTime? joiningDate;
  final DateTime? membershipExpiryDate;
  final DateTime? paymentDate;

  // Store a defensive copy — never expose mutable reference to raw sheet data
  final Map<String, dynamic> data;

  // Precomputed direct image URL
  final String? _cachedImageUrl;

  String? get imageUrl => _cachedImageUrl;

  Member({
    required this.id,
    required this.name,
    required this.contactNumber,
    required this.membershipFees,
    this.joiningDate,
    this.membershipExpiryDate,
    this.paymentDate,
    required Map<String, dynamic> rawData,
  }) : assert(id.isNotEmpty, 'Member id must not be empty'),
       data = Map<String, dynamic>.from(rawData),
       _cachedImageUrl = _preprocessImageUrl(rawData['Image']);

  factory Member.fromModel(dynamic model) {
    return Member(
      id: model.id.toString(),
      name: model.name.toString(),
      contactNumber: model.contactNumber.toString(),
      membershipFees: (model.membershipFees as num).toDouble(),
      joiningDate: model.joiningDate as DateTime?,
      membershipExpiryDate: model.membershipExpiryDate as DateTime?,
      paymentDate: model.paymentDate as DateTime?,
      rawData: Map<String, dynamic>.from(model.rawData as Map? ?? {
        'Sr_No': model.srNo,
        'Name': model.name,
        'Phone_No': model.contactNumber,
        'Start_Date': model.joiningDate != null ? _formatDate(model.joiningDate!) : '',
        'Due_Date': model.membershipExpiryDate != null ? _formatDate(model.membershipExpiryDate!) : '',
        'Payment_Date': model.paymentDate != null ? _formatDate(model.paymentDate!) : '',
        'Image': model.imageUrl,
      }),
    );
  }

  static String? _preprocessImageUrl(dynamic rawValue) {
    final raw = rawValue?.toString().trim();
    if (raw == null || raw.isEmpty) return null;

    final fileId = _extractDriveFileId(raw);
    if (fileId != null) {
      return 'https://lh3.googleusercontent.com/d/$fileId';
    }
    return raw;
  }

  static String? _extractDriveFileId(String url) {
    final patterns = [
      RegExp(r'drive\.google\.com/uc\?.*id=([a-zA-Z0-9_-]+)'),
      RegExp(r'drive\.google\.com/file/d/([a-zA-Z0-9_-]+)'),
      RegExp(r'drive\.google\.com/thumbnail\?.*id=([a-zA-Z0-9_-]+)'),
    ];
    for (final p in patterns) {
      final match = p.firstMatch(url);
      if (match != null) return match.group(1);
    }
    return null;
  }

  factory Member.fromMap(Map<String, dynamic> data, String id) {
    final name = data['Name']?.toString().trim() ?? 'Unknown';
    final phoneNo = data['Phone_No']?.toString().trim() ?? '';
    final joiningDateValue = data['Start_Date'];
    final expiryDateValue = data['Due_Date'];
    final paymentDateValue = data['Payment_Date'];
    final monthsValue = data['Months']?.toString().trim() ?? '0';

    DateTime? joiningDate = parseDate(joiningDateValue);
    DateTime? membershipExpiryDate = parseDate(expiryDateValue);
    DateTime? paymentDate = parseDate(paymentDateValue);

    if (membershipExpiryDate == null && joiningDate != null) {
      final months = int.tryParse(monthsValue) ?? 0;
      if (months > 0) {
        membershipExpiryDate = _addMonths(
          joiningDate,
          months,
        ).subtract(const Duration(days: 1));
      }
    }

    double calcFees = 0.0;
    final feeColumns = [
      'Weight_Month',
      'Weight_Quarterly',
      'Weight_HalfYear',
      'Weight_Yearly',
      'Cardio_Weight_Month',
      'Cardio_Weight_Quarterly',
      'Cardio_Weight_HalfYear',
      'Cardio_Weight_Yearly',
    ];
    for (final col in feeColumns) {
      final raw = data[col]?.toString().trim() ?? '';
      final parsed = double.tryParse(raw) ?? 0.0;
      if (parsed > 0) {
        calcFees = parsed;
        break;
      }
    }

    return Member(
      id: id,
      name: name,
      contactNumber: phoneNo,
      membershipFees: calcFees,
      joiningDate: joiningDate,
      membershipExpiryDate: membershipExpiryDate,
      paymentDate: paymentDate,
      rawData: data,
    );
  }

  static DateTime? parseDate(dynamic dateValue) {
    if (dateValue == null || dateValue.toString().isEmpty) return null;
    final dateStr = dateValue.toString().trim();

    try {
      return DateTime.parse(dateStr);
    } catch (_) {}

    try {
      final normalized = dateStr.replaceAll('/', '-');
      final parts = normalized.split('-');
      if (parts.length == 3) {
        final part1 = int.tryParse(parts[0]) ?? 0;
        final part2 = int.tryParse(parts[1]) ?? 0;
        final part3 = int.tryParse(parts[2]) ?? 0;

        if (part1 >= 1 &&
            part1 <= 31 &&
            part2 >= 1 &&
            part2 <= 12 &&
            part3 >= 1900 &&
            part3 <= 2100) {
          return DateTime(part3, part2, part1);
        }

        if (part1 >= 1 &&
            part1 <= 12 &&
            part2 >= 1 &&
            part2 <= 31 &&
            part3 >= 1900 &&
            part3 <= 2100) {
          return DateTime(part3, part1, part2);
        }

        if (part1 >= 1900 &&
            part1 <= 2100 &&
            part2 >= 1 &&
            part2 <= 12 &&
            part3 >= 1 &&
            part3 <= 31) {
          return DateTime(part1, part2, part3);
        }
      }
    } catch (_) {}

    try {
      final serial = int.parse(dateStr);
      if (serial > 0 && serial < 100000) {
        return DateTime(1899, 12, 30).add(Duration(days: serial));
      }
    } catch (_) {}

    return null;
  }

  static DateTime _addMonths(DateTime date, int months) {
    var year = date.year;
    var month = date.month + months;
    var day = date.day;

    while (month > 12) {
      year += 1;
      month -= 12;
    }
    while (month < 1) {
      year -= 1;
      month += 12;
    }

    final daysInTargetMonth = DateTime(year, month + 1, 0).day;
    if (day > daysInTargetMonth) day = daysInTargetMonth;

    return DateTime(year, month, day);
  }

  Map<String, dynamic> toMap() {
    final map = Map<String, dynamic>.from(data);

    if (joiningDate != null) {
      map['Start_Date'] = _formatDate(joiningDate!);
    }
    if (membershipExpiryDate != null) {
      map['Due_Date'] = _formatDate(membershipExpiryDate!);
    }
    if (paymentDate != null) {
      map['Payment_Date'] = _formatDate(paymentDate!);
    }

    return map;
  }

  static String _formatDate(DateTime d) {
    return '${d.day}-${d.month}-${d.year}';
  }

  Member copyWith({
    String? id,
    String? name,
    String? contactNumber,
    double? membershipFees,
    DateTime? joiningDate,
    DateTime? membershipExpiryDate,
    DateTime? paymentDate,
    bool clearPaymentDate = false,
    Map<String, dynamic>? rawData,
  }) {
    return Member(
      id: id ?? this.id,
      name: name ?? this.name,
      contactNumber: contactNumber ?? this.contactNumber,
      membershipFees: membershipFees ?? this.membershipFees,
      joiningDate: joiningDate ?? this.joiningDate,
      membershipExpiryDate: membershipExpiryDate ?? this.membershipExpiryDate,
      paymentDate: clearPaymentDate ? null : (paymentDate ?? this.paymentDate),
      rawData: rawData ?? this.data,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Member && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Member('
        'id: $id, '
        'name: $name, '
        'contact: $contactNumber, '
        'fees: ₹$membershipFees, '
        'joined: ${joiningDate?.toLocal()}, '
        'payment: ${paymentDate?.toLocal()}, '
        'expires: ${membershipExpiryDate?.toLocal()}'
        ')';
  }
}
