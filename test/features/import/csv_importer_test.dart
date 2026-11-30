import 'package:classes/core/supabase/result.dart';
import 'package:classes/features/import/data/csv_importer.dart';
import 'package:classes/features/members/domain/member.dart';
import 'package:classes/features/members/domain/member_repository.dart';
import 'package:classes/features/members/domain/membership_history.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeMemberRepository implements MemberRepository {
  final List<Member> stored = [];
  final List<List<Member>> bulkBatches = [];
  bool failBulkUpsert = false;

  @override
  Future<Result<void>> bulkUpsertMembers(List<Member> members) async {
    if (failBulkUpsert) {
      return const Result.failure(Failure(message: 'Simulated upsert error'));
    }
    bulkBatches.add(List.of(members));
    stored.addAll(members);
    return const Result.success(null);
  }

  @override
  Future<Result<List<Member>>> fetchAllMembers() async =>
      Result.success(List.of(stored));

  @override
  Stream<List<Member>> streamMembers() => Stream.value(List.of(stored));

  @override
  Future<Result<Member>> addMember(Member member) async =>
      Result.success(member);

  @override
  Future<Result<Member>> updateMember(Member member) async =>
      Result.success(member);

  @override
  Future<Result<void>> deleteMember(String id) async =>
      const Result.success(null);

  @override
  Future<Result<List<Member>>> searchMembers(String query) async =>
      Result.success(List.of(stored));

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
  group('CsvImporter.parseCsv', () {
    test('parses quoted fields, escaped quotes, CRLF, and skips blank rows', () {
      const csv = 'Sr_No,Name,Notes\r\n'
          '1,"Sharma, Rahul","He said ""Hi"""\r\n'
          ',,\r\n'
          '2,Amit,Regular\n';

      final rows = CsvImporter.parseCsv(csv);

      expect(rows, hasLength(3));
      expect(rows[0], ['Sr_No', 'Name', 'Notes']);
      expect(rows[1], ['1', 'Sharma, Rahul', 'He said "Hi"']);
      expect(rows[2], ['2', 'Amit', 'Regular']);
    });
  });

  group('CsvImporter.csvRowsToMembers', () {
    test('maps headers, parses dates, extracts plan fee, and skips empty names', () {
      const csv = 'Sr_No,Name,Phone_No,Start_Date,Due_Date,Payment_Date,Weight_Month,Image\n'
          '10,Rahul,9876543210,1-2-2026,1-3-2026,2026-02-01,600,https://example.com/a.jpg\n'
          '11,,9999999999,1-2-2026,1-3-2026,,600,\n';

      final rows = CsvImporter.parseCsv(csv);
      final members = CsvImporter.csvRowsToMembers(rows);

      expect(members, hasLength(1));
      final m = members.first;
      expect(m.srNo, '10');
      expect(m.name, 'Rahul');
      expect(m.contactNumber, '9876543210');
      expect(m.joiningDate, DateTime(2026, 2, 1));
      expect(m.membershipExpiryDate, DateTime(2026, 3, 1));
      expect(m.paymentDate, DateTime(2026, 2, 1));
      expect(m.membershipFees, 600.0);
      expect(m.imageUrl, 'https://example.com/a.jpg');
      expect(m.rawData['Weight_Month'], '600');
    });
  });

  group('CsvImporter.importFromCsvString', () {
    test('imports members in batches of 100 via repository and reports progress', () async {
      final repo = _FakeMemberRepository();
      final buffer = StringBuffer('Sr_No,Name,Phone_No,Weight_Month\n');
      for (var i = 1; i <= 105; i++) {
        buffer.writeln('$i,Member $i,9000000$i,600');
      }

      final progressUpdates = <(int, int)>[];
      final count = await CsvImporter.importFromCsvString(
        buffer.toString(),
        repo,
        onProgress: (current, total) => progressUpdates.add((current, total)),
      );

      expect(count, 105);
      expect(repo.stored, hasLength(105));
      expect(repo.bulkBatches, hasLength(2));
      expect(repo.bulkBatches[0], hasLength(100));
      expect(repo.bulkBatches[1], hasLength(5));
      expect(progressUpdates, [(100, 105), (105, 105)]);
    });

    test('returns 0 when bulkUpsertMembers fails', () async {
      final repo = _FakeMemberRepository()..failBulkUpsert = true;
      const csv = 'Sr_No,Name,Phone_No\n1,Test User,9876543210\n';

      final count = await CsvImporter.importFromCsvString(csv, repo);

      expect(count, 0);
      expect(repo.stored, isEmpty);
    });
  });
}
