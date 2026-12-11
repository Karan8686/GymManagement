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
  static const String _listColumns =
      'id, sr_no, name, phone_no, membership_fees, start_date, due_date, payment_date, image_url, plan_id, created_at';

  MemberSupabaseRepository(this._client);

  @override
  Future<Result<List<Member>>> fetchAllMembers() async {
    try {
      Logger.d('SupabaseRepo', 'Fetching all members from $_tableName');
      const pageSize = 1000;
      final members = <Member>[];
      var from = 0;

      while (true) {
        final response = await _client
            .from(_tableName)
            .select(_listColumns)
            .order('created_at', ascending: false)
            .order('id', ascending: true)
            .range(from, from + pageSize - 1);

        final page = (response as List)
            .map((json) => Member.fromSupabase(json as Map<String, dynamic>))
            .toList();
        members.addAll(page);

        if (page.length < pageSize) {
          break;
        }
        from += pageSize;
      }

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
  Future<Result<Member>> fetchMemberById(String id) async {
    try {
      final response = await _client
          .from(_tableName)
          .select()
          .eq('id', id)
          .single();
      return Result.success(Member.fromSupabase(response));
    } on PostgrestException catch (e) {
      Logger.e('SupabaseRepo', 'PostgrestException fetching member $id', e);
      return Result.failure(Failure(
        message: e.message,
        code: e.code,
        originalException: e,
      ));
    } catch (e) {
      Logger.e('SupabaseRepo', 'Unexpected error fetching member $id', e);
      return Result.failure(Failure(
        message: e.toString(),
        originalException: e,
      ));
    }
  }

  Map<String, dynamic> _unwrapRpcRow(dynamic response) {
    if (response is List && response.isNotEmpty) {
      return Map<String, dynamic>.from(response.first as Map);
    }
    return Map<String, dynamic>.from(response as Map);
  }

  @override
  Future<Result<Member>> addMember(Member member, {String? planName}) async {
    try {
      final startDate = member.joiningDate ?? member.admissionDate;
      final effectivePlanName = (planName != null && planName.isNotEmpty)
          ? planName
          : (member.activePlanName ?? 'Initial Plan');
      try {
        final rpcResponse = await _client.rpc(
          'create_member_with_history',
          params: {
            'p_sr_no': member.srNo.trim().isEmpty ? null : member.srNo.trim(),
            'p_name': member.name,
            'p_phone_no': member.contactNumber,
            'p_membership_fees': member.membershipFees,
            'p_start_date': startDate?.toIso8601String(),
            'p_due_date': member.membershipExpiryDate?.toIso8601String(),
            'p_payment_date': member.paymentDate?.toIso8601String(),
            'p_image_url': member.imageUrl,
            'p_raw_data': member.rawData,
            'p_plan_name': effectivePlanName,
            if (member.id.isNotEmpty) 'p_id': member.id,
            if (member.planId != null && member.planId!.isNotEmpty)
              'p_plan_id': member.planId,
          },
        );
        final created = Member.fromSupabase(_unwrapRpcRow(rpcResponse));
        Logger.i(
          'SupabaseRepo',
          'Added member via RPC: ${created.name} (${created.id})',
        );
        await AuditService.log(
          'ADD_MEMBER',
          'Added ${created.name} (id: ${created.id}, fees: ${created.membershipFees})',
        );
        return Result.success(created);
      } on PostgrestException catch (e) {
        if (e.code != 'PGRST202') rethrow;
        Logger.w(
          'SupabaseRepo',
          'create_member_with_history RPC not found (PGRST202); falling back to 2-step insert',
        );
      }

      final payload = member.toSupabase();
      if (member.id.isEmpty) {
        payload.remove('id');
      }

      final response = await _client
          .from(_tableName)
          .insert(payload)
          .select()
          .single();

      final created = Member.fromSupabase(response);
      Logger.i('SupabaseRepo', 'Added member: ${created.name} (${created.id})');

      if (created.joiningDate != null && created.membershipExpiryDate != null) {
        final historyResult = await addMembershipHistory(MembershipHistory(
          id: '',
          memberId: created.id,
          startDate: created.joiningDate!,
          endDate: created.membershipExpiryDate!,
          paymentDate: created.paymentDate,
          membershipFees: created.membershipFees,
          planName: effectivePlanName,
          planId: created.planId,
        ));
        if (historyResult.isFailure) {
          // Compensating delete so fallback never leaves a member without history.
          try {
            await _client.from(_tableName).delete().eq('id', created.id);
          } catch (cleanupErr) {
            Logger.w(
              'SupabaseRepo',
              'Failed compensating delete for ${created.id}',
              cleanupErr,
            );
          }
          return Result.failure(
            historyResult.failureOrNull ??
                const Failure(message: 'Failed to record initial membership history'),
          );
        }
      }

      await AuditService.log(
        'ADD_MEMBER',
        'Added ${created.name} (id: ${created.id}, fees: ${created.membershipFees})',
      );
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
  Future<Result<Member>> updateMember(
    Member member, {
    bool recordHistory = false,
    String? planName,
  }) async {
    try {
      if (member.id.isEmpty) {
        return const Result.failure(
          Failure(message: 'Cannot update member with empty ID'),
        );
      }

      if (recordHistory &&
          member.joiningDate != null &&
          member.membershipExpiryDate != null) {
        try {
          final rpcResponse = await _client.rpc(
            'renew_member',
            params: {
              'p_member_id': member.id,
              'p_start_date': member.joiningDate!.toIso8601String(),
              'p_due_date': member.membershipExpiryDate!.toIso8601String(),
              'p_payment_date': member.paymentDate?.toIso8601String(),
              'p_membership_fees': member.membershipFees,
              'p_plan_name':
                  planName ?? member.activePlanName ?? 'Membership Renewal',
              'p_raw_data': member.rawData,
              if (member.planId != null && member.planId!.isNotEmpty)
                'p_plan_id': member.planId,
            },
          );
          final updated = Member.fromSupabase(_unwrapRpcRow(rpcResponse));
          Logger.i('SupabaseRepo', 'Renewed member via RPC: ${updated.name}');
          await AuditService.log(
            'UPDATE_MEMBER',
            'Renewed ${updated.name} (id: ${updated.id}, fees: ${updated.membershipFees})',
          );
          return Result.success(updated);
        } on PostgrestException catch (e) {
          if (e.code != 'PGRST202') rethrow;
          Logger.w(
            'SupabaseRepo',
            'renew_member RPC not found (PGRST202); falling back to 2-step update',
          );
        }
      } else {
        try {
          final startDate = member.joiningDate ?? member.admissionDate;
          final rpcResponse = await _client.rpc(
            'update_member_with_history_sync',
            params: {
              'p_member_id': member.id,
              'p_sr_no': member.srNo.trim().isEmpty ? null : member.srNo.trim(),
              'p_name': member.name,
              'p_phone_no': member.contactNumber,
              'p_membership_fees': member.membershipFees,
              'p_start_date': startDate?.toIso8601String(),
              'p_due_date': member.membershipExpiryDate?.toIso8601String(),
              'p_payment_date': member.paymentDate?.toIso8601String(),
              'p_image_url': member.imageUrl,
              'p_raw_data': member.rawData,
              'p_plan_name': planName ?? member.activePlanName,
              if (member.planId != null && member.planId!.isNotEmpty)
                'p_plan_id': member.planId,
            },
          );
          final updated = Member.fromSupabase(_unwrapRpcRow(rpcResponse));
          Logger.i('SupabaseRepo', 'Updated member via RPC: ${updated.name}');
          await AuditService.log(
            'UPDATE_MEMBER',
            'Updated ${updated.name} (id: ${updated.id}, fees: ${updated.membershipFees})',
          );
          return Result.success(updated);
        } on PostgrestException catch (e) {
          if (e.code != 'PGRST202') rethrow;
          Logger.w(
            'SupabaseRepo',
            'update_member_with_history_sync RPC not found (PGRST202); falling back to 2-step update',
          );
        }
      }

      final previousRow = await _client
          .from(_tableName)
          .select()
          .eq('id', member.id)
          .maybeSingle();

      final payload = member.toSupabase();

      final response = await _client
          .from(_tableName)
          .update(payload)
          .eq('id', member.id)
          .select()
          .single();

      final updated = Member.fromSupabase(response);
      Logger.i('SupabaseRepo', 'Updated member: ${updated.name}');

      if (recordHistory &&
          updated.joiningDate != null &&
          updated.membershipExpiryDate != null) {
        final historyResult = await addMembershipHistory(MembershipHistory(
          id: '',
          memberId: updated.id,
          startDate: updated.joiningDate!,
          endDate: updated.membershipExpiryDate!,
          paymentDate: updated.paymentDate,
          membershipFees: updated.membershipFees,
          planName: planName ?? updated.activePlanName ?? 'Membership Renewal',
          planId: updated.planId,
        ));
        if (historyResult.isFailure) {
          await _rollbackMemberUpdate(member.id, previousRow);
          return Result.failure(
            historyResult.failureOrNull ??
                const Failure(message: 'Failed to record renewal membership history'),
          );
        }
      } else {
        final syncResult =
            await _syncLatestMembershipHistory(updated, planName: planName);
        if (syncResult.isFailure) {
          await _rollbackMemberUpdate(member.id, previousRow);
          return Result.failure(syncResult.failureOrNull!);
        }
      }

      await AuditService.log(
        'UPDATE_MEMBER',
        'Updated ${updated.name} (id: ${updated.id}, fees: ${updated.membershipFees})',
      );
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

  Future<void> _rollbackMemberUpdate(
    String memberId,
    Map<String, dynamic>? previousRow,
  ) async {
    if (previousRow == null) return;
    try {
      final restorePayload = Map<String, dynamic>.from(previousRow)
        ..remove('id')
        ..remove('created_at')
        ..remove('updated_at');
      await _client
          .from(_tableName)
          .update(restorePayload)
          .eq('id', memberId);
    } catch (rollbackErr) {
      Logger.w(
        'SupabaseRepo',
        'Failed compensating rollback for member $memberId',
        rollbackErr,
      );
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
          .order('start_date', ascending: false)
          .order('created_at', ascending: false)
          .limit(200);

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

  Future<Result<void>> _syncLatestMembershipHistory(
    Member updated, {
    String? planName,
  }) async {
    try {
      final rows = await _client
          .from('membership_history')
          .select('id')
          .eq('member_id', updated.id)
          .order('created_at', ascending: false)
          .order('start_date', ascending: false)
          .limit(1);

      if ((rows as List).isEmpty) return const Result.success(null);
      final latestId = rows.first['id']?.toString();
      if (latestId == null || latestId.isEmpty) {
        return const Result.success(null);
      }

      final patch = <String, dynamic>{
        'membership_fees': updated.membershipFees,
        'payment_date': updated.paymentDate?.toIso8601String(),
        if (updated.joiningDate != null)
          'start_date': updated.joiningDate!.toIso8601String(),
        if (updated.membershipExpiryDate != null)
          'end_date': updated.membershipExpiryDate!.toIso8601String(),
        if (planName != null && planName.isNotEmpty)
          'plan_name': planName
        else if (updated.activePlanName != null)
          'plan_name': updated.activePlanName,
        if (updated.planId != null && updated.planId!.isNotEmpty)
          'plan_id': updated.planId,
      };

      await _client
          .from('membership_history')
          .update(patch)
          .eq('id', latestId);
      return const Result.success(null);
    } catch (e) {
      Logger.w(
        'SupabaseRepo',
        'Could not sync latest membership_history for ${updated.id}',
        e,
      );
      return Result.failure(Failure(
        message: 'Failed to sync latest membership history: $e',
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
      return const Result.success(null);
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
  Future<Result<void>> bulkUpsertMembers(List<Member> members) async {
    try {
      if (members.isEmpty) return const Result.success(null);

      final dedupedWithSrNo = <String, Map<String, dynamic>>{};
      final withoutSrNo = <Map<String, dynamic>>[];

      for (final m in members) {
        final map = m.toSupabase();
        if (m.id.isEmpty) map.remove('id');
        final trimmedSrNo = m.srNo.trim();
        if (trimmedSrNo.isNotEmpty) {
          dedupedWithSrNo[trimmedSrNo] = map;
        } else {
          withoutSrNo.add(map);
        }
      }

      final withSrNo = dedupedWithSrNo.values.toList();
      final combined = [...withSrNo, ...withoutSrNo];

      const batchSize = 100;

      try {
        for (var i = 0; i < combined.length; i += batchSize) {
          final end =
              (i + batchSize < combined.length) ? i + batchSize : combined.length;
          await _client.rpc(
            'bulk_upsert_members',
            params: {'p_members': combined.sublist(i, end)},
          );
        }
        Logger.i(
          'SupabaseRepo',
          'Bulk upserted ${combined.length} members via RPC',
        );
        await AuditService.log(
          'BULK_UPSERT',
          'Bulk upserted ${combined.length} members',
        );
        return const Result.success(null);
      } on PostgrestException catch (e) {
        if (e.code != 'PGRST202') rethrow;
        Logger.w(
          'SupabaseRepo',
          'bulk_upsert_members RPC not found (PGRST202); falling back to batch upsert/insert',
        );
      }

      for (var i = 0; i < withSrNo.length; i += batchSize) {
        final end =
            (i + batchSize < withSrNo.length) ? i + batchSize : withSrNo.length;
        await _client
            .from(_tableName)
            .upsert(withSrNo.sublist(i, end), onConflict: 'sr_no');
      }

      for (var i = 0; i < withoutSrNo.length; i += batchSize) {
        final end = (i + batchSize < withoutSrNo.length)
            ? i + batchSize
            : withoutSrNo.length;
        await _client
            .from(_tableName)
            .insert(withoutSrNo.sublist(i, end));
      }

      Logger.i(
        'SupabaseRepo',
        'Bulk upserted ${members.length} members into Supabase',
      );
      await AuditService.log(
        'BULK_UPSERT',
        'Bulk upserted ${members.length} members',
      );
      return const Result.success(null);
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
