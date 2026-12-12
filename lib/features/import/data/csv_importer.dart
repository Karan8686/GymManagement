import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/env.dart';
import '../../../core/config/gym_plans.dart';
import '../../../core/utils/date_utils.dart';
import '../../../utils/logger.dart';
import '../../members/domain/member.dart';
import '../../members/domain/member_repository.dart';

/// Utility for parsing CSV / Google Sheets data and bulk-upserting [Member]s.
class CsvImporter {
  static const String defaultSheetExportUrl = Env.defaultSheetExportUrl;

  /// Parses CSV string into a 2D list of row strings, handling quoted cells.
  static List<List<String>> parseCsv(String csvText) {
    final List<List<String>> rows = [];
    final List<String> currentRow = [];
    final StringBuffer currentCell = StringBuffer();
    bool insideQuotes = false;

    for (int i = 0; i < csvText.length; i++) {
      final char = csvText[i];

      if (char == '"') {
        if (insideQuotes && i + 1 < csvText.length && csvText[i + 1] == '"') {
          currentCell.write('"');
          i++; // Skip escaped quote
        } else {
          insideQuotes = !insideQuotes;
        }
      } else if (char == ',' && !insideQuotes) {
        currentRow.add(currentCell.toString().trim());
        currentCell.clear();
      } else if ((char == '\n' || char == '\r') && !insideQuotes) {
        if (char == '\r' && i + 1 < csvText.length && csvText[i + 1] == '\n') {
          i++; // Skip \n after \r
        }
        currentRow.add(currentCell.toString().trim());
        currentCell.clear();
        if (currentRow.any((cell) => cell.isNotEmpty)) {
          rows.add(List.from(currentRow));
        }
        currentRow.clear();
      } else {
        currentCell.write(char);
      }
    }

    if (currentCell.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentCell.toString().trim());
      if (currentRow.any((cell) => cell.isNotEmpty)) {
        rows.add(List.from(currentRow));
      }
    }

