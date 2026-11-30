import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/supabase/result.dart';
import '../../../../core/supabase/supabase_client_provider.dart';
import '../../data/member_supabase_repository.dart';
import '../../domain/expiry_range.dart';
import '../../domain/member.dart';
import '../../domain/member_repository.dart';
import '../../domain/membership_history.dart';

/// Repository provider for member persistence.
final memberRepositoryProvider = Provider<MemberRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return MemberSupabaseRepository(client);
});

/// Search query state for filtering members.
final memberSearchQueryProvider = StateProvider<String>((ref) => '');

/// Optional expiry range filter for expired members.
final expiredRangeFilterProvider = StateProvider<ExpiryRange?>((ref) => null);

/// Main async list of all members backed by [MemberRepository].
final memberListProvider =
    AsyncNotifierProvider<MemberListNotifier, List<Member>>(
  MemberListNotifier.new,
);

class MemberListNotifier extends AsyncNotifier<List<Member>> {
  MemberRepository get _repository => ref.read(memberRepositoryProvider);

  @override
  Future<List<Member>> build() async {
    return _fetchAll();
  }

  Future<List<Member>> _fetchAll() async {
    final result = await _repository.fetchAllMembers();
    return result.when(
      success: (data) => data,
      failure: (f) => throw Exception(f.message),
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetchAll);
  }

  Future<Result<Member>> addMember(Member member) async {
    final result = await _repository.addMember(member);
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }

  Future<Result<Member>> updateMember(Member member) async {
    final result = await _repository.updateMember(member);
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }

  Future<Result<void>> deleteMember(String id) async {
    final result = await _repository.deleteMember(id);
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }

  Future<Result<void>> bulkUpsertMembers(List<Member> members) async {
    final result = await _repository.bulkUpsertMembers(members);
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }
}

/// Home list: all members matching [memberSearchQueryProvider], sorted by
/// [Member.daysUntilExpiry] descending (active/longest remaining first).
final filteredHomeMembersProvider = Provider<AsyncValue<List<Member>>>((ref) {
  final membersAsync = ref.watch(memberListProvider);
  final query = ref.watch(memberSearchQueryProvider).trim().toLowerCase();

  return membersAsync.whenData((members) {
    final filtered = query.isEmpty
        ? List<Member>.from(members)
        : members.where((m) {
            return m.name.toLowerCase().contains(query) ||
                m.contactNumber.toLowerCase().contains(query) ||
                m.srNo.toLowerCase().contains(query);
          }).toList();

    filtered.sort((a, b) {
      final aDays = a.daysUntilExpiry ?? -999999;
      final bDays = b.daysUntilExpiry ?? -999999;
      return bDays.compareTo(aDays);
    });

    return filtered;
  });
});

/// Expired members (1–90 days past expiry), filtered by search query and
/// [expiredRangeFilterProvider], sorted by [Member.daysExpired] descending.
final expiredMembersProvider = Provider<AsyncValue<List<Member>>>((ref) {
  final membersAsync = ref.watch(memberListProvider);
  final query = ref.watch(memberSearchQueryProvider).trim().toLowerCase();
  final range = ref.watch(expiredRangeFilterProvider);

  return membersAsync.whenData((members) {
    var list = members.where((m) {
      if (m.membershipExpiryDate == null) return false;
      final days = m.daysExpired;
      return days > 0 && days <= 90;
    }).toList();

    if (query.isNotEmpty) {
      list = list
          .where((m) =>
              m.name.toLowerCase().contains(query) ||
              m.contactNumber.toLowerCase().contains(query))
          .toList();
    }

    if (range != null && range.label != 'All') {
      list = list.where((m) => range.includes(m.daysExpired)).toList();
    }

    list.sort((a, b) => b.daysExpired.compareTo(a.daysExpired));
    return list;
  });
});

/// Inactive members (90+ days past expiry), filtered by search query and
/// sorted by [Member.daysExpired] descending.
final inactiveMembersProvider = Provider<AsyncValue<List<Member>>>((ref) {
  final membersAsync = ref.watch(memberListProvider);
  final query = ref.watch(memberSearchQueryProvider).trim().toLowerCase();

  return membersAsync.whenData((members) {
    var list = members.where((m) {
      if (m.membershipExpiryDate == null) return false;
      return m.daysExpired >= 90;
    }).toList();

    if (query.isNotEmpty) {
      list = list
          .where((m) =>
              m.name.toLowerCase().contains(query) ||
              m.contactNumber.toLowerCase().contains(query))
          .toList();
    }

    list.sort((a, b) => b.daysExpired.compareTo(a.daysExpired));
    return list;
  });
});

/// Looks up a single [Member] by [id] from the current [memberListProvider] state.
final memberByIdProvider = Provider.family<Member?, String>((ref, id) {
  final members = ref.watch(memberListProvider).valueOrNull;
  if (members == null) return null;
  for (final m in members) {
    if (m.id == id) return m;
  }
  return null;
});

/// Fetches membership history for a given member [memberId].
final membershipHistoryProvider =
    FutureProvider.family<List<MembershipHistory>, String>((ref, memberId) async {
  final repository = ref.watch(memberRepositoryProvider);
  final result = await repository.fetchMembershipHistory(memberId);
  return result.when(
    success: (data) => data,
    failure: (f) => throw Exception(f.message),
  );
});
