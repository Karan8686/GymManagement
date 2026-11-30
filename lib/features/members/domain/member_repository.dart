import '../../../core/supabase/result.dart';
import 'member.dart';
import 'membership_history.dart';

abstract class MemberRepository {
  Future<Result<List<Member>>> fetchAllMembers();
  Stream<List<Member>> streamMembers();
  Future<Result<Member>> addMember(Member member);
  Future<Result<Member>> updateMember(Member member);
  Future<Result<void>> deleteMember(String id);
  Future<Result<List<Member>>> searchMembers(String query);
  Future<Result<void>> bulkUpsertMembers(List<Member> members);
  Future<Result<List<MembershipHistory>>> fetchMembershipHistory(String memberId);
  Future<Result<MembershipHistory>> addMembershipHistory(MembershipHistory history);
}
