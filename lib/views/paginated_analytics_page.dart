import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as legacy_provider;
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:fluttertoast/fluttertoast.dart';
import '../viewmodels/member_viewmodel.dart';
import '../models/member.dart';

class PaginatedAnalyticsPage extends ConsumerStatefulWidget {
  const PaginatedAnalyticsPage({super.key});

  @override
  ConsumerState<PaginatedAnalyticsPage> createState() => _PaginatedAnalyticsPageState();
}

class _PaginatedAnalyticsPageState extends ConsumerState<PaginatedAnalyticsPage> {
  static final DateFormat _dateFormatter = DateFormat('d-M-yyyy');

  Timer? _debounceTimer;
  final ValueNotifier<Set<String>> _expandedIds = ValueNotifier(<String>{});

  final List<ExpiryRange> _expiryRanges = [
    const ExpiryRange('All', 1, 90),
    const ExpiryRange('1–10 days', 1, 10),
    const ExpiryRange('11–20 days', 11, 20),
    const ExpiryRange('21–30 days', 21, 30),
    const ExpiryRange('31–60 days', 31, 60),
    const ExpiryRange('61–90 days', 61, 90),
  ];

  final Map<String, int> _feePlans = {
    'Weight_Month': 600,
    'Weight_Quarterly': 1600,
    'Weight_HalfYear': 3200,
    'Weight_Yearly': 6500,
    'Cardio_Weight_Month': 800,
    'Cardio_Weight_Quarterly': 2100,
    'Cardio_Weight_HalfYear': 4400,
    'Cardio_Weight_Yearly': 8600,
  };

