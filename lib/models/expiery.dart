// lib/models/expiry_range.dart

class ExpiryRange {
  const ExpiryRange(this.label, this.minDays, this.maxDays);

  final String label;
  final int minDays;
  final int maxDays;

  @override
  bool operator ==(Object other) =>
      other is ExpiryRange &&
      label == other.label &&
      minDays == other.minDays &&
      maxDays == other.maxDays;

  @override
  int get hashCode => Object.hash(label, minDays, maxDays);

  bool includes(int daysExpired) {
    return daysExpired >= minDays && daysExpired <= maxDays;
  }
}