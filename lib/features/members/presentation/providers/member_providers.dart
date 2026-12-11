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

/// Search query states scoped per tab so searches do not leak across tabs.
final homeSearchQueryProvider = StateProvider<String>((ref) => '');
final expiredSearchQueryProvider = StateProvider<String>((ref) => '');
final inactiveSearchQueryProvider = StateProvider<String>((ref) => '');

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
    if (!state.hasValue) {
      state = const AsyncValue.loading();
    }
    state = await AsyncValue.guard(_fetchAll);
  }

  Future<Result<Member>> addMember(Member member, {String? planName}) async {
    final result = await _repository.addMember(member, planName: planName);
    final created = result.dataOrNull;
    if (created != null) {
      final current = state.valueOrNull;
      if (current != null) {
        state = AsyncValue.data([created, ...current]);
      } else {
        await refresh();
      }
    }
    return result;
  }

  Future<Result<Member>> updateMember(
    Member member, {
    bool recordHistory = false,
    String? planName,
  }) async {
    final result = await _repository.updateMember(
      member,
      recordHistory: recordHistory,
      planName: planName,
    );
    final updated = result.dataOrNull;
    if (updated != null) {
      final current = state.valueOrNull;
      if (current != null) {
        state = AsyncValue.data([
          for (final m in current)
            if (m.id == updated.id) updated else m,
        ]);
      } else {
        await refresh();
      }
    }
    return result;
  }

  Future<Result<void>> deleteMember(String id) async {
    final result = await _repository.deleteMember(id);
    if (result.isSuccess) {
      final current = state.valueOrNull;
      if (current != null) {
        state = AsyncValue.data(
          current.where((m) => m.id != id).toList(growable: false),
        );
      } else {
        await refresh();
      }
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

bool _matchesQuery(Member member, String query) {
  return member.name.toLowerCase().contains(query) ||
      member.contactNumber.toLowerCase().contains(query) ||
      member.srNo.toLowerCase().contains(query);
}

/// Home list: all members matching [homeSearchQueryProvider], sorted by
/// [Member.daysUntilExpiry] descending (active/longest remaining first).
final filteredHomeMembersProvider = Provider<AsyncValue<List<Member>>>((ref) {
  final membersAsync = ref.watch(memberListProvider);
  final query = ref.watch(homeSearchQueryProvider).trim().toLowerCase();

  return membersAsync.whenData((members) {
    final filtered = query.isEmpty
        ? List<Member>.from(members)
        : members.where((m) => _matchesQuery(m, query)).toList();

    final now = DateTime.now();
    filtered.sort((a, b) {
      final aDays = a.daysUntilExpiryAt(now) ?? -999999;
      final bDays = b.daysUntilExpiryAt(now) ?? -999999;
      return bDays.compareTo(aDays);
    });

    return filtered;
  });
});

/// Expired members (`MemberStatus.expired`), filtered by
/// [expiredSearchQueryProvider] and [expiredRangeFilterProvider], sorted by
/// [Member.daysExpired] descending.
final expiredMembersProvider = Provider<AsyncValue<List<Member>>>((ref) {
  final membersAsync = ref.watch(memberListProvider);
  final query = ref.watch(expiredSearchQueryProvider).trim().toLowerCase();
  final range = ref.watch(expiredRangeFilterProvider);

  return membersAsync.whenData((members) {
    var list = members.where((m) => m.status == MemberStatus.expired).toList();

    if (query.isNotEmpty) {
      list = list.where((m) => _matchesQuery(m, query)).toList();
    }

    if (range != null && range.label != 'All') {
      list = list
          .where((m) =>
              m.membershipExpiryDate != null && range.includes(m.daysExpired))
          .toList();
    }

    final now = DateTime.now();
    list.sort((a, b) => b.daysExpiredAt(now).compareTo(a.daysExpiredAt(now)));
    return list;
  });
});

/// Inactive members (`MemberStatus.inactive`), filtered by
/// [inactiveSearchQueryProvider] and sorted by [Member.daysExpired] descending.
final inactiveMembersProvider = Provider<AsyncValue<List<Member>>>((ref) {
  final membersAsync = ref.watch(memberListProvider);
  final query = ref.watch(inactiveSearchQueryProvider).trim().toLowerCase();

  return membersAsync.whenData((members) {
    var list =
        members.where((m) => m.status == MemberStatus.inactive).toList();

    if (query.isNotEmpty) {
      list = list.where((m) => _matchesQuery(m, query)).toList();
    }

    final now = DateTime.now();
    list.sort((a, b) => b.daysExpiredAt(now).compareTo(a.daysExpiredAt(now)));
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

/// Fetches full [Member] details (including `raw_data`) by [id], falling back
/// to the cached [memberByIdProvider] entry if the network request fails.
final memberDetailProvider =
    FutureProvider.autoDispose.family<Member?, String>((ref, id) async {
  final repository = ref.watch(memberRepositoryProvider);
  final result = await repository.fetchMemberById(id);
  return result.when(
    success: (member) => member,
    failure: (_) => ref.read(memberByIdProvider(id)),
  );
});

/// Fetches membership history for a given member [memberId].
final membershipHistoryProvider = FutureProvider.autoDispose
    .family<List<MembershipHistory>, String>((ref, memberId) async {
  final repository = ref.watch(memberRepositoryProvider);
  final result = await repository.fetchMembershipHistory(memberId);
  return result.when(
    success: (data) => data,
    failure: (f) => throw Exception(f.message),
  );
});
