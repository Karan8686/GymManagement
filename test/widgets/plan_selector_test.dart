import 'package:classes/core/config/app_theme.dart';
import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/members/presentation/widgets/plan_selector.dart';
import 'package:classes/features/plans/presentation/providers/plan_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Widget wrapWithApp(Widget child, {List<Override> overrides = const []}) {
    return ProviderScope(
      overrides: overrides,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        builder: (context, _) {
          return MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }

  group('PlanSelector', () {
    testWidgets('renders all 8 plans and highlights selectedPlanKey',
        (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          PlanSelector(
            selectedPlanKey: 'Weight_Quarterly',
            onPlanSelected: (_, _, _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final plan in GymPlans.all) {
        expect(find.text('₹${plan.fee.toInt()}'), findsOneWidget);
      }
      expect(find.text('1 Month'), findsNWidgets(2));
      expect(find.text('3 Months'), findsNWidgets(2));
      expect(find.text('6 Months'), findsNWidgets(2));
      expect(find.text('12 Months'), findsNWidgets(2));
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('invokes onPlanSelected with plan key, fee, and months on tap',
        (tester) async {
      String? pickedKey;
      double? pickedFee;
      int? pickedMonths;

      await tester.pumpWidget(
        wrapWithApp(
          PlanSelector(
            selectedPlanKey: null,
            onPlanSelected: (key, fee, months) {
              pickedKey = key;
              pickedFee = fee;
              pickedMonths = months;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('₹8600'));
      await tester.pump();

      expect(pickedKey, 'Cardio_Weight_Yearly');
      expect(pickedFee, 8600.0);
      expect(pickedMonths, 12);
    });

    testWidgets('renders only active plans from activePlansProvider',
        (tester) async {
      const customPlans = [
        GymPlan(
          id: '1',
          key: 'PT_Monthly',
          label: 'PT Monthly',
          category: 'PT',
          fee: 2500,
          months: 1,
          isActive: true,
        ),
        GymPlan(
          id: '2',
          key: 'Old_Plan',
          label: 'Old Plan',
          category: 'Legacy',
          fee: 999,
          months: 2,
          isActive: false,
        ),
      ];

      await tester.pumpWidget(
        wrapWithApp(
          PlanSelector(
            selectedPlanKey: 'PT_Monthly',
            onPlanSelected: (_, _, _) {},
          ),
          overrides: [
            plansProvider.overrideWith(() => _StubPlansNotifier(customPlans)),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('₹2500'), findsOneWidget);
      expect(find.text('₹999'), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('displays decimal plan fees without integer truncation',
        (tester) async {
      const customPlans = [
        GymPlan(
          id: '1',
          key: 'Promo_Plan',
          label: 'Promo Plan',
          category: 'Weight',
          fee: 599.5,
          months: 1,
          isActive: true,
        ),
      ];

      await tester.pumpWidget(
        wrapWithApp(
          PlanSelector(
            selectedPlanKey: 'Promo_Plan',
            onPlanSelected: (_, _, _) {},
          ),
          overrides: [
            plansProvider.overrideWith(() => _StubPlansNotifier(customPlans)),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('₹599.50'), findsOneWidget);
    });
  });
}

class _StubPlansNotifier extends PlansNotifier {
  final List<GymPlan> _plans;
  _StubPlansNotifier(this._plans);

  @override
  Future<List<GymPlan>> build() async => _plans;
}
