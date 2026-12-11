import 'package:classes/core/config/gym_plans.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime localToday() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  group('Member.fromSupabase', () {
    test('parses complete Supabase row and trims Cloudinary image URL', () {
      final json = {
        'id': 'uuid-123',
        'sr_no': '42',
        'name': '  Rahul Sharma  ',
        'phone_no': ' 9876543210 ',
        'membership_fees': '2100',
        'admission_date': '2026-01-01',
        'start_date': '15-2-2026',
        'end_date': '15-5-2026',
        'payment_date': '2026-02-15T00:00:00.000',
        'image_url':
            ' https://res.cloudinary.com/gepiphg3/image/upload/v1/lions_gym/members/uuid-123.jpg ',
        'raw_data': {'Cardio_Weight_Quarterly': '2100'},
      };

      final member = Member.fromSupabase(json);

      expect(member.id, 'uuid-123');
      expect(member.srNo, '42');
      expect(member.name, 'Rahul Sharma');
      expect(member.contactNumber, '9876543210');
      expect(member.membershipFees, 2100.0);
      expect(member.admissionDate, DateTime(2026, 1, 1));
      expect(member.joiningDate, DateTime(2026, 2, 15));
      expect(member.membershipExpiryDate, DateTime(2026, 5, 15));
      expect(member.paymentDate, DateTime(2026, 2, 15));
      expect(
        member.imageUrl,
        'https://res.cloudinary.com/gepiphg3/image/upload/v1/lions_gym/members/uuid-123.jpg',
      );
      expect(member.activePlanName, 'Cardio + Weight Quarterly');
    });

    test('falls back to due_date, raw_data Image, and defaults on minimal row', () {
      final json = {
        'due_date': '2026-06-01',
        'raw_data': {
          'Image':
              'https://res.cloudinary.com/gepiphg3/image/upload/v2/lions_gym/members/file999.jpg',
        },
      };

      final member = Member.fromSupabase(json);

      expect(member.id, '');
      expect(member.srNo, '');
      expect(member.name, 'Unknown');
      expect(member.contactNumber, '');
      expect(member.membershipFees, 0.0);
      expect(member.membershipExpiryDate, DateTime(2026, 6, 1));
      expect(
        member.imageUrl,
        'https://res.cloudinary.com/gepiphg3/image/upload/v2/lions_gym/members/file999.jpg',
      );
    });
  });

  group('Member.toSupabase', () {
    test('serializes fields and omits id when empty', () {
      final member = Member(
        id: '',
        srNo: '10',
        name: 'Amit',
        contactNumber: '9999988888',
        membershipFees: 600,
        admissionDate: DateTime(2026, 1, 10),
        joiningDate: DateTime(2026, 2, 1),
        membershipExpiryDate: DateTime(2026, 3, 1),
        paymentDate: DateTime(2026, 2, 1),
        imageUrl: 'https://example.com/photo.jpg',
        rawData: const {'Weight_Month': '600'},
      );

      final map = member.toSupabase();
      expect(map.containsKey('id'), isFalse);
      expect(map['sr_no'], '10');
      expect(map['name'], 'Amit');
      expect(map['phone_no'], '9999988888');
      expect(map['membership_fees'], 600.0);
      expect(map['start_date'], DateTime(2026, 2, 1).toIso8601String());
      expect(map['due_date'], DateTime(2026, 3, 1).toIso8601String());
      expect(map['payment_date'], DateTime(2026, 2, 1).toIso8601String());
      expect(map['image_url'], 'https://example.com/photo.jpg');
      expect(map['raw_data'], {'Weight_Month': '600'});
    });

    test('includes id when non-empty and falls back to admissionDate for start_date', () {
      final member = Member(
        id: 'id-1',
        srNo: '11',
        name: 'Neha',
        contactNumber: '8888877777',
        membershipFees: 800,
        admissionDate: DateTime(2026, 1, 5),
      );

      final map = member.toSupabase();
      expect(map['id'], 'id-1');
      expect(map['start_date'], DateTime(2026, 1, 5).toIso8601String());
      expect(map['due_date'], isNull);
    });
  });

  group('Member.copyWith', () {
    test('updates specified fields and supports clearing nullable fields', () {
      final original = Member(
        id: 'id-1',
        srNo: '1',
        name: 'Karan',
        contactNumber: '7777766666',
        membershipFees: 600,
        paymentDate: DateTime(2026, 1, 1),
        imageUrl: 'https://example.com/a.jpg',
        rawData: const {'Weight_Month': '600'},
      );

      final updated = original.copyWith(
        name: 'Karan Verma',
        membershipFees: 1600,
        clearPaymentDate: true,
        clearImageUrl: true,
      );

      expect(updated.id, 'id-1');
      expect(updated.name, 'Karan Verma');
      expect(updated.membershipFees, 1600);
      expect(updated.paymentDate, isNull);
      expect(updated.imageUrl, isNull);
      expect(updated.rawData, original.rawData);
    });
  });

  group('Member.planId and GymPlans.byId', () {
    test('fromSupabase, toSupabase, and copyWith preserve planId', () {
      final member = Member.fromSupabase({
        'id': 'm-plan-1',
        'sr_no': '10',
        'name': 'Plan User',
        'phone_no': '919876543210',
        'membership_fees': 800,
        'plan_id': 'plan-uuid-1',
      });

      expect(member.planId, 'plan-uuid-1');
      expect(member.toSupabase()['plan_id'], 'plan-uuid-1');

      final updated = member.copyWith(planId: 'plan-uuid-2');
      expect(updated.planId, 'plan-uuid-2');
    });

    test('activePlanNameFor resolves via planId without rawData', () {
      const customPlan = GymPlan(
        id: 'plan-uuid-99',
        key: 'Custom_VIP',
        label: 'VIP Yearly',
        category: 'VIP',
        fee: 9999,
        months: 12,
      );
      const member = Member(
        id: 'm1',
        srNo: '1',
        name: 'VIP Member',
        contactNumber: '919876543210',
        membershipFees: 500, // intentionally different from plan fee
        planId: 'plan-uuid-99',
      );

      expect(GymPlans.byId('plan-uuid-99', plans: [customPlan]), isNotNull);
      expect(member.activePlanNameFor([customPlan]), 'VIP Yearly');
    });
  });

  group('MemberStatus and expiry calculations', () {
    test('active when expiry is more than 7 days away', () {
      final member = Member(
        id: '1',
        srNo: '1',
        name: 'Active User',
        contactNumber: '123',
        membershipFees: 600,
        membershipExpiryDate: localToday().add(const Duration(days: 8)),
      );

      expect(member.daysUntilExpiry, 8);
      expect(member.daysExpired, 0);
      expect(member.status, MemberStatus.active);
    });

    test('expiringSoon when expiry is between 0 and 7 days away', () {
      final today = localToday();
      final inSevenDays = Member(
        id: '1',
        srNo: '1',
        name: 'Expiring 7',
        contactNumber: '123',
        membershipFees: 600,
        membershipExpiryDate: today.add(const Duration(days: 7)),
      );
      final expiresToday = Member(
        id: '2',
        srNo: '2',
        name: 'Expiring Today',
        contactNumber: '123',
        membershipFees: 600,
        membershipExpiryDate: today,
      );

      expect(inSevenDays.status, MemberStatus.expiringSoon);
      expect(expiresToday.daysUntilExpiry, 0);
      expect(expiresToday.daysExpired, 0);
      expect(expiresToday.status, MemberStatus.expiringSoon);
    });

    test('expired when expiry is 1 to 89 days in the past or null', () {
      final today = localToday();
      final yesterday = Member(
        id: '1',
        srNo: '1',
        name: 'Expired 1d',
        contactNumber: '123',
        membershipFees: 600,
        membershipExpiryDate: today.subtract(const Duration(days: 1)),
      );
      final expired89 = Member(
        id: '2',
        srNo: '2',
        name: 'Expired 89d',
        contactNumber: '123',
        membershipFees: 600,
        membershipExpiryDate: today.subtract(const Duration(days: 89)),
      );
      const noExpiry = Member(
        id: '3',
        srNo: '3',
        name: 'No Expiry',
        contactNumber: '123',
        membershipFees: 600,
      );

      expect(yesterday.status, MemberStatus.expired);
      expect(yesterday.daysExpired, 1);
      expect(expired89.status, MemberStatus.expired);
      expect(expired89.daysExpired, 89);
      expect(noExpiry.status, MemberStatus.expired);
      expect(noExpiry.daysUntilExpiry, isNull);
      expect(noExpiry.daysExpired, 0);
    });

    test('inactive when expiry is 90 or more days in the past', () {
      final today = localToday();
      final inactive90 = Member(
        id: '1',
        srNo: '1',
        name: 'Inactive User',
        contactNumber: '123',
        membershipFees: 600,
        membershipExpiryDate: today.subtract(const Duration(days: 90)),
      );

      expect(inactive90.daysUntilExpiry, -90);
      expect(inactive90.daysExpired, 90);
      expect(inactive90.status, MemberStatus.inactive);
    });
  });
}
