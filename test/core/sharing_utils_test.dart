import 'package:flutter_test/flutter_test.dart';
import 'package:classes/core/utils/sharing_utils.dart';

void main() {
  group('SharingUtils.normalizePhone', () {
    test('prefixes 10-digit Indian numbers with 91', () {
      expect(SharingUtils.normalizePhone('9876543210'), '919876543210');
      expect(SharingUtils.normalizePhone('98765-43210'), '919876543210');
    });

    test('strips leading 0 from 11-digit numbers before prefixing 91', () {
      expect(SharingUtils.normalizePhone('09876543210'), '919876543210');
    });

    test('preserves numbers already including country code', () {
      expect(SharingUtils.normalizePhone('+91 98765 43210'), '919876543210');
    });

    test('returns null for empty or too-short numbers', () {
      expect(SharingUtils.normalizePhone(''), isNull);
      expect(SharingUtils.normalizePhone('12345'), isNull);
      expect(SharingUtils.normalizePhone('987654321'), isNull);
    });
  });
}
