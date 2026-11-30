import 'package:classes/core/config/app_theme.dart';
import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/members/presentation/widgets/plan_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Widget wrapWithApp(Widget child) {
    return ScreenUtilInit(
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
  });
}
