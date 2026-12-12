import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../../core/storage/cloudinary_storage_service.dart';
import '../../../../core/utils/date_utils.dart';
import '../../domain/member.dart';
import '../../../plans/presentation/providers/plan_providers.dart';
import '../../../whatsapp/presentation/providers/whatsapp_providers.dart';
import '../providers/member_providers.dart';
import '../widgets/plan_selector.dart';
import '../widgets/status_badge.dart';

class RenewalScreen extends ConsumerStatefulWidget {
  const RenewalScreen({super.key, required this.member});

  final Member member;

  /// Computes the default renewal start date: `expiry + 1 day`, clamped to
  /// `today` (date-only) if `expiry + 1 day` is in the past.
  static DateTime defaultRenewalStartDate(
    DateTime? expiry, {
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    if (expiry == null) return today;
    final localExpiry = expiry.toLocal();
    final nextDay = DateTime(localExpiry.year, localExpiry.month, localExpiry.day)
        .add(const Duration(days: 1));
    return nextDay.isBefore(today) ? today : nextDay;
  }

  @override
  ConsumerState<RenewalScreen> createState() => _RenewalScreenState();
}

class _RenewalScreenState extends ConsumerState<RenewalScreen> {
  String? _selectedPlanKey;
  late DateTime _selectedPaymentDate;
  late DateTime _selectedStartDate;
  DateTime _selectedExpiryDate = DateTime.now();
  bool _isUpdating = false;

  String? _resolveInitialPlanKey(List<GymPlan> plans) {
    final activePlans = plans.where((p) => p.isActive).toList(growable: false);
    return GymPlans.byId(widget.member.planId, plans: plans)?.key ??
        GymPlans.resolvePlanKey(
          widget.member.rawData,
          widget.member.membershipFees,
          plans: plans,
        ) ??
        (activePlans.isNotEmpty ? activePlans.first.key : null);
  }

  @override
  void initState() {
    super.initState();
    final loadedPlans = ref.read(plansProvider).valueOrNull;
    if (loadedPlans != null) {
      _selectedPlanKey = _resolveInitialPlanKey(loadedPlans);
    }

    final now = DateTime.now();
    _selectedPaymentDate = now;
    _selectedStartDate = RenewalScreen.defaultRenewalStartDate(
      widget.member.membershipExpiryDate,
      now: now,
    );
    _selectedExpiryDate = _selectedStartDate;

    _recalculateExpiry(notify: false);
  }

