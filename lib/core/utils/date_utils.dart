import 'package:intl/intl.dart';

/// Unified date parsing, arithmetic, and formatting utilities.
abstract final class GymDateUtils {
  static final DateFormat _displayFormatter = DateFormat('d-M-yyyy');
  static final DateFormat _shortMonthFormatter = DateFormat('dd MMM yyyy');

  /// Parses dates from ISO-8601 strings, `d-M-yyyy` / `d/M/yyyy`, `yyyy-MM-dd`,
  /// `M-d-yyyy`, or Excel serial numbers.
  ///
  /// When [preferDayFirst] is `true` (default), ambiguous `a-b-yyyy` values
  /// are parsed as `d-M-yyyy` before falling back to `M-d-yyyy`.
  static DateTime? parseDate(
    dynamic dateValue, {
    bool preferDayFirst = true,
  }) {
    if (dateValue == null) return null;
    if (dateValue is DateTime) {
      return dateValue.isUtc ? dateValue.toLocal() : dateValue;
    }

    final dateStr = dateValue.toString().trim();
    if (dateStr.isEmpty) return null;

    // 1. ISO-8601
    final isoParsed = DateTime.tryParse(dateStr);
    if (isoParsed != null) {
      return isoParsed.isUtc ? isoParsed.toLocal() : isoParsed;
    }

    // 2. Delimited formats (d-M-yyyy, M-d-yyyy, yyyy-M-d, with '-' or '/')
    final normalized = dateStr.replaceAll('/', '-');
    final parts = normalized.split('-');
    if (parts.length == 3) {
      final part1 = int.tryParse(parts[0]) ?? 0;
      final part2 = int.tryParse(parts[1]) ?? 0;
      final part3 = int.tryParse(parts[2]) ?? 0;

      DateTime? tryDmy() {
        if (part1 >= 1 &&
            part1 <= 31 &&
            part2 >= 1 &&
            part2 <= 12 &&
            part3 >= 1900 &&
            part3 <= 2100) {
          return _validDate(part3, part2, part1);
        }
        return null;
      }

      DateTime? tryMdy() {
        if (part1 >= 1 &&
            part1 <= 12 &&
            part2 >= 1 &&
            part2 <= 31 &&
            part3 >= 1900 &&
            part3 <= 2100) {
          return _validDate(part3, part1, part2);
        }
        return null;
      }

      if (preferDayFirst) {
        final dmy = tryDmy();
        if (dmy != null) return dmy;
        final mdy = tryMdy();
        if (mdy != null) return mdy;
      } else {
        final mdy = tryMdy();
        if (mdy != null) return mdy;
        final dmy = tryDmy();
        if (dmy != null) return dmy;
      }

      // yyyy-M-d
      if (part1 >= 1900 &&
          part1 <= 2100 &&
          part2 >= 1 &&
          part2 <= 12 &&
          part3 >= 1 &&
          part3 <= 31) {
        return _validDate(part1, part2, part3);
      }
    }

    // 3. Excel serial number (days since 1899-12-30)
    final serial = int.tryParse(dateStr);
    if (serial != null && serial > 0 && serial < 100000) {
      return DateTime(1899, 12, 30).add(Duration(days: serial));
    }

    return null;
  }

  static DateTime? _validDate(int year, int month, int day) {
    final dt = DateTime(year, month, day);
    if (dt.year == year && dt.month == month && dt.day == day) {
      return dt;
    }
    return null;
  }

  /// Adds [months] to [date], clamping the day to the last day of the target month.
  static DateTime addMonths(DateTime date, int months) {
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
    if (day > daysInTargetMonth) {
      day = daysInTargetMonth;
    }

    return DateTime(year, month, day);
  }

  /// Formats [date] as `d-M-yyyy` (e.g. `5-3-2026`).
  static String formatDisplayDate(DateTime date) {
    return _displayFormatter.format(date);
  }

  /// Formats [date] as `dd MMM yyyy` (e.g. `05 Mar 2026`).
  static String formatReadableDate(DateTime date) {
    return _shortMonthFormatter.format(date);
  }
}