  bool _isSearching = false;
  final Map<String, int> _planToMonths = {
    'Weight_Month': 1,
    'Weight_Quarterly': 3,
    'Weight_HalfYear': 6,
    'Weight_Yearly': 12,
    'Cardio_Weight_Month': 1,
    'Cardio_Weight_Quarterly': 3,
    'Cardio_Weight_HalfYear': 6,
    'Cardio_Weight_Yearly': 12,
  };

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  ExpiryRange? _selectedRange;

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    _expandedIds.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _selectedRange = _expiryRanges[0];
  }

  DateTime _addMonths(DateTime date, int months) {
    var year = date.year;
    var month = date.month + months;
    var day = date.day;
    while (month > 12) {
      year += 1;
      month -= 12;
    }
    while (month < 1) {
      year -= 1;
      month += 12;
    }
    final daysInTargetMonth = DateTime(year, month + 1, 0).day;
    if (day > daysInTargetMonth) day = daysInTargetMonth;
    return DateTime(year, month, day);
  }

  Future<void> _showPaymentDialog(BuildContext context, Member member) async {
    String? currentSelection;
    for (final plan in _feePlans.keys) {
      final storedValue = member.data[plan]?.toString().trim();
      if (storedValue == _feePlans[plan]!.toString()) {
        currentSelection = plan;
        break;
      }
    }

    final today = DateTime.now();
    DateTime selectedPaymentDate = today;
    DateTime selectedStartDate = member.membershipExpiryDate != null
        ? member.membershipExpiryDate!.add(const Duration(days: 1))
        : DateTime.now();

    final defaultMonths = currentSelection != null
        ? _planToMonths[currentSelection] ?? 1
        : 1;
    DateTime selectedExpiryDate = _addMonths(
      selectedStartDate,
      defaultMonths,
    ).subtract(const Duration(days: 1));

    final monthsController = TextEditingController(
      text: defaultMonths.toString(),
    );
    final startController = TextEditingController(
      text: _dateFormatter.format(selectedStartDate),
    );
    final expiryController = TextEditingController(
      text: _dateFormatter.format(selectedExpiryDate),
    );
    final paymentDateController = TextEditingController(
      text: _dateFormatter.format(selectedPaymentDate),
    );

    bool isUpdating = false;

    void _recalculateExpiry(StateSetter setDialogState) {
      final months = int.tryParse(monthsController.text) ?? 1;
      if (months <= 0) return;
      final newExpiry = _addMonths(
        selectedStartDate,
        months,
      ).subtract(const Duration(days: 1));
      setDialogState(() {
        selectedExpiryDate = newExpiry;
        expiryController.text = _dateFormatter.format(newExpiry);
      });
    }

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) async {
            FocusManager.instance.primaryFocus?.unfocus();
          },
          child: StatefulBuilder(
            builder: (builderContext, setDialogState) {
              return AlertDialog(
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Update Payment',
                      style: TextStyle(
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      member.name,
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                contentPadding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 0),
                content: GestureDetector(
                  onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLabel('Select Membership Plan'),
                        SizedBox(height: 8.h),
                        DropdownButtonFormField<String>(
                          value: currentSelection,
                          decoration: _inputDecoration(),
                          items: _feePlans.entries.map((e) {
                            return DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                '${e.key} (₹${e.value})',
                                style: TextStyle(fontSize: 13.sp),
                              ),
                            );
                          }).toList(),
                          onChanged: (String? selectedPlan) {
                            if (selectedPlan == null) return;
                            final months = _planToMonths[selectedPlan] ?? 1;
                            setDialogState(() {
                              currentSelection = selectedPlan;
                              monthsController.text = months.toString();
                              _recalculateExpiry(setDialogState);
                            });
                          },
                        ),
                        SizedBox(height: 12.h),
                        _buildLabel('Months'),
                        SizedBox(height: 6.h),
                        TextField(
                          controller: monthsController,
                          decoration: _inputDecoration(
                            hintText: 'e.g. 1, 3, 6, 12',
                            prefixIcon: Icon(Icons.calendar_month, size: 18.w),
                          ),
                          keyboardType: TextInputType.number,
                          style: TextStyle(fontSize: 13.sp),
                          onChanged: (value) =>
                              _recalculateExpiry(setDialogState),
                        ),
                        SizedBox(height: 12.h),
                        _buildLabel('Payment Date'),
                        SizedBox(height: 4.h),
                        Text(
                          'The date when payment was received (usually today).',
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: Colors.grey[500],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        _buildDatePickerField(
                          'Payment Date',
                          selectedPaymentDate,
                          Icons.payment_outlined,
                          () async {
                            FocusManager.instance.primaryFocus?.unfocus();
                            await Future.delayed(
                              const Duration(milliseconds: 100),
                            );
                            if (!builderContext.mounted) return;
                            final date = await showDatePicker(
                              context: builderContext,
                              initialDate: selectedPaymentDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2030),
                            );
                            if (date != null && builderContext.mounted) {
                              setDialogState(() {
                                selectedPaymentDate = date;
                                paymentDateController.text = _dateFormatter
                                    .format(date);
                              });
                            }
                          },
                        ),
                        SizedBox(height: 12.h),
                        _buildLabel('Membership Period'),
                        SizedBox(height: 4.h),
                        Text(
                          'Starts the day after old expiry. Ends on the last day of the period.',
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: Colors.grey[500],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        _buildDatePickerField(
                          'Start Date',
                          selectedStartDate,
                          Icons.start,
                          () async {
                            FocusManager.instance.primaryFocus?.unfocus();
                            await Future.delayed(
                              const Duration(milliseconds: 100),
                            );
                            if (!builderContext.mounted) return;
                            final date = await showDatePicker(
                              context: builderContext,
                              initialDate: selectedStartDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2030),
                            );
                            if (date != null && builderContext.mounted) {
                              setDialogState(() {
                                selectedStartDate = date;
                                startController.text = _dateFormatter.format(
                                  date,
                                );
                                _recalculateExpiry(setDialogState);
                              });
                            }
                          },
                        ),
                        SizedBox(height: 10.h),
                        _buildDatePickerField(
                          'New Expiry Date',
                          selectedExpiryDate,
                          Icons.event_busy,
                          () async {
                            FocusManager.instance.primaryFocus?.unfocus();
                            await Future.delayed(
                              const Duration(milliseconds: 100),
                            );
                            if (!builderContext.mounted) return;
                            final date = await showDatePicker(
                              context: builderContext,
                              initialDate: selectedExpiryDate,
                              firstDate: selectedStartDate,
                              lastDate: DateTime(2030),
                            );
                            if (date != null && builderContext.mounted) {
                              setDialogState(() {
                                selectedExpiryDate = date;
                                expiryController.text = _dateFormatter.format(
                                  date,
                                );
                              });
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                actionsPadding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 16.h),
                actions: [
                  TextButton(
                    onPressed: () async {
                      FocusManager.instance.primaryFocus?.unfocus();
                      await Future.delayed(const Duration(milliseconds: 100));
                      if (dialogContext.mounted)
                        Navigator.of(dialogContext).pop(false);
                    },
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.symmetric(
                        horizontal: 20.w,
                        vertical: 10.h,
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: TextStyle(color: Colors.black87, fontSize: 13.sp),
                    ),
                  ),
                  SizedBox(width: 6.w),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isUpdating
                          ? Colors.grey[400]
                          : Colors.black87,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: EdgeInsets.symmetric(
                        horizontal: 24.w,
                        vertical: 10.h,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6.w),
                      ),
                    ),
                    onPressed: isUpdating
                        ? null
                        : () async {
                            if (currentSelection == null) {
                              _showSnackBar(
                                builderContext,
                                'Please select a membership plan',
                                isError: true,
                              );
                              return;
                            }
                            final months = int.tryParse(monthsController.text);
                            if (months == null || months <= 0) {
                              _showSnackBar(
                                builderContext,
                                'Please enter valid months',
                                isError: true,
                              );
                              return;
                            }
                            setDialogState(() => isUpdating = true);
                            try {
                              final updatedData = Map<String, dynamic>.from(
                                member.data,
                              );

                              for (final plan in _feePlans.keys) {
                                updatedData[plan] = '';
                              }
                              updatedData[currentSelection!] =
                                  _feePlans[currentSelection]!.toString();
                              updatedData['Months'] = monthsController.text;
                              updatedData['Start_Date'] = startController.text;
                              updatedData['Due_Date'] = expiryController.text;
                              updatedData['Payment_Date'] =
                                  paymentDateController.text;

                              final updatedMember = member.copyWith(
                                rawData: updatedData,
                                joiningDate: selectedStartDate,
                                membershipExpiryDate: selectedExpiryDate,
                              );

                              final viewModel = legacy_provider.Provider.of<MemberViewModel>(
                                builderContext,
                                listen: false,
                              );
                              await viewModel.updateMember(updatedMember);

                              if (builderContext.mounted) {
                                await Future.delayed(
                                  const Duration(milliseconds: 100),
                                );
                                if (dialogContext.mounted)
                                  Navigator.of(dialogContext).pop(true);
                              }
                            } catch (e) {
                              if (builderContext.mounted) {
                                setDialogState(() => isUpdating = false);
                                _showSnackBar(
                                  builderContext,
                                  'Failed to update: $e',
                                  isError: true,
                                );
                              }
                            }
                          },
                    child: isUpdating
                        ? SizedBox(
                            width: 14.w,
                            height: 14.w,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.w,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : Text('Update', style: TextStyle(fontSize: 13.sp)),
                  ),
                ],
              );
            },
          ),
        );
      },
    );

    monthsController.dispose();
    startController.dispose();
    expiryController.dispose();
    paymentDateController.dispose();

    if (result == true && mounted) {
      _showSnackBar(context, 'Payment updated successfully');
      // ✅ No reloadMembers()
    }
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.sp,
        fontWeight: FontWeight.w600,
        color: Colors.grey[700],
      ),
    );
  }

  InputDecoration _inputDecoration({String? hintText, Widget? prefixIcon}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(fontSize: 12.sp, color: Colors.grey[400]),
      prefixIcon: prefixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6.w),
        borderSide: BorderSide(color: Colors.grey[300]!),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6.w),
        borderSide: BorderSide(color: Colors.grey[300]!),
      ),
      filled: true,
      fillColor: Colors.grey[50],
      contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
    );
  }

  Widget _buildDatePickerField(
    String label,
    DateTime date,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6.w),
        child: Container(
          padding: EdgeInsets.all(10.w),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey[300]!),
            borderRadius: BorderRadius.circular(6.w),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18.w, color: Colors.grey[600]),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: Colors.grey[600],
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      _dateFormatter.format(date),
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w500,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.calendar_today_outlined,
                size: 16.w,
                color: Colors.grey[500],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(fontSize: 13.sp)),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ===== WhatsApp + SMS (RESTORED) =====

  String? _normalizePhone(String contact) {
    final digits = contact.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return null;
    return digits.length == 10 ? '91$digits' : digits;
  }

  String _buildReminderMessage(Member member) {
    final dueDate = member.membershipExpiryDate ?? DateTime.now();
    return '''Hi *${member.name}*,
This is a reminder that your Gym Membership Fee Is Due On *${_dateFormatter.format(dueDate)}*
Please Make your Payment online using the QR code or at the front desk to avoid any Interruption
In your Membership 

In Case you have already paid the fee than please Inform To the Front desk  
or If you are not coming to the gym than reply on this message 

Thank You 
LIONS GYM''';
  }

  Future<void> _sendWhatsApp(Member member) async {
    final phone = _normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, "Invalid phone number", isError: true);
      return;
    }

    final message = _buildReminderMessage(member);
    await Clipboard.setData(ClipboardData(text: message));

    // ✅ FIXED: No space in URL
    final url = Uri.parse('https://wa.me/$phone?');

    if (await canLaunchUrl(url)) {
      await launchUrl(url);
      Fluttertoast.showToast(
        msg: "💬 WhatsApp opened",
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.green,
        textColor: Colors.white,
        fontSize: 13.sp,
      );
    } else {
      _showSnackBar(context, "Could not open WhatsApp", isError: true);
    }
  }

  Future<void> _sendSms(Member member) async {
    final phone = _normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, "Invalid phone number", isError: true);
      return;
    }

    final message = _buildReminderMessage(member);
    final smsUri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': message},
    );

    if (await canLaunchUrl(smsUri)) {
      await launchUrl(smsUri);
    } else {
      _showSnackBar(context, "SMS app not found", isError: true);
    }
  }

  Widget _buildMemberCard(Member member, Set<String> expandedIds) {
    final expiryDate = member.membershipExpiryDate;
    final daysExpired = expiryDate != null
        ? DateTime.now().difference(expiryDate).inDays
        : 0;
    final isExpanded = expandedIds.contains(member.id);

    String planName = 'N/A';
    final feeCols = [
      'Weight_Month',
      'Weight_Quarterly',
      'Weight_HalfYear',
      'Weight_Yearly',
      'Cardio_Weight_Month',
      'Cardio_Weight_Quarterly',
      'Cardio_Weight_HalfYear',
      'Cardio_Weight_Yearly',
    ];
    for (var col in feeCols) {
      if (member.data.containsKey(col) &&
          member.data[col]?.toString().isNotEmpty == true &&
          member.data[col]?.toString() != '0') {
        planName = col;
        break;
      }
    }

    Widget _buildInitialsAvatar(String name) {
      return Container(
        color: Colors.red[50],
        child: Center(
          child: Text(
            name.isNotEmpty ? name[0].toUpperCase() : '?',
            style: TextStyle(
              color: Colors.red[700],
              fontWeight: FontWeight.w600,
              fontSize: 14.sp,
            ),
          ),
        ),
      );
    }

    final imageUrl = member.imageUrl;

    return Card(
      margin: EdgeInsets.only(bottom: 10.h),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () {
                final ids = {..._expandedIds.value};
                if (ids.contains(member.id)) {
                  ids.remove(member.id);
                } else {
                  ids.add(member.id);
                }
                _expandedIds.value = ids;
              },
              child: Padding(
                padding: EdgeInsets.all(12.w),
                child: Row(
                  children: [
                    SizedBox(
                      width: 60.w,
                      height: 60.w,
                      child: ClipOval(
                        child: imageUrl != null
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                maxWidthDiskCache: 200,
                                maxHeightDiskCache: 200,
                                memCacheWidth: 200,
                                memCacheHeight: 200,
                                fit: BoxFit.cover,
                                fadeInDuration: const Duration(milliseconds: 200),
                                placeholder: (context, url) =>
                                    _buildInitialsAvatar(member.name),
                                errorWidget: (context, url, error) {
                                  debugPrint(
                                    '⚠️ Failed to load analytics image: $url - Error: $error',
                                  );
                                  return _buildInitialsAvatar(member.name);
                                },
                              )
                            : Container(
                                color: Colors.red[50],
                                child: Center(
                                  child: Text(
                                    member.name.isNotEmpty
                                        ? member.name[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                      color: Colors.red[700],
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14.sp,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name,
                            style: TextStyle(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'Plan: $planName',
                            style: TextStyle(
                              fontSize: 12.sp,
                              color: Colors.grey[600],
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'Expired: $daysExpired days ago',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
                              color: Colors.red[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.payment_outlined, size: 18.w),
                          color: Colors.black54,
                          tooltip: 'Update Payment',
                          padding: EdgeInsets.zero,
                          constraints: BoxConstraints(),
                          onPressed: () => _showPaymentDialog(context, member),
                        ),
                        if (member.contactNumber.isNotEmpty) ...[
                          SizedBox(width: 6.w),
                          IconButton(
                            icon: Icon(Icons.chat, size: 18.w),
                            color: Colors.green[700],
                            tooltip: 'WhatsApp',
                            padding: EdgeInsets.zero,
                            constraints: BoxConstraints(),
                            onPressed: () => _sendWhatsApp(member),
                          ),
                          SizedBox(width: 6.w),
                          IconButton(
                            icon: Icon(Icons.message_outlined, size: 18.w),
                            color: Colors.blue[700],
                            tooltip: 'SMS',
                            padding: EdgeInsets.zero,
                            constraints: BoxConstraints(),
                            onPressed: () => _sendSms(member),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (isExpanded) ...[
              SizedBox(height: 10.h),
              Divider(color: Colors.grey[300], height: 1.h),
              SizedBox(height: 10.h),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildInfoItem(
                            'Membership Fee',
                            '₹${member.membershipFees.toStringAsFixed(0)}',
                            Colors.black87,
                          ),
                        ),
                        Expanded(
                          child: _buildInfoItem(
                            'Days Expired',
                            '$daysExpired days',
                            Colors.red[700]!,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 6.h),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInfoItem(
                            'Expired On',
                            expiryDate != null
                                ? _dateFormatter.format(expiryDate)
                                : 'N/A',
                            Colors.grey[700]!,
                          ),
                        ),
                        Expanded(
                          child: _buildInfoItem(
                            'Contact',
                            member.contactNumber.isNotEmpty
                                ? member.contactNumber
                                : 'N/A',
                            Colors.grey[700]!,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12.h),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoItem(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11.sp, color: Colors.grey[600]),
        ),
        SizedBox(height: 2.h),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(ExpiryRange range) {
    final isSelected = _selectedRange == range;
    return ChoiceChip(
      label: Text(range.label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedRange = range;
          });
          // ✅ Trigger pagination reset
          context.read<MemberViewModel>().resetExpiredPagination(
            search: _searchQuery,
            range: range,
          );
        }
      },
      labelStyle: TextStyle(
        fontSize: 11.sp,
        fontWeight: FontWeight.w500,
        color: isSelected ? Colors.white : Colors.black87,
      ),
      backgroundColor: Colors.grey[100],
      selectedColor: const Color(0xFF1E293B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20.w),
        side: BorderSide(
          color: isSelected ? const Color(0xFF1E293B) : Colors.grey[300]!,
          width: 1,
        ),
      ),
      showCheckmark: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return legacy_provider.Consumer<MemberViewModel>(
      builder: (context, viewModel, child) {
        if (!viewModel.isUploadComplete) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final filteredMembers = viewModel.getExpiredMembers(
          search: _searchQuery,
          range: _selectedRange,
        );

        return Scaffold(
          backgroundColor: Colors.grey[50],
          appBar: AppBar(
            title: _isSearching
                ? TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: TextStyle(color: Colors.black87, fontSize: 14.sp),
                    decoration: InputDecoration(
                      hintText: 'Search by name or phone...',
                      hintStyle: TextStyle(
                        color: Colors.black38,
                        fontSize: 14.sp,
                      ),
                      border: InputBorder.none,
                    ),
                    onChanged: (value) {
                      _debounceTimer?.cancel();
                      _debounceTimer = Timer(
                        const Duration(milliseconds: 300),
                        () {
                          if (mounted) {
                            final query = value.trim();
                            setState(() => _searchQuery = query);
                            // ✅ Trigger search
                            context
                                .read<MemberViewModel>()
                                .resetExpiredPagination(
                                  search: query,
                                  range: _selectedRange,
                                );
                          }
                        },
                      );
                    },
                  )
                : Text("Expired Members", style: TextStyle(fontSize: 16.sp)),
            centerTitle: false,
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(1.h),
              child: Divider(height: 1.h, thickness: 1.h, color: Colors.grey[100]),
            ),
            actions: [
              IconButton(
                icon: Icon(
                  _isSearching ? Icons.close : Icons.search,
                  size: 20.w,
                ),
                onPressed: () {
                  setState(() {
                    _isSearching = !_isSearching;
                    if (!_isSearching) {
                      _searchQuery = '';
                      _searchController.clear();
                      // ✅ Reset search
                      context.read<MemberViewModel>().resetExpiredPagination(
                        search: '',
                        range: _selectedRange,
                      );
                    }
                  });
                },
              ),
            ],
          ),
          body: Column(
            children: [
              Container(
                height: 40.h,
                color: Colors.white,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 6.h,
                  ),
                  children: [
                    for (final range in _expiryRanges)
                      Padding(
                        padding: EdgeInsets.only(right: 6.w),
                        child: _buildFilterChip(range),
                      ),
                  ],
                ),
              ),
              Container(
                color: Colors.white,
                padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, 12.h),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: Colors.red[50],
                    borderRadius: BorderRadius.circular(6.w),
                    border: Border.all(color: Colors.red[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.red[700],
                            size: 18.w,
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            'Expired: ${filteredMembers.length}',
                            style: TextStyle(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w600,
                              color: Colors.red[900],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        _selectedRange == null || _selectedRange!.label == 'All'
                            ? "Within 90 days of expiry (after 90 days = inactive)"
                            : "Showing members expired in: ${_selectedRange!.label}",
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: Colors.red[700],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: viewModel.isLoading
                    ? const Center(
                        child: CircularProgressIndicator(),
                      )
                    : filteredMembers.isEmpty
                    ? ExpressiveRefreshIndicator(
                        color: Theme.of(context).colorScheme.primary,
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                        onRefresh: () async => await viewModel.reloadMembers(),
                        child: ListView(
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.6,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.check_circle_outline,
                                      size: 56.w,
                                      color: Colors.green[300],
                                    ),
                                    SizedBox(height: 12.h),
                                    Text(
                                      'No expired members',
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        color: Colors.grey[600],
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (_searchQuery.isNotEmpty ||
                                        _selectedRange?.label != 'All') ...[
                                      SizedBox(height: 6.h),
                                      Text(
                                        'Try adjusting your filters',
                                        style: TextStyle(
                                          fontSize: 12.sp,
                                          color: Colors.grey[500],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ExpressiveRefreshIndicator(
                        color: Theme.of(context).colorScheme.primary,
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                        onRefresh: () async {
                          await viewModel.reloadMembers();
                          viewModel.resetExpiredPagination(
                            search: _searchQuery,
                            range: _selectedRange,
                          );
                        },
                        child: ValueListenableBuilder<Set<String>>(
                          valueListenable: _expandedIds,
                          builder: (_, expandedIds, __) {
                            final displayedMembers =
                                viewModel.displayedExpiredMembers;

                            return ListView.builder(
                              addAutomaticKeepAlives: false,
                              addRepaintBoundaries: true,
                              cacheExtent: 1000.0,
                              padding: EdgeInsets.all(12.w),
                              itemCount:
                                  displayedMembers.length +
                                  (viewModel.hasMoreExpiredMembers ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == displayedMembers.length) {
                                  if (viewModel.hasMoreExpiredMembers) {
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                          viewModel.loadNextExpiredPage(
                                            search: _searchQuery,
                                            range: _selectedRange,
                                          );
                                        });
                                    return Padding(
                                      padding: EdgeInsets.all(16.w),
                                      child: Center(
                                        child: const CircularProgressIndicator(),
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                }
                                return RepaintBoundary(
                                  child: _buildMemberCard(
                                    displayedMembers[index],
                                    expandedIds,
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class ExpiryRange {
  const ExpiryRange(this.label, this.minDays, this.maxDays);

  final String label;
  final int maxDays;
  final int minDays;

  @override
  bool operator ==(Object other) =>
      other is ExpiryRange &&
      label == other.label &&
      minDays == other.minDays &&
      maxDays == other.maxDays;

  @override
  int get hashCode => Object.hash(label, minDays, maxDays);

  bool includes(int daysExpired) {
    return daysExpired >= minDays && daysExpired <= maxDays;
  }
}
