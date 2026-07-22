import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import '../features/members/data/member_supabase_repository.dart';
import '../utils/csv_importer.dart';
import '../viewmodels/member_viewmodel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CsvImportPage extends StatefulWidget {
  const CsvImportPage({super.key});

  @override
  State<CsvImportPage> createState() => _CsvImportPageState();
}

class _CsvImportPageState extends State<CsvImportPage> {
  final TextEditingController _urlController = TextEditingController(
    text: CsvImporter.defaultSheetExportUrl,
  );
  final TextEditingController _csvTextController = TextEditingController();

  bool _isImporting = false;
  int _currentProgress = 0;
  int _totalCount = 0;
  String _statusMessage = '';

  @override
  void dispose() {
    _urlController.dispose();
    _csvTextController.dispose();
    super.dispose();
  }

  Future<void> _startImportFromUrl(String url) async {
    if (url.trim().isEmpty) {
      Fluttertoast.showToast(msg: 'Please enter a valid Google Sheet URL');
      return;
    }

    setState(() {
      _isImporting = true;
      _currentProgress = 0;
      _totalCount = 0;
      _statusMessage = 'Connecting to Google Sheet...';
    });

    try {
      final repository = MemberSupabaseRepository(Supabase.instance.client);
      final count = await CsvImporter.importFromGoogleSheetUrl(
        url.trim(),
        repository,
        onProgress: (current, total) {
          if (mounted) {
            setState(() {
              _currentProgress = current;
              _totalCount = total;
              _statusMessage = 'Imported $current of $total members...';
            });
          }
        },
      );

      if (mounted) {
        final viewModel = Provider.of<MemberViewModel>(context, listen: false);
        await viewModel.reloadMembers();

        Fluttertoast.showToast(msg: 'Successfully imported $count members!');
        setState(() {
          _isImporting = false;
          _statusMessage = 'Completed! Imported $count members into Supabase.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isImporting = false;
          _statusMessage = 'Error importing: $e';
        });
        Fluttertoast.showToast(msg: 'Import failed: $e');
      }
    }
  }

  Future<void> _startImportFromText() async {
    final csvText = _csvTextController.text.trim();
    if (csvText.isEmpty) {
      Fluttertoast.showToast(msg: 'Please paste CSV content');
      return;
    }

    setState(() {
      _isImporting = true;
      _currentProgress = 0;
      _totalCount = 0;
      _statusMessage = 'Parsing CSV data...';
    });

    try {
      final repository = MemberSupabaseRepository(Supabase.instance.client);
      final count = await CsvImporter.importFromCsvString(
        csvText,
        repository,
        onProgress: (current, total) {
          if (mounted) {
            setState(() {
              _currentProgress = current;
              _totalCount = total;
              _statusMessage = 'Imported $current of $total members...';
            });
          }
        },
      );

      if (mounted) {
        final viewModel = Provider.of<MemberViewModel>(context, listen: false);
        await viewModel.reloadMembers();

        Fluttertoast.showToast(msg: 'Successfully imported $count members!');
        setState(() {
          _isImporting = false;
          _statusMessage = 'Completed! Imported $count members into Supabase.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isImporting = false;
          _statusMessage = 'Error importing CSV: $e';
        });
        Fluttertoast.showToast(msg: 'Import failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final double progress = (_totalCount > 0) ? (_currentProgress / _totalCount) : 0.0;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Import Google Sheet / CSV Data'),
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Card
            Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12.w),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.cloud_upload_outlined, color: Colors.indigo, size: 28.w),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: Text(
                          'Bulk Import Members to Supabase',
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'Import all members, joining dates, expiry dates, and dynamic plan data directly into your Supabase database.',
                    style: TextStyle(fontSize: 12.sp, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),

            // Quick Import Default Sheet Button
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.w)),
              child: Padding(
                padding: EdgeInsets.all(16.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '1-Click Google Sheet Import',
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 6.h),
                    Text(
                      'Directly import ~2,140 member records from your connected Google Sheet.',
                      style: TextStyle(fontSize: 12.sp, color: Colors.grey[600]),
                    ),
                    SizedBox(height: 12.h),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isImporting
                            ? null
                            : () => _startImportFromUrl(_urlController.text),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigo,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(vertical: 12.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.w),
                          ),
                        ),
                        icon: const Icon(Icons.download),
                        label: Text(
                          _isImporting ? 'Importing Data...' : 'Import Google Sheet Data Now',
                          style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16.h),

            // Custom Google Sheet URL Card
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.w)),
              child: Padding(
                padding: EdgeInsets.all(16.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Or Enter Custom Google Sheet Link',
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 10.h),
                    TextField(
                      controller: _urlController,
                      decoration: InputDecoration(
                        labelText: 'Google Sheet Link',
                        hintText: 'https://docs.google.com/spreadsheets/d/...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8.w),
                        ),
                        prefixIcon: const Icon(Icons.link),
                      ),
                    ),
                    SizedBox(height: 10.h),
                    OutlinedButton(
                      onPressed: _isImporting
                          ? null
                          : () => _startImportFromUrl(_urlController.text),
                      child: const Text('Import From Link'),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16.h),

            // Paste Raw CSV Card
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.w)),
              child: Padding(
                padding: EdgeInsets.all(16.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Or Paste Raw CSV Data',
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 10.h),
                    TextField(
                      controller: _csvTextController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Paste CSV rows here (Sr_No,Name,Phone_No,Start_Date...)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8.w),
                        ),
                      ),
                    ),
                    SizedBox(height: 10.h),
                    OutlinedButton(
                      onPressed: _isImporting ? null : _startImportFromText,
                      child: const Text('Import CSV Text'),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 20.h),

            // Import Progress Indicator
            if (_isImporting || _statusMessage.isNotEmpty)
              Container(
                padding: EdgeInsets.all(16.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12.w),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Import Status',
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8.h),
                    if (_isImporting) LinearProgressIndicator(value: progress > 0 ? progress : null),
                    SizedBox(height: 8.h),
                    Text(
                      _statusMessage,
                      style: TextStyle(fontSize: 12.sp, color: Colors.black87),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
