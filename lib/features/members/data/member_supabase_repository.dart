import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/result.dart';
import '../../../services/audit_service.dart';
import '../../../utils/logger.dart';
import '../domain/member.dart';
import '../domain/member_repository.dart';
import '../domain/membership_history.dart';

class MemberSupabaseRepository implements MemberRepository {
  final SupabaseClient _client;
  static const String _tableName = 'members';

  MemberSupabaseRepository(this._client);

  @override
  Future<Result<List<Member>>> fetchAllMembers() async {
    try {
      Logger.d('SupabaseRepo', 'Fetching all members from $_tableName');
      final response = await _client
          .from(_tableName)
          .select()
          .order('created_at', ascending: false);

      final members = (response as List)
          .map((json) => Member.fromSupabase(json as Map<String, dynamic>))
          .toList();

      Logger.i('SupabaseRepo', 'Fetched ${members.length} members from Supabase');
      return Result.success(members);
    } on PostgrestException catch (e) {
      Logger.e('SupabaseRepo', 'PostgrestException fetching members', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('SupabaseRepo', 'Unexpected error fetching members', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  @override
  Stream<List<Member>> streamMembers() {
    Logger.d('SupabaseRepo', 'Listening to realtime changes on $_tableName');
    return _client
        .from(_tableName)
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((list) => list.map(Member.fromSupabase).toList());
  }

  @override
  Future<Result<Member>> addMember(Member member) async {
    try {
      final payload = member.toSupabase();
      payload.remove('id'); // Let Postgres generate UUID

      final response = await _client
          .from(_tableName)
          .insert(payload)
          .select()
          .single();

      final created = Member.fromSupabase(response);
      Logger.i('SupabaseRepo', 'Added member: ${created.name} (${created.id})');

      // Auto-stack initial membership history if dates are available
      if (created.joiningDate != null && created.membershipExpiryDate != null) {
        await addMembershipHistory(MembershipHistory(
          id: '',
          memberId: created.id,
          startDate: created.joiningDate!,
          endDate: created.membershipExpiryDate!,
          paymentDate: created.paymentDate,
          membershipFees: created.membershipFees,
          planName: created.activePlanName ?? 'Initial Plan',
        ));
      }

      return Result.success(created);
    } on PostgrestException catch (e) {
      Logger.e('SupabaseRepo', 'PostgrestException adding member', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('SupabaseRepo', 'Error adding member', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  @override
  Future<Result<Member>> updateMember(Member member) async {
    try {
      if (member.id.isEmpty) {
        return Result.failure(
          const Failure(message: 'Cannot update member with empty ID'),
        );
      }

      final payload = member.toSupabase();

      final response = await _client
          .from(_tableName)
          .update(payload)
          .eq('id', member.id)
          .select()
          .single();

      final updated = Member.fromSupabase(response);
      Logger.i('SupabaseRepo', 'Updated member: ${updated.name}');
      await AuditService.log(
        'UPDATE_MEMBER',
        'Updated ${updated.name} (id: ${updated.id}, fees: ${updated.membershipFees})',
      );

      // Auto-stack membership history entry when dates exist
      if (updated.joiningDate != null && updated.membershipExpiryDate != null) {
        await addMembershipHistory(MembershipHistory(
          id: '',
          memberId: updated.id,
          startDate: updated.joiningDate!,
          endDate: updated.membershipExpiryDate!,
          paymentDate: updated.paymentDate,
          membershipFees: updated.membershipFees,
          planName: updated.activePlanName ?? 'Membership Renewal / Update',
        ));
      }

      return Result.success(updated);
    } on PostgrestException catch (e) {
      Logger.e('SupabaseRepo', 'PostgrestException updating member', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('SupabaseRepo', 'Error updating member', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  @override
  Future<Result<List<MembershipHistory>>> fetchMembershipHistory(
    String memberId,
  ) async {
    try {
      final response = await _client
          .from('membership_history')
          .select()
          .eq('member_id', memberId)
          .order('start_date', ascending: false);

      final historyList = (response as List)
          .map((json) =>
              MembershipHistory.fromSupabase(json as Map<String, dynamic>))
          .toList();

      return Result.success(historyList);
    } catch (e) {
      Logger.e(
        'SupabaseRepo',
        'Error fetching membership history for $memberId',
        e,
      );
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  @override
  Future<Result<MembershipHistory>> addMembershipHistory(
    MembershipHistory history,
  ) async {
    try {
      final payload = history.toSupabase();
      payload.remove('id');

      final response = await _client
          .from('membership_history')
          .insert(payload)
          .select()
          .single();

      final created = MembershipHistory.fromSupabase(response);
      return Result.success(created);
    } catch (e) {
      Logger.w(
        'SupabaseRepo',
        'Could not record membership history (table may be missing)',
        e,
      );
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  @override
  Future<Result<void>> deleteMember(String id) async {
    try {
      await _client.from(_tableName).delete().eq('id', id);
      Logger.i('SupabaseRepo', 'Deleted member ID: $id');
      await AuditService.log('DELETE_MEMBER', 'Deleted member id: $id');
      return Result.success(null);
    } on PostgrestException catch (e) {
      Logger.e('SupabaseRepo', 'PostgrestException deleting member', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('SupabaseRepo', 'Error deleting member', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  @override
  Future<Result<List<Member>>> searchMembers(String query) async {
    try {
      if (query.trim().isEmpty) {
        return fetchAllMembers();
      }

      final response = await _client
          .from(_tableName)
          .select()
          .or('name.ilike.%$query%,phone_no.ilike.%$query%');

      final members = (response as List)
          .map((json) => Member.fromSupabase(json as Map<String, dynamic>))
          .toList();

      return Result.success(members);
    } on PostgrestException catch (e) {
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  @override
  Future<Result<void>> bulkUpsertMembers(List<Member> members) async {
    try {
      if (members.isEmpty) return Result.success(null);

      final payloads = members.map((m) {
        final map = m.toSupabase();
        if (m.id.isEmpty) map.remove('id');
        return map;
      }).toList();

      // Upsert in batches of 100
      const batchSize = 100;
      for (var i = 0; i < payloads.length; i += batchSize) {
        final end =
            (i + batchSize < payloads.length) ? i + batchSize : payloads.length;
        final batch = payloads.sublist(i, end);
        await _client.from(_tableName).upsert(batch, onConflict: 'sr_no');
      }

      Logger.i(
        'SupabaseRepo',
        'Bulk upserted ${members.length} members into Supabase',
      );
      return Result.success(null);
    } on PostgrestException catch (e) {
      Logger.e('SupabaseRepo', 'PostgrestException bulk upserting', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('SupabaseRepo', 'Error bulk upserting members', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }
}
