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

  _InMemoryMemberRepository(List<Member> initial)
      : _members = List.of(initial);

  @override
  Future<Result<List<Member>>> fetchAllMembers() async =>
      Result.success(List.of(_members));

  @override
  Stream<List<Member>> streamMembers() => Stream.value(List.of(_members));

  @override
  Future<Result<Member>> addMember(Member member) async {
    final created = member.id.isEmpty
        ? member.copyWith(id: 'id-${_members.length + 1}')
        : member;
    _members.add(created);
    return Result.success(created);
  }

  @override
  Future<Result<Member>> updateMember(Member member) async {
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
  Future<Result<List<Member>>> searchMembers(String query) async =>
      Result.success(List.of(_members));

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
    test('memberListProvider loads members and supports add/delete mutations',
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

      final delRes =
          await container.read(memberListProvider.notifier).deleteMember('1');
      expect(delRes.isSuccess, isTrue);
      expect(container.read(memberListProvider).valueOrNull, hasLength(5));
    });

    test('filteredHomeMembersProvider sorts by daysUntilExpiry desc and filters by query',
        () async {
      final today = localToday();
      final repo = _InMemoryMemberRepository(sampleMembers(today));
      final container = createContainer(repo);

      await container.read(memberListProvider.future);

      final allSorted = container.read(filteredHomeMembersProvider).valueOrNull!;
      expect(allSorted.map((m) => m.id).toList(), ['1', '2', '3', '4', '5']);

      container.read(memberSearchQueryProvider.notifier).state = '104';
      final bySrNo = container.read(filteredHomeMembersProvider).valueOrNull!;
      expect(bySrNo.map((m) => m.name).toList(), ['Expired Diana']);

      container.read(memberSearchQueryProvider.notifier).state = 'bob';
      final byName = container.read(filteredHomeMembersProvider).valueOrNull!;
      expect(byName.map((m) => m.name).toList(), ['Expiring Bob']);
    });

    test('expiredMembersProvider returns 1..90d expired sorted desc and applies ExpiryRange',
        () async {
      final today = localToday();
      final repo = _InMemoryMemberRepository(sampleMembers(today));
      final container = createContainer(repo);

      await container.read(memberListProvider.future);

      final expired = container.read(expiredMembersProvider).valueOrNull!;
      expect(expired.map((m) => m.id).toList(), ['4', '3']);

      container.read(expiredRangeFilterProvider.notifier).state =
          const ExpiryRange('1-15 Days', 1, 15);
      final filteredByRange =
          container.read(expiredMembersProvider).valueOrNull!;
      expect(filteredByRange.map((m) => m.id).toList(), ['3']);
    });

    test('inactiveMembersProvider returns 90+ days expired and filters by query',
        () async {
      final today = localToday();
      final repo = _InMemoryMemberRepository(sampleMembers(today));
      final container = createContainer(repo);

      await container.read(memberListProvider.future);

      final inactive = container.read(inactiveMembersProvider).valueOrNull!;
      expect(inactive.map((m) => m.id).toList(), ['5']);

      container.read(memberSearchQueryProvider.notifier).state = 'nobody';
      final empty = container.read(inactiveMembersProvider).valueOrNull!;
      expect(empty, isEmpty);
    });
  });
}
