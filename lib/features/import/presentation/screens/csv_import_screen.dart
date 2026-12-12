import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/app_config_service.dart';
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/utils/error_message_utils.dart';
import '../../../members/presentation/providers/member_providers.dart';
import '../../../plans/presentation/providers/plan_providers.dart';
import '../../data/csv_importer.dart';

class CsvImportScreen extends ConsumerStatefulWidget {
  const CsvImportScreen({super.key});

  @override
  ConsumerState<CsvImportScreen> createState() => _CsvImportScreenState();
}

class _CsvImportScreenState extends ConsumerState<CsvImportScreen> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _csvTextController = TextEditingController();
  bool _prefilledDefaultUrl = false;
  ProviderSubscription<AsyncValue<AppConfig>>? _appConfigSub;

  bool _isImporting = false;
  int _currentProgress = 0;
  int _totalCount = 0;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
    _appConfigSub = ref.listenManual<AsyncValue<AppConfig>>(
      appConfigProvider,
      (_, next) {
        final url = next.valueOrNull?.defaultSheetExportUrl ?? '';
        if (!_prefilledDefaultUrl &&
            _urlController.text.isEmpty &&
            url.isNotEmpty) {
          _prefilledDefaultUrl = true;
          _urlController.text = url;
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _appConfigSub?.close();
    _urlController.dispose();
    _csvTextController.dispose();
    super.dispose();
  }

  Future<void> _startImportFromUrl(String url) async {
    if (_isImporting) return;
    if (url.trim().isEmpty) {
      await Fluttertoast.showToast(msg: 'Please enter a valid Google Sheet URL');
      return;
    }

    setState(() {
      _isImporting = true;
      _currentProgress = 0;
      _totalCount = 0;
      _statusMessage = 'Connecting to Google Sheet...';
    });

    try {
      final repository = ref.read(memberRepositoryProvider);
      final plans = ref.read(plansProvider).valueOrNull;
      final count = await CsvImporter.importFromGoogleSheetUrl(
        url.trim(),
        repository,
        plans: plans,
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
        ref.invalidate(memberListProvider);
        setState(() {
          _isImporting = false;
          _statusMessage = 'Completed! Imported $count members into Supabase.';
        });
        await Fluttertoast.showToast(msg: 'Successfully imported $count members!');
      }
    } catch (e) {
      if (mounted) {
        ref.invalidate(memberListProvider);
        final msg = friendlyErrorMessage(e, tag: 'CsvImport');
        setState(() {
          _isImporting = false;
          _statusMessage = 'Error importing: $msg';
        });
        await Fluttertoast.showToast(msg: 'Import failed: $msg');
      }
    } finally {
      if (mounted && _isImporting) {
        setState(() => _isImporting = false);
      }
    }
  }

  Future<void> _startImportFromText() async {
    if (_isImporting) return;
    final csvText = _csvTextController.text.trim();
    if (csvText.isEmpty) {
      await Fluttertoast.showToast(msg: 'Please paste CSV content');
      return;
    }

    setState(() {
      _isImporting = true;
      _currentProgress = 0;
      _totalCount = 0;
      _statusMessage = 'Parsing CSV data...';
    });

    try {
      final repository = ref.read(memberRepositoryProvider);
      final plans = ref.read(plansProvider).valueOrNull;
      final count = await CsvImporter.importFromCsvString(
        csvText,
        repository,
        plans: plans,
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
        ref.invalidate(memberListProvider);
        setState(() {
          _isImporting = false;
          _statusMessage = 'Completed! Imported $count members into Supabase.';
        });
        await Fluttertoast.showToast(msg: 'Successfully imported $count members!');
      }
    } catch (e) {
      if (mounted) {
        ref.invalidate(memberListProvider);
        final msg = friendlyErrorMessage(e, tag: 'CsvImport');
        setState(() {
          _isImporting = false;
          _statusMessage = 'Error importing CSV: $msg';
        });
        await Fluttertoast.showToast(msg: 'Import failed: $msg');
      }
    } finally {
      if (mounted && _isImporting) {
        setState(() => _isImporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultSheetUrl =
        ref.watch(appConfigProvider).valueOrNull?.defaultSheetExportUrl ?? '';
    final double progress =
        (_totalCount > 0) ? (_currentProgress / _totalCount) : 0.0;

    return Scaffold(
      backgroundColor: context.appColors.background,
      appBar: AppBar(
        title: Text(
          'IMPORT SHEET / CSV',
          style: GoogleFonts.anton(
            fontSize: 20.sp,
            letterSpacing: 1.5,
            color: context.appColors.primary,
          ),
        ),
        backgroundColor: context.appColors.background,
        foregroundColor: context.appColors.primary,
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
                color: context.appColors.surfaceContainer,
                borderRadius: BorderRadius.circular(12.w),
                border: Border.all(color: context.appColors.subtleBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.cloud_upload_outlined,
                        color: context.appColors.primary,
                        size: 28.w,
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: Text(
                          'Bulk Import Members to Supabase',
                          style: GoogleFonts.inter(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.bold,
                            color: context.appColors.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'Import all members, joining dates, expiry dates, and dynamic plan data directly into your Supabase database.',
                    style: GoogleFonts.inter(
                      fontSize: 12.sp,
                      color: context.appColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),

            // Quick Import Default Sheet Button
            Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainer,
                borderRadius: BorderRadius.circular(12.w),
                border: Border.all(color: context.appColors.subtleBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '1-Click Google Sheet Import',
                    style: GoogleFonts.inter(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: context.appColors.onSurface,
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    'Directly import member records from your connected Google Sheet.',
                    style: GoogleFonts.inter(
                      fontSize: 12.sp,
                      color: context.appColors.mutedText,
                    ),
                  ),
                  SizedBox(height: 12.h),
                  TactileScale(
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isImporting
                            ? null
                            : () => _startImportFromUrl(defaultSheetUrl),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.appColors.primary,
                          foregroundColor: context.appColors.onPrimary,
                          disabledBackgroundColor:
                              context.appColors.primary.withValues(alpha: 0.3),
                          disabledForegroundColor: context.appColors.onPrimary,
                          padding: EdgeInsets.symmetric(vertical: 12.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.w),
                          ),
                        ),
                        icon: const Icon(Icons.download),
                        label: Text(
                          _isImporting
                              ? 'Importing Data...'
                              : 'Import Google Sheet Data Now',
                          style: GoogleFonts.inter(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),

            // Custom Google Sheet URL Card
            Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainer,
                borderRadius: BorderRadius.circular(12.w),
                border: Border.all(color: context.appColors.subtleBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Or Enter Custom Google Sheet Link',
                    style: GoogleFonts.inter(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: context.appColors.onSurface,
                    ),
                  ),
                  SizedBox(height: 10.h),
                  TextField(
                    controller: _urlController,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12.sp,
                      color: context.appColors.onSurface,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Google Sheet Link',
                      labelStyle: TextStyle(color: context.appColors.mutedText),
                      hintText: 'https://docs.google.com/spreadsheets/d/...',
                      hintStyle: TextStyle(color: context.appColors.mutedText),
                      filled: true,
                      fillColor: context.appColors.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.w),
                        borderSide: BorderSide(color: context.appColors.outline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.w),
                        borderSide: BorderSide(color: context.appColors.outline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.w),
                        borderSide: BorderSide(color: context.appColors.primary),
                      ),
                      prefixIcon:
                          Icon(Icons.link, color: context.appColors.primary),
                    ),
                  ),
                  SizedBox(height: 10.h),
                  TactileScale(
                    child: OutlinedButton(
                      onPressed: _isImporting
                          ? null
                          : () => _startImportFromUrl(_urlController.text),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.appColors.primary,
                        side: BorderSide(color: context.appColors.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.w),
                        ),
                      ),
                      child: const Text('Import From Link'),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),

            // Paste Raw CSV Card
            Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainer,
                borderRadius: BorderRadius.circular(12.w),
                border: Border.all(color: context.appColors.subtleBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Or Paste Raw CSV Data',
                    style: GoogleFonts.inter(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: context.appColors.onSurface,
                    ),
                  ),
                  SizedBox(height: 10.h),
                  TextField(
                    controller: _csvTextController,
                    maxLines: 4,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12.sp,
                      color: context.appColors.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Paste CSV rows here (Sr_No,Name,Phone_No,Start_Date...)',
                      hintStyle: TextStyle(color: context.appColors.mutedText),
                      filled: true,
                      fillColor: context.appColors.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.w),
                        borderSide: BorderSide(color: context.appColors.outline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.w),
                        borderSide: BorderSide(color: context.appColors.outline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.w),
                        borderSide: BorderSide(color: context.appColors.primary),
                      ),
                    ),
                  ),
                  SizedBox(height: 10.h),
                  TactileScale(
                    child: OutlinedButton(
                      onPressed: _isImporting ? null : _startImportFromText,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.appColors.primary,
                        side: BorderSide(color: context.appColors.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.w),
                        ),
                      ),
                      child: const Text('Import CSV Text'),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20.h),

            // Import Progress Indicator
            AnimatedSize(
              duration: AppMotion.duration(context, AppMotion.medium),
              curve: AppMotion.standardCurve,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: AppMotion.duration(context, AppMotion.medium),
                switchInCurve: AppMotion.standardCurve,
                switchOutCurve: AppMotion.standardCurve,
                child: (_isImporting || _statusMessage.isNotEmpty)
                    ? Container(
                        key: ValueKey(_isImporting || _statusMessage.isNotEmpty),
                        padding: EdgeInsets.all(16.w),
                        decoration: BoxDecoration(
                          color: context.appColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(12.w),
                          border: Border.all(color: context.appColors.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Import Status',
                              style: GoogleFonts.inter(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.bold,
                                color: context.appColors.primary,
                              ),
                            ),
                            SizedBox(height: 8.h),
                            if (_isImporting)
                              LinearProgressIndicator(
                                value: progress > 0 ? progress : null,
                                color: context.appColors.primary,
                                backgroundColor:
                                    context.appColors.surfaceContainerHighest,
                              ),
                            SizedBox(height: 8.h),
                            Text(
                              _statusMessage,
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 12.sp,
                                color: context.appColors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
