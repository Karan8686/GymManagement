import '../../../core/supabase/result.dart';
import 'member.dart';
import 'membership_history.dart';

abstract class MemberRepository {
  Future<Result<List<MemberModel>>> fetchAllMembers();
  Future<Result<List<MemberModel>>> fetchMembersRange(int offset, int limit);
  Stream<List<MemberModel>> streamMembers();
  Future<Result<MemberModel>> addMember(MemberModel member);
  Future<Result<MemberModel>> updateMember(MemberModel member);
  Future<Result<void>> deleteMember(String id);
  Future<Result<List<MemberModel>>> searchMembers(String query);
  Future<Result<void>> bulkUpsertMembers(List<MemberModel> members);
  Future<Result<List<MembershipHistoryModel>>> fetchMembershipHistory(String memberId);
  Future<Result<MembershipHistoryModel>> addMembershipHistory(MembershipHistoryModel history);
}
