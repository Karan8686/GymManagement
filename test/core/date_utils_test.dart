import 'package:classes/core/utils/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GymDateUtils.parseDate', () {
    test('returns null for null or empty values', () {
      expect(GymDateUtils.parseDate(null), isNull);
      expect(GymDateUtils.parseDate(''), isNull);
      expect(GymDateUtils.parseDate('   '), isNull);
      expect(GymDateUtils.parseDate('not-a-date'), isNull);
    });

    test('returns DateTime instance unchanged', () {
      final dt = DateTime(2026, 3, 15);
      expect(GymDateUtils.parseDate(dt), dt);
    });

    test('parses ISO-8601 date and datetime strings', () {
      expect(GymDateUtils.parseDate('2026-03-05'), DateTime(2026, 3, 5));
      final parsed = GymDateUtils.parseDate('2026-03-05T14:30:00.000Z');
      expect(parsed, DateTime.utc(2026, 3, 5, 14, 30).toLocal());
    });

    test('parses d-M-yyyy and d/M/yyyy formats', () {
      expect(GymDateUtils.parseDate('5-3-2026'), DateTime(2026, 3, 5));
      expect(GymDateUtils.parseDate('25/12/2025'), DateTime(2025, 12, 25));
      expect(GymDateUtils.parseDate('01-01-2026'), DateTime(2026, 1, 1));
    });

    test('parses M-d-yyyy when day exceeds 12', () {
      expect(GymDateUtils.parseDate('3-25-2026'), DateTime(2026, 3, 25));
      expect(GymDateUtils.parseDate('12/31/2025'), DateTime(2025, 12, 31));
    });

    test('parses yyyy-M-d with single-digit month or day', () {
      expect(GymDateUtils.parseDate('2026-3-5'), DateTime(2026, 3, 5));
    });

    test('returns null for invalid calendar dates instead of overflowing', () {
      expect(GymDateUtils.parseDate('31-02-2026'), isNull);
      expect(GymDateUtils.parseDate('31/04/2026'), isNull);
      expect(GymDateUtils.parseDate('29-02-2025'), isNull);
      expect(GymDateUtils.parseDate('29-02-2024'), DateTime(2024, 2, 29));
    });

    test('parses Excel serial numbers (days since 1899-12-30)', () {
      // 1899-12-30 + 45000 days = 2023-03-15
      expect(GymDateUtils.parseDate(45000), DateTime(2023, 3, 15));
      expect(GymDateUtils.parseDate('45000'), DateTime(2023, 3, 15));
      expect(GymDateUtils.parseDate('0'), isNull);
      expect(GymDateUtils.parseDate('100000'), isNull);
    });
  });

  group('GymDateUtils.addMonths', () {
    test('clamps Jan 31 + 1 month to Feb 28 on non-leap year', () {
      expect(
        GymDateUtils.addMonths(DateTime(2025, 1, 31), 1),
        DateTime(2025, 2, 28),
      );
    });

    test('clamps Jan 31 + 1 month to Feb 29 on leap year', () {
      expect(
        GymDateUtils.addMonths(DateTime(2024, 1, 31), 1),
        DateTime(2024, 2, 29),
      );
    });

    test('clamps Mar 31 + 1 month to Apr 30', () {
      expect(
        GymDateUtils.addMonths(DateTime(2025, 3, 31), 1),
        DateTime(2025, 4, 30),
      );
    });

    test('handles year rollover forward and backward', () {
      expect(
        GymDateUtils.addMonths(DateTime(2025, 11, 15), 3),
        DateTime(2026, 2, 15),
      );
      expect(
        GymDateUtils.addMonths(DateTime(2025, 1, 15), 12),
        DateTime(2026, 1, 15),
      );
      expect(
        GymDateUtils.addMonths(DateTime(2025, 2, 15), -2),
        DateTime(2024, 12, 15),
      );
    });
  });

  group('GymDateUtils formatting', () {
    test('formatDisplayDate formats as d-M-yyyy', () {
      expect(
        GymDateUtils.formatDisplayDate(DateTime(2026, 3, 5)),
        '5-3-2026',
      );
    });

    test('formatReadableDate formats as dd MMM yyyy', () {
      expect(
        GymDateUtils.formatReadableDate(DateTime(2026, 3, 5)),
        '05 Mar 2026',
      );
    });
  });
}
