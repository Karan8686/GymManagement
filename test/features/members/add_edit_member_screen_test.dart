import 'package:classes/core/config/app_theme.dart';
import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/presentation/providers/member_providers.dart';
import 'package:classes/features/members/presentation/screens/add_edit_member_screen.dart';
import 'package:classes/features/plans/presentation/providers/plan_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestPlansNotifier extends PlansNotifier {
  @override
  Future<List<GymPlan>> build() async => GymPlans.all;
}

class _TestMemberListNotifier extends MemberListNotifier {
  @override
  Future<List<Member>> build() async => const <Member>[];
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

Member _sampleMember() {
  final start = DateTime(2026, 6, 1);
  final expiry = DateTime(2026, 6, 30);
  return Member(
    id: 'm1',
    srNo: '101',
    name: 'Alex Morgan',
    contactNumber: '9876543210',
    membershipFees: 600,
    admissionDate: start,
    joiningDate: start,
    membershipExpiryDate: expiry,
    paymentDate: start,
    planId: GymPlans.all.first.id,
    rawData: <String, dynamic>{
      'Sr_No': '101',
      'Name': 'Alex Morgan',
      'Phone_No': '9876543210',
      'Months': GymPlans.all.first.months.toString(),
      GymPlans.all.first.key: '600',
    },
  );
}

void main() {
  group('AddEditMemberScreen', () {
    testWidgets(
        'edit mode disables UPDATE initially, enables on edit, disables on revert',
        (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final member = _sampleMember();

      await tester.pumpWidget(
        _wrapWithApp(
          const AddEditMemberScreen(memberId: 'm1'),
          overrides: [
            plansProvider.overrideWith(_TestPlansNotifier.new),
            memberDetailProvider('m1').overrideWith((ref) async => member),
          ],
        ),
      );
      await tester.pumpAndSettle();

      ElevatedButton updateButton() => tester.widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'UPDATE'),
          );

      // Initially disabled when no fields have changed.
      expect(updateButton().onPressed, isNull);

      // Whitespace-only edit does not enable UPDATE.
      final nameField = find.widgetWithText(TextFormField, 'Alex Morgan');
      await tester.enterText(nameField, 'Alex Morgan   ');
      await tester.pump();
      expect(updateButton().onPressed, isNull);

      // Editing name enables UPDATE.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alex Morgan   '),
        'Alex Mercer',
      );
      await tester.pump();
      expect(updateButton().onPressed, isNotNull);

      // Reverting name back to original disables UPDATE again.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alex Mercer'),
        'Alex Morgan',
      );
      await tester.pump();
      expect(updateButton().onPressed, isNull);

      // Editing phone enables UPDATE, reverting disables it.
      await tester.enterText(
        find.widgetWithText(TextFormField, '9876543210'),
        '9876543211',
      );
      await tester.pump();
      expect(updateButton().onPressed, isNotNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, '9876543211'),
        '9876543210',
      );
      await tester.pump();
      expect(updateButton().onPressed, isNull);
    });

    testWidgets('add mode keeps SAVE button enabled initially', (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapWithApp(
          const AddEditMemberScreen(),
          overrides: [
            plansProvider.overrideWith(_TestPlansNotifier.new),
            memberListProvider.overrideWith(_TestMemberListNotifier.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final saveButton = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'SAVE'),
      );
      expect(saveButton.onPressed, isNotNull);
    });
  });
}
