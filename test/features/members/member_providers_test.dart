import 'package:classes/core/supabase/result.dart';
import 'package:classes/features/members/domain/expiry_range.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/domain/member_repository.dart';
import 'package:classes/features/members/domain/membership_history.dart';
import 'package:classes/features/members/presentation/providers/member_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryMemberRepository implements MemberRepository {
  final List<Member> _members;
  bool? lastRecordHistory;
  String? lastPlanName;

  _InMemoryMemberRepository(List<Member> initial)
      : _members = List.of(initial);

  @override
  Future<Result<List<Member>>> fetchAllMembers() async =>
      Result.success(List.of(_members));

  @override
  Future<Result<Member>> fetchMemberById(String id) async {
    for (final m in _members) {
      if (m.id == id) return Result.success(m);
    }
    return const Result.failure(Failure(message: 'Not found'));
  }

  @override
  Future<Result<Member>> addMember(Member member, {String? planName}) async {
    final created = member.id.isEmpty
        ? member.copyWith(id: 'id-${_members.length + 1}')
        : member;
    _members.add(created);
    return Result.success(created);
  }

  @override
  Future<Result<Member>> updateMember(
    Member member, {
    bool recordHistory = false,
    String? planName,
  }) async {
    lastRecordHistory = recordHistory;
    lastPlanName = planName;
    final idx = _members.indexWhere((m) => m.id == member.id);
    if (idx == -1) {
      return const Result.failure(Failure(message: 'Not found'));
    }
    _members[idx] = member;
    return Result.success(member);
  }

  @override
  Future<Result<void>> deleteMember(String id) async {
    _members.removeWhere((m) => m.id == id);
    return const Result.success(null);
  }

  @override
  Future<Result<void>> bulkUpsertMembers(List<Member> members) async {
    _members.addAll(members);
    return const Result.success(null);
  }

  @override
  Future<Result<List<MembershipHistory>>> fetchMembershipHistory(
          String memberId) async =>
      const Result.success([]);

  @override
  Future<Result<MembershipHistory>> addMembershipHistory(
          MembershipHistory history) async =>
      Result.success(history);
}

