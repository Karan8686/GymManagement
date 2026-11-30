import 'package:classes/core/config/gym_plans.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GymPlans', () {
    test('defines exactly 8 plans with expected keys, fees, and durations', () {
      expect(GymPlans.all, hasLength(8));
      expect(GymPlans.keys, hasLength(8));

      const expected = <String, ({String label, String category, double fee, int months})>{
        'Weight_Month': (
          label: 'Weight Monthly',
          category: 'Weight',
          fee: 600,
          months: 1,
        ),
        'Weight_Quarterly': (
          label: 'Weight Quarterly',
          category: 'Weight',
          fee: 1600,
          months: 3,
        ),
        'Weight_HalfYear': (
          label: 'Weight Half-Yearly',
          category: 'Weight',
          fee: 3200,
          months: 6,
        ),
        'Weight_Yearly': (
          label: 'Weight Yearly',
          category: 'Weight',
          fee: 6500,
          months: 12,
        ),
        'Cardio_Weight_Month': (
          label: 'Cardio + Weight Monthly',
          category: 'Cardio + Weight',
          fee: 800,
          months: 1,
        ),
        'Cardio_Weight_Quarterly': (
          label: 'Cardio + Weight Quarterly',
          category: 'Cardio + Weight',
          fee: 2100,
          months: 3,
        ),
        'Cardio_Weight_HalfYear': (
          label: 'Cardio + Weight Half-Yearly',
          category: 'Cardio + Weight',
          fee: 4400,
          months: 6,
        ),
        'Cardio_Weight_Yearly': (
          label: 'Cardio + Weight Yearly',
          category: 'Cardio + Weight',
          fee: 8600,
          months: 12,
        ),
      };

      expect(GymPlans.keys, expected.keys.toList());

      for (final entry in expected.entries) {
        final plan = GymPlans.byKey(entry.key);
        expect(plan, isNotNull, reason: 'Missing plan for key ${entry.key}');
        expect(plan!.label, entry.value.label);
        expect(plan.category, entry.value.category);
        expect(plan.fee, entry.value.fee);
        expect(plan.months, entry.value.months);
      }
    });

    test('byKey returns null for unknown key', () {
      expect(GymPlans.byKey('NonExistent_Plan'), isNull);
    });

    test('byFee finds matching plan and returns null for custom fee', () {
      expect(GymPlans.byFee(600)?.key, 'Weight_Month');
      expect(GymPlans.byFee(2100)?.key, 'Cardio_Weight_Quarterly');
      expect(GymPlans.byFee(8600)?.key, 'Cardio_Weight_Yearly');
      expect(GymPlans.byFee(999), isNull);
    });

    test('resolvePlanKey prefers positive rawData column over fee', () {
      final rawData = {'Cardio_Weight_HalfYear': '4400'};
      expect(GymPlans.resolvePlanKey(rawData, 600), 'Cardio_Weight_HalfYear');
    });

    test('resolvePlanKey falls back to fee when rawData has no positive values', () {
      final rawData = {'Weight_Month': '0', 'Weight_Yearly': ''};
      expect(GymPlans.resolvePlanKey(rawData, 3200), 'Weight_HalfYear');
      expect(GymPlans.resolvePlanKey(rawData, 999), isNull);
    });

    test('resolvePlanLabel returns plan label, custom fee label, or null', () {
      expect(
        GymPlans.resolvePlanLabel({'Weight_Quarterly': '1600'}, 0),
        'Weight Quarterly',
      );
      expect(GymPlans.resolvePlanLabel({}, 800), 'Cardio + Weight Monthly');
      expect(GymPlans.resolvePlanLabel({}, 1250), 'Custom (₹1250)');
      expect(GymPlans.resolvePlanLabel({}, 0), isNull);
    });
  });
}
