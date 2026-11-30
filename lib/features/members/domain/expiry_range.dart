import 'package:flutter/foundation.dart';

/// Filter range for expired members based on days since expiry.
@immutable
class ExpiryRange {
  const ExpiryRange(this.label, this.minDays, this.maxDays);

  final String label;
  final int minDays;
  final int maxDays;

  bool includes(int daysExpired) {
    return daysExpired >= minDays && daysExpired <= maxDays;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExpiryRange &&
          runtimeType == other.runtimeType &&
          label == other.label &&
          minDays == other.minDays &&
          maxDays == other.maxDays;

  @override
  int get hashCode => Object.hash(label, minDays, maxDays);
}
