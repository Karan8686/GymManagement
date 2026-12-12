import 'package:classes/core/config/gym_plans.dart';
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
  Future<Result<Member>> fetchMemberById(String id) async {
    for (final m in stored) {
      if (m.id == id) return Result.success(m);
    }
    return const Result.failure(Failure(message: 'Not found'));
  }

  @override
  Future<Result<Member>> addMember(Member member, {String? planName}) async =>
      Result.success(member);

  @override
  Future<Result<Member>> updateMember(
    Member member, {
    bool recordHistory = false,
    String? planName,
  }) async =>
      Result.success(member);

  @override
  Future<Result<void>> deleteMember(String id) async =>
      const Result.success(null);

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

    test('throws FormatException when required Name column is missing', () {
      const csv = 'Sr_No,Phone_No\n10,9876543210\n';
      final rows = CsvImporter.parseCsv(csv);

      expect(
        () => CsvImporter.csvRowsToMembers(rows),
        throwsFormatException,
      );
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

    test('throws Exception when bulkUpsertMembers fails', () async {
      final repo = _FakeMemberRepository()..failBulkUpsert = true;
      const csv = 'Sr_No,Name,Phone_No\n1,Test User,9876543210\n';

      await expectLater(
        CsvImporter.importFromCsvString(csv, repo),
        throwsException,
      );
      expect(repo.stored, isEmpty);
    });

    test('strips UTF-8 BOM from first header and ignores Months column for fee', () {
      const csv = '\uFEFFSr_No,Name,Phone_No,Months,Weight_Quarterly\n'
          '10,Aarav,9876543210,3,1600\n';
      final rows = CsvImporter.parseCsv(csv);
      final members = CsvImporter.csvRowsToMembers(rows);

      expect(members, hasLength(1));
      expect(members.first.srNo, '10');
      expect(members.first.name, 'Aarav');
      expect(members.first.membershipFees, 1600.0);
    });

    test('handles UTF-8 BOM on Name column and case-insensitive plan headers', () {
      const csv = '\uFEFFName,Phone_No,cardio_weight_month\n'
          'Riya,9876543211,800\n';
      final rows = CsvImporter.parseCsv(csv);
      final members = CsvImporter.csvRowsToMembers(rows);

      expect(members, hasLength(1));
      expect(members.first.name, 'Riya');
      expect(members.first.membershipFees, 800.0);
    });

    test('parses currency symbols and commas in plan fee columns', () {
      const csv = 'Sr_No,Name,Phone_No,Weight_Month\n'
          '1,Karan,9876543210,"₹1,200"\n'
          '2,Neha,9876543211,"Rs. 1,500.50"\n'
          '3,Vikram,9876543212,-500\n';

      final rows = CsvImporter.parseCsv(csv);
      final members = CsvImporter.csvRowsToMembers(rows);

      expect(members, hasLength(3));
      expect(members[0].membershipFees, 1200.0);
      expect(members[1].membershipFees, 1500.5);
      expect(members[2].membershipFees, 0.0);
    });

    test('resolves planId when matching plans are provided', () {
      const csv = 'Sr_No,Name,Phone_No,Weight_Month\n'
          '10,Rahul,9876543210,600\n';
      const plans = [
        GymPlan(
          id: 'plan-uuid-1',
          key: 'Weight_Month',
          label: 'Weight Monthly',
          category: 'Weight',
          fee: 600,
          months: 1,
        ),
      ];

      final rows = CsvImporter.parseCsv(csv);
      final members = CsvImporter.csvRowsToMembers(rows, plans: plans);

      expect(members, hasLength(1));
      expect(members.first.planId, 'plan-uuid-1');
    });
  });

  group('CsvImporter.deduplicateMembers', () {
    test('preserves relative order of rows without srNo and keeps latest', () {
      final members = [
        const Member(id: '1', srNo: '10', name: 'A Old', contactNumber: '111', membershipFees: 600),
        const Member(id: '2', srNo: '', name: 'NoSr First', contactNumber: '', membershipFees: 600),
        const Member(id: '3', srNo: '20', name: 'B', contactNumber: '222', membershipFees: 600),
        const Member(id: '4', srNo: '', name: 'NoSr Phone', contactNumber: '999', membershipFees: 600),
        const Member(id: '5', srNo: '10', name: 'A New', contactNumber: '111', membershipFees: 600),
        const Member(id: '6', srNo: '', name: 'NoSr Phone', contactNumber: '999', membershipFees: 600),
        const Member(id: '7', srNo: '', name: 'NoSr Last', contactNumber: '', membershipFees: 600),
      ];

      final deduped = CsvImporter.deduplicateMembers(members);

      expect(
        deduped.map((m) => m.id).toList(),
        ['2', '3', '5', '6', '7'],
      );
    });
  });
}