    return rows;
  }

  /// Converts parsed CSV rows into unified [Member] domain entities.
  static List<Member> csvRowsToMembers(
    List<List<String>> csvRows, {
    List<GymPlan>? plans,
  }) {
    if (csvRows.isEmpty) return [];
    final effectivePlans = plans ?? GymPlans.all;

    final headers = csvRows[0]
        .map((h) => h.replaceFirst('\uFEFF', '').trim())
        .toList();
    final List<Member> members = [];

    int getColumnIndex(List<String> possibleNames) {
      for (final name in possibleNames) {
        final index = headers.indexWhere(
          (h) => h.toLowerCase() == name.toLowerCase().trim(),
        );
        if (index != -1) return index;
      }
      return -1;
    }

    final srNoIdx = getColumnIndex(['Sr_No', 'Sr No', 'SrNo', 'ID']);
    final nameIdx = getColumnIndex(['Name', 'Member Name', 'Full Name']);
    if (nameIdx == -1) {
      throw const FormatException('Missing required "Name" column in CSV.');
    }
    final phoneIdx =
        getColumnIndex(['Phone_No', 'Phone No', 'Contact', 'Mobile']);
    final startDateIdx =
        getColumnIndex(['Start_Date', 'Joining_Date', 'Start Date']);
    final dueDateIdx = getColumnIndex(
        ['Due_Date', 'Expiery Date', 'Expiry_Date', 'Due Date']);
    final paymentDateIdx = getColumnIndex(['Payment_Date', 'Payment Date']);
    final imageIdx = getColumnIndex(['Image', 'Image_Url', 'Photo']);

    for (int i = 1; i < csvRows.length; i++) {
      final row = csvRows[i];
      if (row.isEmpty) continue;

      String getVal(int index) {
        if (index >= 0 && index < row.length) {
          return row[index].trim();
        }
        return '';
      }

      final name = getVal(nameIdx);
      if (name.isEmpty) continue; // Skip empty rows

      final srNo = getVal(srNoIdx);
      final phone = getVal(phoneIdx);
      final startDateStr = getVal(startDateIdx);
      final dueDateStr = getVal(dueDateIdx);
      final paymentDateStr = getVal(paymentDateIdx);
      final imageUrl = getVal(imageIdx);

      final startDate = GymDateUtils.parseDate(startDateStr);
      final dueDate = GymDateUtils.parseDate(dueDateStr);
      final paymentDate = GymDateUtils.parseDate(paymentDateStr);

      // Package all columns into rawData
      final Map<String, dynamic> rawData = {};
      double fee = 0.0;

      for (int c = 0; c < headers.length && c < row.length; c++) {
        final header = headers[c];
        final val = row[c].trim();
        rawData[header] = val;

        // Try extracting fee amount from plan/fee headers if fee is 0
        final lowerHeader = header.toLowerCase();
        final isDurationColumn =
            lowerHeader == 'months' || lowerHeader == 'month';
        final isPlanOrFeeHeader = lowerHeader.contains('weight') ||
            lowerHeader.contains('cardio') ||
            lowerHeader.contains('fee') ||
            lowerHeader.contains('amount') ||
            RegExp(
              r'^(monthly|quarterly|half[_ ]?year(ly)?|yearly)$',
            ).hasMatch(lowerHeader);
        if (fee == 0.0 &&
            val.isNotEmpty &&
            !isDurationColumn &&
            isPlanOrFeeHeader) {
          final cleaned = val
              .replaceAll(',', '')
              .replaceAll(RegExp(r'^[^\d-]+|[^\d.]+$'), '')
              .trim();
          final parsedFee = double.tryParse(cleaned);
          if (parsedFee != null && parsedFee > 0) {
            fee = parsedFee;
          }
        }
      }

      final resolvedPlanKey = GymPlans.resolvePlanKey(
        rawData,
        fee,
        plans: effectivePlans,
      );
      final resolvedPlanId = resolvedPlanKey != null
          ? GymPlans.byKey(resolvedPlanKey, plans: effectivePlans)?.id
          : null;

      members.add(Member(
        id: '',
        srNo: srNo,
        name: name,
        contactNumber: phone,
        membershipFees: fee,
        admissionDate: startDate,
        joiningDate: startDate,
        membershipExpiryDate: dueDate,
        paymentDate: paymentDate,
        imageUrl: imageUrl.isNotEmpty ? imageUrl : null,
        planId: resolvedPlanId,
        rawData: Map<String, dynamic>.unmodifiable(rawData),
      ));
    }

    return members;
  }

  /// Downloads CSV from a public Google Sheet URL and imports via [repository].
  static Future<int> importFromGoogleSheetUrl(
    String sheetUrl,
    MemberRepository repository, {
    void Function(int current, int total)? onProgress,
    List<GymPlan>? plans,
  }) async {
    String csvUrl = sheetUrl;
    if (sheetUrl.contains('docs.google.com/spreadsheets')) {
      final regExp = RegExp(r'/d/([a-zA-Z0-9-_]+)');
      final match = regExp.firstMatch(sheetUrl);
      if (match != null) {
        final sheetId = match.group(1);
        final gidMatch = RegExp(r'[?#&]gid=([0-9]+)').firstMatch(sheetUrl);
        final gidSuffix = gidMatch != null ? '&gid=${gidMatch.group(1)}' : '';
        csvUrl =
            'https://docs.google.com/spreadsheets/d/$sheetId/export?format=csv$gidSuffix';
      }
    }

    final uri = Uri.tryParse(csvUrl);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw FormatException(
        'Invalid Google Sheet URL: expected http/https URL with host ($sheetUrl)',
      );
    }

    Logger.i('CsvImporter', 'Downloading CSV from: $csvUrl');
    final response =
        await http.get(uri).timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to download Google Sheet CSV (HTTP ${response.statusCode})',
      );
    }

    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (contentType.contains('text/html')) {
      throw Exception(
        'Google Sheet returned an HTML page instead of CSV. '
        'Ensure the sheet is shared as "Anyone with the link can view".',
      );
    }

    final String csvText;
    try {
      csvText = utf8.decode(response.bodyBytes);
    } on FormatException {
      throw const FormatException(
        'Downloaded Google Sheet CSV is not valid UTF-8 text.',
      );
    }
    return importFromCsvString(
      csvText,
      repository,
      onProgress: onProgress,
      plans: plans,
    );
  }

  /// Deduplicates [members] globally by trimmed `srNo` (or phone+name when
  /// `srNo` is empty and phone is non-empty), keeping the latest occurrence
  /// while preserving relative order in place.
  static List<Member> deduplicateMembers(List<Member> members) {
    final seenKeys = <String>{};
    final reversedResult = <Member>[];

    for (var i = members.length - 1; i >= 0; i--) {
      final member = members[i];
      final srKey = member.srNo.trim();
      final String? dedupKey;
      if (srKey.isNotEmpty) {
        dedupKey = 'sr:$srKey';
      } else {
        final phone = member.contactNumber.trim();
        if (phone.isNotEmpty) {
          dedupKey = 'pn:$phone|${member.name.trim().toLowerCase()}';
        } else {
          dedupKey = null;
        }
      }

      if (dedupKey == null || seenKeys.add(dedupKey)) {
        reversedResult.add(member);
      }
    }

    return reversedResult.reversed.toList();
  }

  /// Imports members from raw CSV text via [repository] in batches.
  static Future<int> importFromCsvString(
    String csvText,
    MemberRepository repository, {
    void Function(int current, int total)? onProgress,
    List<GymPlan>? plans,
  }) async {
    final csvRows = parseCsv(csvText);
    final parsedMembers = csvRowsToMembers(csvRows, plans: plans);
    final members = deduplicateMembers(parsedMembers);

    if (members.isEmpty) return 0;

    const batchSize = 100;
    final totalBatches = (members.length / batchSize).ceil();
    int importedCount = 0;

    for (int i = 0; i < members.length; i += batchSize) {
      final batchNumber = (i ~/ batchSize) + 1;
      final end =
          (i + batchSize < members.length) ? i + batchSize : members.length;
      final batch = members.sublist(i, end);

      final result = await repository.bulkUpsertMembers(batch);
      if (result.isFailure) {
        final failure = result.failureOrNull;
        final reason = failure?.message ?? 'Failed to import batch';
        Logger.e(
          'CsvImporter',
          'Batch $batchNumber/$totalBatches failed after $importedCount/${members.length} members',
          failure,
        );
        throw Exception(
          'Import failed on batch $batchNumber/$totalBatches '
          '($importedCount of ${members.length} members already imported): $reason',
        );
      } else {
        importedCount += batch.length;
      }

      onProgress?.call(importedCount, members.length);
    }

    Logger.i('CsvImporter', 'Successfully imported $importedCount members');
    return importedCount;
  }
}
