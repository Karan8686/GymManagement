import '../../../core/supabase/result.dart';
import 'member.dart';
import 'membership_history.dart';

abstract class MemberRepository {
  Future<Result<List<Member>>> fetchAllMembers();
  Future<Result<Member>> fetchMemberById(String id);
  Future<Result<Member>> addMember(Member member, {String? planName});
  Future<Result<Member>> updateMember(
    Member member, {
    bool recordHistory = false,
    String? planName,
  });
  Future<Result<void>> deleteMember(String id);
  Future<Result<void>> bulkUpsertMembers(List<Member> members);
  Future<Result<List<MembershipHistory>>> fetchMembershipHistory(String memberId);
  Future<Result<MembershipHistory>> addMembershipHistory(MembershipHistory history);
}
