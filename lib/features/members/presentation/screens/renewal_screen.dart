import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../../core/utils/date_utils.dart';
import '../../domain/member.dart';
import '../providers/member_providers.dart';
import '../widgets/plan_selector.dart';
import '../widgets/status_badge.dart';

class RenewalScreen extends ConsumerStatefulWidget {
  const RenewalScreen({super.key, required this.member});

  final Member member;

  @override
  ConsumerState<RenewalScreen> createState() => _RenewalScreenState();
}

class _RenewalScreenState extends ConsumerState<RenewalScreen> {
  String? _selectedPlanKey;
  late DateTime _selectedPaymentDate;
  late DateTime _selectedStartDate;
  late DateTime _selectedExpiryDate;
  bool _isUpdating = false;
  bool _markAsPaid = true;

  @override
  void initState() {
    super.initState();
    _selectedPlanKey = GymPlans.resolvePlanKey(
          widget.member.rawData,
          widget.member.membershipFees,
        ) ??
        GymPlans.all.first.key;

    _selectedPaymentDate = DateTime.now();
    _selectedStartDate = widget.member.membershipExpiryDate != null
        ? widget.member.membershipExpiryDate!.add(const Duration(days: 1))
        : DateTime.now();

    _recalculateExpiry(notify: false);
  }

  void _recalculateExpiry({bool notify = true}) {
    if (_selectedPlanKey == null) return;
    final months = GymPlans.byKey(_selectedPlanKey!)?.months ?? 1;
    final calculated = GymDateUtils.addMonths(_selectedStartDate, months)
        .subtract(const Duration(days: 1));
    if (notify) {
      setState(() {
        _selectedExpiryDate = calculated;
      });
    } else {
      _selectedExpiryDate = calculated;
    }
  }

