import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/plans/presentation/providers/plan_providers.dart';

void main() {
  group('activePlansProvider', () {
    test('returns empty list when all DB plans are archived', () async {
      final archivedPlans = [
        const GymPlan(
          id: 'p1',
          key: 'Custom_1',
          label: 'Custom 1',
          category: 'Weight',
          fee: 500,
          months: 1,
          isActive: false,
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          plansProvider.overrideWith(() => _StubPlansNotifier(archivedPlans)),
        ],
      );
      addTearDown(container.dispose);

      await container.read(plansProvider.future);
      final active = container.read(activePlansProvider);

      expect(active, isEmpty);
    });

    test('filters to only active plans when mix of active and archived', () async {
      final mixedPlans = [
        const GymPlan(
          id: 'p1',
          key: 'Active_1',
          label: 'Active 1',
          category: 'Weight',
          fee: 700,
          months: 1,
          isActive: true,
        ),
        const GymPlan(
          id: 'p2',
          key: 'Archived_1',
          label: 'Archived 1',
          category: 'Weight',
          fee: 500,
          months: 1,
          isActive: false,
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          plansProvider.overrideWith(() => _StubPlansNotifier(mixedPlans)),
        ],
      );
      addTearDown(container.dispose);

      await container.read(plansProvider.future);
      final active = container.read(activePlansProvider);

      expect(active, hasLength(1));
      expect(active.first.key, 'Active_1');
    });
  });
}

class _StubPlansNotifier extends PlansNotifier {
  final List<GymPlan> _plans;
  _StubPlansNotifier(this._plans);

  @override
  Future<List<GymPlan>> build() async => _plans;
}