void main() {
  DateTime localToday() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  List<Member> sampleMembers(DateTime today) => [
        Member(
          id: '1',
          srNo: '101',
          name: 'Active Alice',
          contactNumber: '9000000001',
          membershipFees: 600,
          membershipExpiryDate: today.add(const Duration(days: 20)),
        ),
        Member(
          id: '2',
          srNo: '102',
          name: 'Expiring Bob',
          contactNumber: '9000000002',
          membershipFees: 800,
          membershipExpiryDate: today.add(const Duration(days: 3)),
        ),
        Member(
          id: '3',
          srNo: '103',
          name: 'Expired Charlie',
          contactNumber: '9000000003',
          membershipFees: 600,
          membershipExpiryDate: today.subtract(const Duration(days: 5)),
        ),
        Member(
          id: '4',
          srNo: '104',
          name: 'Expired Diana',
          contactNumber: '9000000004',
          membershipFees: 1600,
          membershipExpiryDate: today.subtract(const Duration(days: 45)),
        ),
        Member(
          id: '5',
          srNo: '105',
          name: 'Inactive Evan',
          contactNumber: '9000000005',
          membershipFees: 600,
          membershipExpiryDate: today.subtract(const Duration(days: 120)),
        ),
      ];

  ProviderContainer createContainer(_InMemoryMemberRepository repo) {
    final container = ProviderContainer(
      overrides: [memberRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('member_providers', () {
    test('memberListProvider loads members and supports add/update/delete',
        () async {
      final today = localToday();
      final repo = _InMemoryMemberRepository(sampleMembers(today));
      final container = createContainer(repo);

      final initial = await container.read(memberListProvider.future);
      expect(initial, hasLength(5));

      final addRes = await container.read(memberListProvider.notifier).addMember(
            Member(
              id: '',
              srNo: '106',
              name: 'New Frank',
              contactNumber: '9000000006',
              membershipFees: 600,
              membershipExpiryDate: today.add(const Duration(days: 30)),
            ),
          );
      expect(addRes.isSuccess, isTrue);
      expect(container.read(memberListProvider).valueOrNull, hasLength(6));

      final updated = initial.first.copyWith(name: 'Updated Alice');
      final editRes = await container
          .read(memberListProvider.notifier)
          .updateMember(updated);
      expect(editRes.isSuccess, isTrue);
      expect(repo.lastRecordHistory, isFalse);
      expect(repo.lastPlanName, isNull);

      final renewRes = await container
          .read(memberListProvider.notifier)
          .updateMember(
            updated,
            recordHistory: true,
            planName: 'Weight Monthly',
          );
      expect(renewRes.isSuccess, isTrue);
      expect(repo.lastRecordHistory, isTrue);
      expect(repo.lastPlanName, 'Weight Monthly');

      final delRes =
          await container.read(memberListProvider.notifier).deleteMember('1');
      expect(delRes.isSuccess, isTrue);
      expect(container.read(memberListProvider).valueOrNull, hasLength(5));
    });

    test('filteredHomeMembersProvider sorts by daysUntilExpiry desc and filters by homeSearchQueryProvider',
        () async {
      final today = localToday();
      final repo = _InMemoryMemberRepository(sampleMembers(today));
      final container = createContainer(repo);

      await container.read(memberListProvider.future);

      final allSorted = container.read(filteredHomeMembersProvider).valueOrNull!;
      expect(allSorted.map((m) => m.id).toList(), ['1', '2', '3', '4', '5']);

      container.read(homeSearchQueryProvider.notifier).state = '104';
      final bySrNo = container.read(filteredHomeMembersProvider).valueOrNull!;
      expect(bySrNo.map((m) => m.name).toList(), ['Expired Diana']);

      container.read(homeSearchQueryProvider.notifier).state = 'bob';
      final byName = container.read(filteredHomeMembersProvider).valueOrNull!;
      expect(byName.map((m) => m.name).toList(), ['Expiring Bob']);
    });

    test('day-90 boundary appears only in inactiveMembersProvider, not expiredMembersProvider',
        () async {
      final today = localToday();
      final members = [
        ...sampleMembers(today),
        Member(
          id: '6',
          srNo: '106',
          name: 'Boundary 90',
          contactNumber: '9000000006',
          membershipFees: 600,
          membershipExpiryDate: today.subtract(const Duration(days: 90)),
        ),
      ];
      final repo = _InMemoryMemberRepository(members);
      final container = createContainer(repo);

      await container.read(memberListProvider.future);

      final expired = container.read(expiredMembersProvider).valueOrNull!;
      final inactive = container.read(inactiveMembersProvider).valueOrNull!;

      expect(expired.map((m) => m.id).toList(), ['4', '3']);
      expect(inactive.map((m) => m.id).toList(), ['5', '6']);
    });

    test('null expiry date appears in expiredMembersProvider when range is null/All and is excluded by specific range',
        () async {
      final today = localToday();
      final members = [
        ...sampleMembers(today),
        const Member(
          id: '7',
          srNo: '107',
          name: 'Null Expiry',
          contactNumber: '9000000007',
          membershipFees: 600,
          membershipExpiryDate: null,
        ),
      ];
      final repo = _InMemoryMemberRepository(members);
      final container = createContainer(repo);

      await container.read(memberListProvider.future);

      final expiredDefault =
          container.read(expiredMembersProvider).valueOrNull!;
      expect(expiredDefault.any((m) => m.id == '7'), isTrue);

      container.read(expiredRangeFilterProvider.notifier).state =
          const ExpiryRange('All', 1, 90);
      final expiredAll = container.read(expiredMembersProvider).valueOrNull!;
      expect(expiredAll.any((m) => m.id == '7'), isTrue);

      container.read(expiredRangeFilterProvider.notifier).state =
          const ExpiryRange('1-15 Days', 1, 15);
      final expired15 = container.read(expiredMembersProvider).valueOrNull!;
      expect(expired15.map((m) => m.id).toList(), ['3']);
    });

    test('search queries are independent per tab', () async {
      final today = localToday();
      final repo = _InMemoryMemberRepository(sampleMembers(today));
      final container = createContainer(repo);

      await container.read(memberListProvider.future);

      container.read(homeSearchQueryProvider.notifier).state = 'Alice';
      expect(
        container.read(filteredHomeMembersProvider).valueOrNull,
        hasLength(1),
      );
      expect(container.read(expiredMembersProvider).valueOrNull, hasLength(2));
      expect(container.read(inactiveMembersProvider).valueOrNull, hasLength(1));

      container.read(expiredSearchQueryProvider.notifier).state = 'Diana';
      expect(
        container
            .read(expiredMembersProvider)
            .valueOrNull!
            .map((m) => m.id)
            .toList(),
        ['4'],
      );
      expect(container.read(inactiveMembersProvider).valueOrNull, hasLength(1));

      container.read(inactiveSearchQueryProvider.notifier).state = 'nobody';
      expect(container.read(inactiveMembersProvider).valueOrNull, isEmpty);
      expect(
        container.read(filteredHomeMembersProvider).valueOrNull,
        hasLength(1),
      );
      expect(container.read(expiredMembersProvider).valueOrNull, hasLength(1));
    });
  });
}