  void _recalculateExpiry({bool notify = true}) {
    if (_selectedPlanKey == null) return;
    final loadedPlans = ref.read(plansProvider).valueOrNull;
    if (loadedPlans == null) return;
    final months =
        GymPlans.byKey(_selectedPlanKey!, plans: loadedPlans)?.months ?? 1;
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
      color: isExpired
          ? context.appColors.error.withValues(alpha: 0.14)
          : context.appColors.primary.withValues(alpha: 0.14),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            color: isExpired ? context.appColors.error : context.appColors.primary,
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
    final effectiveFirstDate = firstDate ?? DateTime(2020);
    final lastDate = DateTime(2030);
    var clampedInitial = initial;
    if (clampedInitial.isBefore(effectiveFirstDate)) {
      clampedInitial = effectiveFirstDate;
    } else if (clampedInitial.isAfter(lastDate)) {
      clampedInitial = lastDate;
    }
    final date = await showDatePicker(
      context: context,
      initialDate: clampedInitial,
      firstDate: effectiveFirstDate,
      lastDate: lastDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: context.appColors.primary,
              onPrimary: context.appColors.onPrimary,
              surface: context.appColors.surfaceContainerLow,
              onSurface: context.appColors.onSurface,
            ),
          ),
          child: child!,
        );
      },
    );
    if (date != null && mounted) {
      onPicked(date);
    }
  }

  Future<void> _confirmRenewal() async {
    if (_selectedPlanKey == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please select a membership plan',
            style: TextStyle(color: context.appColors.error),
          ),
        ),
      );
      return;
    }

    final loadedPlans = ref.read(plansProvider).valueOrNull;
    if (loadedPlans == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Membership plans are still loading, please wait',
            style: TextStyle(color: context.appColors.error),
          ),
        ),
      );
      return;
    }
    final plan = GymPlans.byKey(_selectedPlanKey!, plans: loadedPlans);
    if (plan == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Selected plan is no longer available',
            style: TextStyle(color: context.appColors.error),
          ),
        ),
      );
      return;
    }
    final startDay = DateTime(
      _selectedStartDate.year,
      _selectedStartDate.month,
      _selectedStartDate.day,
    );
    final expiryDay = DateTime(
      _selectedExpiryDate.year,
      _selectedExpiryDate.month,
      _selectedExpiryDate.day,
    );
    if (expiryDay.isBefore(startDay)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Expiry date cannot be before start date',
            style: TextStyle(color: context.appColors.error),
          ),
        ),
      );
      return;
    }

    setState(() => _isUpdating = true);

    final updatedData = Map<String, dynamic>.from(widget.member.rawData);
    for (final p in loadedPlans) {
      updatedData[p.key] = '';
    }
    for (final key in GymPlans.keys) {
      updatedData[key] = '';
    }
    updatedData[_selectedPlanKey!] = plan.fee == plan.fee.roundToDouble()
        ? plan.fee.toInt().toString()
        : plan.fee.toString();
    updatedData['Months'] = plan.months.toString();
    updatedData['Start_Date'] = GymDateUtils.formatDisplayDate(_selectedStartDate);
    updatedData['Due_Date'] = GymDateUtils.formatDisplayDate(_selectedExpiryDate);
    updatedData['Payment_Date'] =
        GymDateUtils.formatDisplayDate(_selectedPaymentDate);

    final updatedMember = widget.member.copyWith(
      rawData: updatedData,
      joiningDate: _selectedStartDate,
      membershipExpiryDate: _selectedExpiryDate,
      membershipFees: plan.fee,
      paymentDate: _selectedPaymentDate,
      planId: plan.id,
    );

    final result = await ref.read(memberListProvider.notifier).updateMember(
          updatedMember,
          recordHistory: true,
          planName: plan.label,
        );

    if (!mounted) return;

    result.when(
      success: (_) {
        ref.invalidate(membershipHistoryProvider(widget.member.id));
        ref.invalidate(memberDetailProvider(widget.member.id));
        ref.invalidate(sentMemberDueKeysProvider);
        Navigator.of(context).pop(true);
      },
      failure: (f) {
        setState(() => _isUpdating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to renew membership: ${f.message}',
              style: TextStyle(color: context.appColors.error),
            ),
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

    final plansAsync = ref.watch(plansProvider);
    ref.listen<AsyncValue<List<GymPlan>>>(plansProvider, (_, next) {
      final plans = next.valueOrNull;
      if (plans != null && _selectedPlanKey == null && mounted) {
        setState(() {
          _selectedPlanKey = _resolveInitialPlanKey(plans);
          _recalculateExpiry(notify: false);
        });
      }
    });

    final loadedPlans = plansAsync.valueOrNull;
    final plansLoading = plansAsync.isLoading && !plansAsync.hasValue;
    final selectedPlan = (_selectedPlanKey != null && loadedPlans != null)
        ? GymPlans.byKey(_selectedPlanKey!, plans: loadedPlans)
        : null;

    return Scaffold(
      backgroundColor: context.appColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'RENEW MEMBERSHIP',
          style: GoogleFonts.anton(
            letterSpacing: 1.5,
            fontSize: 18.sp,
            color: context.appColors.primary,
          ),
        ),
      ),
      body: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: context.appColors.surfaceContainerLow,
                      border: Border.all(
                        color: context.appColors.divider,
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(8.w),
                    ),
                    child: Row(
                      children: [
                        Hero(
                          tag: 'member-avatar-${widget.member.id}',
                          child: Container(
                            width: 54.w,
                            height: 54.w,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4.w),
                              border: Border.all(
                                color: context.appColors.subtleBorder,
                                width: 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3.w),
                              child: widget.member.imageUrl != null
                                  ? CachedNetworkImage(
                                      imageUrl:
                                          CloudinaryStorageService.optimizedUrl(
                                        widget.member.imageUrl!,
                                        width: 200,
                                        height: 200,
                                        cropFace: true,
                                      ),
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
                                        color: context.appColors.onSurface,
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
                                  Flexible(
                                    child: Text(
                                      'SR NO: $srDisplay',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 11.sp,
                                        color: context.appColors.mutedText,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (widget.member.membershipExpiryDate !=
                                      null) ...[
                                    SizedBox(width: 8.w),
                                    Flexible(
                                      child: Text(
                                        'EXPIRY: ${GymDateUtils.formatDisplayDate(widget.member.membershipExpiryDate!)}',
                                        textAlign: TextAlign.end,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 11.sp,
                                          color: (widget.member.daysUntilExpiry ??
                                                      0) <
                                                  0
                                              ? context.appColors.error
                                              : context.appColors.primary,
                                        ),
                                      ),
                                    ),
                                  ],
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
                  if (plansLoading)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 20.h),
                      child: const Center(
                        child: ExpressiveLoader(
                          semanticsLabel: 'Loading membership plans',
                        ),
                      ),
                    )
                  else if (plansAsync.hasError && !plansAsync.hasValue)
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(14.w),
                      decoration: BoxDecoration(
                        color: context.appColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8.w),
                        border: Border.all(
                          color: context.appColors.error.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Failed to load plans',
                              style: TextStyle(color: context.appColors.error),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.read(plansProvider.notifier).refresh(),
                            child: const Text('RETRY'),
                          ),
                        ],
                      ),
                    )
                  else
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
                  _buildDatePickerTile(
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
                  SizedBox(height: 10.h),
                  _buildDatePickerTile(
                    'Expiry Date',
                    _selectedExpiryDate,
                    Icons.event_available_outlined,
                    () => _selectDate(
                      context,
                      _selectedExpiryDate,
                      (date) => setState(() => _selectedExpiryDate = date),
                    ),
                  ),
                  SizedBox(height: 10.h),
                  _buildDatePickerTile(
                    'Payment Date',
                    _selectedPaymentDate,
                    Icons.payment_outlined,
                    () => _selectDate(
                      context,
                      _selectedPaymentDate,
                      (date) => setState(() => _selectedPaymentDate = date),
                    ),
                  ),
                  SizedBox(height: 24.h),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(16.w),
                    decoration: BoxDecoration(
                      color: context.appColors.primary.withValues(alpha: 0.08),
                      border: Border.all(
                        color: context.appColors.primary.withValues(alpha: 0.3),
                        width: 1.2,
                      ),
                      borderRadius: BorderRadius.circular(8.w),
                    ),
                    child: AnimatedSwitcher(
                      duration: AppMotion.duration(context, AppMotion.medium),
                      switchInCurve: AppMotion.standardCurve,
                      switchOutCurve: AppMotion.standardCurve,
                      child: Column(
                        key: ValueKey(
                          '${_selectedPlanKey}_${_selectedExpiryDate.toIso8601String()}',
                        ),
                        children: [
                          Text(
                            'NEW EXPIRY DATE',
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: context.appColors.mutedText,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            GymDateUtils.formatDisplayDate(_selectedExpiryDate),
                            style: GoogleFonts.anton(
                              fontSize: 26.sp,
                              color: context.appColors.primary,
                              letterSpacing: 1,
                            ),
                          ),
                          SizedBox(height: 10.h),
                          Divider(
                            color: context.appColors.primary.withValues(alpha: 0.15),
                            height: 1,
                          ),
                          SizedBox(height: 10.h),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  selectedPlan?.label.toUpperCase() ??
                                      'NO PLAN',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 11.sp,
                                    color: context.appColors.onSurface,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Text(
                                selectedPlan != null
                                    ? '₹${selectedPlan.fee.toInt()}'
                                    : '₹0',
                                style: GoogleFonts.anton(
                                  fontSize: 15.sp,
                                  color: context.appColors.primary,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8.w,
                                  vertical: 3.h,
                                ),
                                decoration: BoxDecoration(
                                  color: context.appColors.primary
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(4.w),
                                  border: Border.all(
                                    color: context.appColors.primary
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Text(
                                  'PAID',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.bold,
                                    color: context.appColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 30.h),
                  TactileScale(
                    child: SizedBox(
                      width: double.infinity,
                      height: 52.h,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.appColors.primary,
                          foregroundColor: context.appColors.onPrimary,
                          disabledBackgroundColor:
                              context.appColors.primary.withValues(alpha: 0.7),
                          disabledForegroundColor: context.appColors.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.w),
                          ),
                          elevation: 0,
                        ),
                        onPressed: (_isUpdating ||
                                plansLoading ||
                                loadedPlans == null ||
                                _selectedPlanKey == null)
                            ? null
                            : _confirmRenewal,
                        child: _isUpdating
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  ExpressiveLoader(
                                    size: 20.w,
                                    color: context.appColors.onPrimary,
                                    semanticsLabel: 'Updating membership',
                                  ),
                                  SizedBox(width: 10.w),
                                  Text(
                                    'UPDATING...',
                                    style: GoogleFonts.anton(
                                      fontSize: 16.sp,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                'CONFIRM RENEWAL',
                                style: GoogleFonts.anton(
                                  fontSize: 16.sp,
                                  letterSpacing: 1,
                                ),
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
        color: context.appColors.mutedText,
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
          color: context.appColors.surfaceContainerLow,
          border: Border.all(
            color: context.appColors.divider,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(6.w),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18.w, color: context.appColors.mutedText),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10.sp,
                      color: context.appColors.mutedText,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    GymDateUtils.formatDisplayDate(date),
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12.sp,
                      color: context.appColors.onSurface,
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
