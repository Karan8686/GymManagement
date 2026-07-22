import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/supabase/supabase_client_provider.dart';
import '../data/member_supabase_repository.dart';
import '../domain/member.dart';
import '../domain/member_repository.dart';

/// Provider for the abstract [MemberRepository].
final memberRepositoryProvider = Provider<MemberRepository>((ref) {
  final supabaseClient = ref.watch(supabaseClientProvider);
  return MemberSupabaseRepository(supabaseClient);
});

/// Riverpod StreamProvider for listening to live Supabase Postgres Realtime updates.
final memberStreamProvider = StreamProvider<List<MemberModel>>((ref) {
  final repository = ref.watch(memberRepositoryProvider);
  return repository.streamMembers();
});

/// Riverpod AsyncNotifier for fetching members with autoDispose.
final memberListProvider = AsyncNotifierProvider<MemberListNotifier, List<MemberModel>>(
  MemberListNotifier.new,
);

class MemberListNotifier extends AsyncNotifier<List<MemberModel>> {
  late final MemberRepository _repository;

  @override
  Future<List<MemberModel>> build() async {
    _repository = ref.watch(memberRepositoryProvider);
    return _fetch();
  }

  Future<List<MemberModel>> _fetch() async {
    final result = await _repository.fetchAllMembers();
    return result.when(
      success: (data) => data,
      failure: (f) => throw Exception(f.message),
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetch);
  }
}
