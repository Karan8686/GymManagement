import 'package:classes/core/config/app_theme.dart';
import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/domain/membership_history.dart';
import 'package:classes/features/members/presentation/providers/member_providers.dart';
import 'package:classes/features/members/presentation/screens/member_detail_screen.dart';
import 'package:classes/features/plans/presentation/providers/plan_providers.dart';
import 'package:classes/features/whatsapp/presentation/widgets/whatsapp_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestPlansNotifier extends PlansNotifier {
  @override
  Future<List<GymPlan>> build() async => GymPlans.all;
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

Member _memberWithExpiry(DateTime expiryDate) {
  final start = DateTime.now().subtract(const Duration(days: 10));
  return Member(
    id: 'm1',
    srNo: '101',
    name: 'Alex Morgan',
    contactNumber: '9876543210',
    membershipFees: 600,
    admissionDate: start,
    joiningDate: start,
    membershipExpiryDate: expiryDate,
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

Future<void> _pumpDetailScreen(WidgetTester tester, Member member) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    _wrapWithApp(
      MemberDetailScreen(memberId: member.id),
      overrides: [
        plansProvider.overrideWith(_TestPlansNotifier.new),
        memberByIdProvider(member.id).overrideWithValue(member),
        memberDetailProvider(member.id).overrideWith((ref) async => member),
        membershipHistoryProvider(member.id)
            .overrideWith((ref) async => const <MembershipHistory>[]),
      ],
    ),
  );
  await tester.pumpAndSettle();
}

ElevatedButton _findRenewButton(WidgetTester tester) {
  return tester.widget<ElevatedButton>(
    find.ancestor(
      of: find.text('RENEW MEMBERSHIP'),
      matching: find.bySubtype<ElevatedButton>(),
    ),
  );
}

IconButton _findWhatsAppButton(WidgetTester tester) {
  return tester.widget<IconButton>(
    find.ancestor(
      of: find.byType(WhatsAppIcon),
      matching: find.byType(IconButton),
    ),
  );
}

IconButton _findSmsButton(WidgetTester tester) {
  return tester.widget<IconButton>(
    find.widgetWithIcon(IconButton, Icons.message_outlined),
  );
}

void main() {
  group('MemberDetailScreen action buttons', () {
    testWidgets(
      'disables RENEW MEMBERSHIP, WhatsApp, and SMS buttons for active member',
      (tester) async {
        final member = _memberWithExpiry(
          DateTime.now().add(const Duration(days: 30)),
        );
        expect(member.status, MemberStatus.active);

        await _pumpDetailScreen(tester, member);

        expect(_findRenewButton(tester).onPressed, isNull);
        final whatsAppButton = _findWhatsAppButton(tester);
        expect(whatsAppButton.onPressed, isNull);
        expect(
          whatsAppButton.tooltip,
          'Only available when expiring soon or expired',
        );
        final smsButton = _findSmsButton(tester);
        expect(smsButton.onPressed, isNull);
        expect(
          smsButton.tooltip,
          'Only available when expiring soon or expired',
        );
      },
    );

    testWidgets(
      'enables RENEW MEMBERSHIP, WhatsApp, and SMS buttons for expiringSoon member',
      (tester) async {
        final member = _memberWithExpiry(
          DateTime.now().add(const Duration(days: 3)),
        );
        expect(member.status, MemberStatus.expiringSoon);

        await _pumpDetailScreen(tester, member);

        expect(_findRenewButton(tester).onPressed, isNotNull);
        expect(_findWhatsAppButton(tester).onPressed, isNotNull);
        expect(_findSmsButton(tester).onPressed, isNotNull);
      },
    );

    testWidgets(
      'enables RENEW MEMBERSHIP, WhatsApp, and SMS buttons for expired member',
      (tester) async {
        final member = _memberWithExpiry(
          DateTime.now().subtract(const Duration(days: 5)),
        );
        expect(member.status, MemberStatus.expired);

        await _pumpDetailScreen(tester, member);

        expect(_findRenewButton(tester).onPressed, isNotNull);
        expect(_findWhatsAppButton(tester).onPressed, isNotNull);
        expect(_findSmsButton(tester).onPressed, isNotNull);
      },
    );
  });
}
