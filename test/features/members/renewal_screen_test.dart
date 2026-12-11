import 'dart:async';

import 'package:classes/core/config/app_motion.dart';
import 'package:classes/core/config/app_theme.dart';
import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/presentation/screens/renewal_screen.dart';
import 'package:classes/features/plans/presentation/providers/plan_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

class _LoadingPlansNotifier extends PlansNotifier {
  final Completer<List<GymPlan>> _completer = Completer<List<GymPlan>>();

  @override
  Future<List<GymPlan>> build() => _completer.future;
}

Widget _wrapWithApp(Widget child, {List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: overrides,
    child: ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, _) => MaterialApp(
        theme: AppTheme.darkTheme,
        home: child,
      ),
    ),
  );
}

void main() {
  group('RenewalScreen.defaultRenewalStartDate', () {
    test('clamps expiry + 1 day to today when in the past', () {
      final now = DateTime(2026, 6, 15, 14, 30);
      final oldExpiry = DateTime(2026, 5, 1, 23, 0);

      final result =
          RenewalScreen.defaultRenewalStartDate(oldExpiry, now: now);

      expect(result, DateTime(2026, 6, 15));
    });

    test('keeps expiry + 1 day when it is today or in the future', () {
      final now = DateTime(2026, 6, 15, 10, 0);
      final futureExpiry = DateTime(2026, 6, 20);

      final result =
          RenewalScreen.defaultRenewalStartDate(futureExpiry, now: now);

      expect(result, DateTime(2026, 6, 21));
    });

    test('defaults to today (date-only) when expiry is null', () {
      final now = DateTime(2026, 6, 15, 18, 45);

      final result = RenewalScreen.defaultRenewalStartDate(null, now: now);

      expect(result, DateTime(2026, 6, 15));
    });
  });

  group('RenewalScreen widget', () {
    testWidgets('shows loader and disables submit while plansProvider loads',
        (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final member = Member(
        id: 'm1',
        srNo: '1',
        name: 'Test Member',
        contactNumber: '9876543210',
        membershipFees: 600,
        membershipExpiryDate: DateTime(2026, 6, 10),
      );

      await tester.pumpWidget(
        _wrapWithApp(
          RenewalScreen(member: member),
          overrides: [
            plansProvider.overrideWith(_LoadingPlansNotifier.new),
          ],
        ),
      );
      await tester.pump();

      expect(find.byType(ExpressiveLoader), findsOneWidget);
      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'CONFIRM RENEWAL'),
      );
      expect(button.onPressed, isNull);
    });
  });
}