  Widget _buildInitialsAvatar(String name, bool isExpired) {
    final initials = name
        .split(' ')
        .map((e) => e.isNotEmpty ? e[0] : '')
        .take(2)
        .join()
        .toUpperCase();
    return Container(
      color: isExpired ? const Color(0xFF3A1F1F) : const Color(0xFF1F3A22),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            color: isExpired ? AppTheme.error : AppTheme.primary,
            fontWeight: FontWeight.w600,
            fontSize: 16.sp,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Future<void> _selectDate(
    BuildContext context,
    DateTime initial,
    ValueChanged<DateTime> onPicked, {
    DateTime? firstDate,
  }) async {
    FocusScope.of(context).unfocus();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppTheme.primary,
              onPrimary: AppTheme.onPrimary,
              surface: AppTheme.surfaceContainerLow,
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (date != null) {
      onPicked(date);
    }
  }

  Future<void> _confirmRenewal() async {
    if (_selectedPlanKey == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a membership plan'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final plan = GymPlans.byKey(_selectedPlanKey!)!;
    setState(() => _isUpdating = true);

    final updatedData = Map<String, dynamic>.from(widget.member.rawData);
    for (final key in GymPlans.keys) {
      updatedData[key] = '';
    }
    updatedData[_selectedPlanKey!] = plan.fee.toInt().toString();
    updatedData['Months'] = plan.months.toString();
    updatedData['Start_Date'] = GymDateUtils.formatDisplayDate(_selectedStartDate);
    updatedData['Due_Date'] = GymDateUtils.formatDisplayDate(_selectedExpiryDate);
    updatedData['Payment_Date'] = _markAsPaid
        ? GymDateUtils.formatDisplayDate(_selectedPaymentDate)
        : '';

    final updatedMember = widget.member.copyWith(
      rawData: updatedData,
      joiningDate: _selectedStartDate,
      membershipExpiryDate: _selectedExpiryDate,
      membershipFees: plan.fee,
      clearPaymentDate: !_markAsPaid,
      paymentDate: _markAsPaid ? _selectedPaymentDate : null,
    );

    final result = await ref
        .read(memberListProvider.notifier)
        .updateMember(updatedMember);

    if (!mounted) return;

    result.when(
      success: (_) {
        ref.invalidate(membershipHistoryProvider(widget.member.id));
        Navigator.of(context).pop(true);
      },
      failure: (f) {
        setState(() => _isUpdating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to renew membership: ${f.message}'),
            backgroundColor: Colors.red,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final srDisplay = widget.member.srNo.isNotEmpty
        ? widget.member.srNo
        : (widget.member.id.length > 8
            ? widget.member.id.substring(0, 8)
            : widget.member.id);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'RENEW MEMBERSHIP',
          style: GoogleFonts.anton(
            letterSpacing: 1.5,
            fontSize: 18.sp,
            color: AppTheme.primary,
          ),
        ),
      ),
      body: _isUpdating
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceContainerLow,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.04),
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(8.w),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 54.w,
                          height: 54.w,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4.w),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                              width: 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3.w),
                            child: widget.member.imageUrl != null
                                ? CachedNetworkImage(
                                    imageUrl: widget.member.imageUrl!,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) =>
                                        _buildInitialsAvatar(
                                      widget.member.name,
                                      false,
                                    ),
                                    errorWidget: (context, url, error) =>
                                        _buildInitialsAvatar(
                                      widget.member.name,
                                      false,
                                    ),
                                  )
                                : _buildInitialsAvatar(
                                    widget.member.name,
                                    false,
                                  ),
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.member.name.toUpperCase(),
                                      style: GoogleFonts.anton(
                                        fontSize: 18.sp,
                                        color: Colors.white,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                  StatusBadge(
                                    status: widget.member.status,
                                    compact: true,
                                  ),
                                ],
                              ),
                              SizedBox(height: 4.h),
                              Row(
                                children: [
                                  Text(
                                    'SR NO: $srDisplay',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 11.sp,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (widget.member.membershipExpiryDate != null)
                                    Text(
                                      'EXPIRY: ${GymDateUtils.formatDisplayDate(widget.member.membershipExpiryDate!)}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 11.sp,
                                        color: widget
                                                .member.membershipExpiryDate!
                                                .isBefore(DateTime.now())
                                            ? AppTheme.error
                                            : AppTheme.primary,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20.h),
                  _buildSectionTitle('SELECT PLAN'),
                  SizedBox(height: 8.h),
                  PlanSelector(
                    selectedPlanKey: _selectedPlanKey,
                    onPlanSelected: (planKey, fee, months) {
                      setState(() {
                        _selectedPlanKey = planKey;
                        _recalculateExpiry(notify: false);
                      });
                    },
                  ),
                  SizedBox(height: 20.h),
                  _buildSectionTitle('DATES'),
                  SizedBox(height: 8.h),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSectionTitle('MARK AS PAID'),
                      Switch(
                        value: _markAsPaid,
                        onChanged: (val) {
                          setState(() {
                            _markAsPaid = val;
                          });
                        },
                        activeThumbColor: AppTheme.primary,
                        activeTrackColor: const Color(0xFF1E2600),
                        inactiveThumbColor: AppTheme.mutedText,
                        inactiveTrackColor: AppTheme.surfaceContainerLow,
                      ),
                    ],
                  ),
                  SizedBox(height: 8.h),
                  Row(
                    children: [
                      if (_markAsPaid) ...[
                        Expanded(
                          child: _buildDatePickerTile(
                            'Payment Date',
                            _selectedPaymentDate,
                            Icons.payment_outlined,
                            () => _selectDate(
                              context,
                              _selectedPaymentDate,
                              (date) =>
                                  setState(() => _selectedPaymentDate = date),
                            ),
                          ),
                        ),
                        SizedBox(width: 10.w),
                      ],
                      Expanded(
                        child: _buildDatePickerTile(
                          'Start Date',
                          _selectedStartDate,
                          Icons.start,
                          () => _selectDate(
                            context,
                            _selectedStartDate,
                            (date) {
                              setState(() {
                                _selectedStartDate = date;
                                _recalculateExpiry(notify: false);
                              });
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 24.h),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(16.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111700),
                      border: Border.all(
                        color: AppTheme.primary.withValues(alpha: 0.3),
                        width: 1.2,
                      ),
                      borderRadius: BorderRadius.circular(8.w),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'NEW EXPIRY DATE',
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: AppTheme.mutedText,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          GymDateUtils.formatDisplayDate(_selectedExpiryDate),
                          style: GoogleFonts.anton(
                            fontSize: 26.sp,
                            color: AppTheme.primary,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 30.h),
                  SizedBox(
                    width: double.infinity,
                    height: 52.h,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: AppTheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.w),
                        ),
                        elevation: 0,
                      ),
                      onPressed: _confirmRenewal,
                      child: Text(
                        'CONFIRM RENEWAL',
                        style: GoogleFonts.anton(
                          fontSize: 16.sp,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 20.h),
                ],
              ),
            ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: GoogleFonts.anton(
        color: AppTheme.mutedText,
        fontSize: 12.sp,
        letterSpacing: 1,
      ),
    );
  }

  Widget _buildDatePickerTile(
    String label,
    DateTime date,
    IconData icon,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6.w),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.04),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(6.w),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18.w, color: AppTheme.mutedText),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10.sp,
                      color: AppTheme.mutedText,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    GymDateUtils.formatDisplayDate(date),
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12.sp,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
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
