import 'package:classes/core/config/app_theme.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/presentation/widgets/member_card.dart';
import 'package:classes/features/members/presentation/widgets/status_badge.dart';
import 'package:classes/features/whatsapp/presentation/widgets/whatsapp_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  DateTime localToday() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  Widget wrapWithApp(Widget child) {
    return ProviderScope(
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        builder: (context, _) {
          return MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Center(child: child),
            ),
          );
        },
      ),
    );
  }

  group('MemberCard', () {
    testWidgets('renders name, srNo, phone, active plan, StatusBadge, and initials',
        (tester) async {
      final member = Member(
        id: 'm-1',
        srNo: '101',
        name: 'Rahul Sharma',
        contactNumber: '9876543210',
        membershipFees: 2100,
        membershipExpiryDate: localToday().add(const Duration(days: 15)),
        rawData: const {'Cardio_Weight_Quarterly': '2100'},
      );

      await tester.pumpWidget(wrapWithApp(MemberCard(member: member)));
      await tester.pumpAndSettle();

      expect(find.text('RAHUL SHARMA'), findsOneWidget);
      expect(find.text('#101'), findsOneWidget);
      expect(find.text('9876543210'), findsOneWidget);
      expect(find.text('Cardio + Weight Quarterly'), findsOneWidget);
      expect(find.byType(StatusBadge), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.text('15 days left'), findsOneWidget);
      expect(find.text('RS'), findsOneWidget);
      expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsNothing);
    });

    testWidgets('renders expiringSoon, expired, and inactive status badges',
        (tester) async {
      final today = localToday();

      final expiringMember = Member(
        id: 'm-2',
        srNo: '102',
        name: 'Amit Kumar',
        contactNumber: '9999988888',
        membershipFees: 600,
        membershipExpiryDate: today.add(const Duration(days: 3)),
      );
      await tester.pumpWidget(wrapWithApp(MemberCard(member: expiringMember)));
      await tester.pumpAndSettle();
      expect(find.text('EXPIRING'), findsOneWidget);
      expect(find.text('3 days left'), findsOneWidget);

      final expiredMember = expiringMember.copyWith(
        membershipExpiryDate: today.subtract(const Duration(days: 10)),
      );
      await tester.pumpWidget(wrapWithApp(MemberCard(member: expiredMember)));
      await tester.pumpAndSettle();
      expect(find.text('EXPIRED'), findsOneWidget);
      expect(find.text('Expired 10d ago'), findsOneWidget);

      final inactiveMember = expiringMember.copyWith(
        membershipExpiryDate: today.subtract(const Duration(days: 95)),
      );
      await tester.pumpWidget(wrapWithApp(MemberCard(member: inactiveMember)));
      await tester.pumpAndSettle();
      expect(find.text('INACTIVE'), findsOneWidget);
      expect(find.text('Expired 95d ago'), findsOneWidget);
    });

    testWidgets('triggers onTap and onWhatsAppTap callbacks', (tester) async {
      var cardTapped = false;
      var whatsAppTapped = false;

      final member = Member(
        id: 'm-3',
        srNo: '103',
        name: 'Priya Singh',
        contactNumber: '8888877777',
        membershipFees: 800,
        membershipExpiryDate: localToday().add(const Duration(days: 1)),
      );

      await tester.pumpWidget(
        wrapWithApp(
          MemberCard(
            member: member,
            showWhatsAppAction: true,
            onTap: () => cardTapped = true,
            onWhatsAppTap: () => whatsAppTapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final whatsAppIcon = find.byType(WhatsAppIcon);
      expect(whatsAppIcon, findsOneWidget);

      await tester.tap(whatsAppIcon);
      await tester.pump();
      expect(whatsAppTapped, isTrue);
      expect(cardTapped, isFalse);

      await tester.tap(find.text('PRIYA SINGH'));
      await tester.pump();
      expect(cardTapped, isTrue);
    });
  });
}
