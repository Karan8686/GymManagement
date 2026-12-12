import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../../core/storage/cloudinary_storage_service.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/utils/error_message_utils.dart';
import '../../../../utils/logger.dart';
import '../../domain/member.dart';
import '../../../plans/presentation/providers/plan_providers.dart';
import '../providers/member_providers.dart';
import '../widgets/avatar_picker.dart';
import '../widgets/plan_selector.dart';

class AddEditMemberScreen extends ConsumerStatefulWidget {
  const AddEditMemberScreen({super.key, this.memberId});

  final String? memberId;

  @override
  ConsumerState<AddEditMemberScreen> createState() =>
      _AddEditMemberScreenState();
}

class _AddEditMemberScreenState extends ConsumerState<AddEditMemberScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _srNoController;
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _startDateController;
  late final TextEditingController _monthsController;
  late final TextEditingController _dueDateController;
  late final TextEditingController _paymentDateController;

  String? _selectedPlanKey;
  File? _profileImage;
  String? _existingImageUrl;
  bool _initialized = false;
  bool _plansHydrated = false;
  bool _planManuallySelected = false;
  bool _isSaving = false;
  String? _planError;
  late final ValueNotifier<bool> _hasChangesNotifier;

  String _initialSrNo = '';
  String _initialName = '';
  String _initialPhone = '';
  String _initialStartDate = '';
  String _initialMonths = '';
  String _initialDueDate = '';
  String _initialPaymentDate = '';
  String? _initialPlanKey;
  String? _initialImageUrl;

  bool get _hasChanges {
    if (widget.memberId == null) return true;
    return _srNoController.text.trim() != _initialSrNo ||
        _nameController.text.trim() != _initialName ||
        _phoneController.text.trim() != _initialPhone ||
        _startDateController.text.trim() != _initialStartDate ||
        _monthsController.text.trim() != _initialMonths ||
        _dueDateController.text.trim() != _initialDueDate ||
        _paymentDateController.text.trim() != _initialPaymentDate ||
        _selectedPlanKey != _initialPlanKey ||
        _profileImage != null ||
        (_existingImageUrl ?? '').trim() != (_initialImageUrl ?? '').trim();
  }

  void _onFormFieldChanged() {
    if (_initialized && widget.memberId != null && mounted) {
      _hasChangesNotifier.value = _hasChanges;
    }
  }

  @override
  void initState() {
    super.initState();
    _hasChangesNotifier = ValueNotifier<bool>(widget.memberId == null);
    _srNoController = TextEditingController()..addListener(_onFormFieldChanged);
    _nameController = TextEditingController()..addListener(_onFormFieldChanged);
    _phoneController = TextEditingController()..addListener(_onFormFieldChanged);
    _startDateController = TextEditingController()
      ..addListener(_onFormFieldChanged);
    _monthsController = TextEditingController()
      ..addListener(_onFormFieldChanged);
    _dueDateController = TextEditingController()
      ..addListener(_onFormFieldChanged);
    _paymentDateController = TextEditingController()
      ..addListener(_onFormFieldChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;

    if (widget.memberId != null) {
      final member =
          ref.read(memberDetailProvider(widget.memberId!)).valueOrNull;
      if (member == null) return;
      _initialized = true;
      _populateFromMember(member);
    } else {
      _initialized = true;
      final members =
          ref.read(memberListProvider).valueOrNull ?? const <Member>[];
      _srNoController.text = _getNextSerialNumber(members).toString();
      final todayStr = GymDateUtils.formatDisplayDate(DateTime.now());
      _startDateController.text = todayStr;
      _paymentDateController.text = todayStr;
    }
  }

  void _populateFromMember(Member member) {
    _srNoController.text = member.srNo;
    _nameController.text = member.name;
    _phoneController.text = member.contactNumber;
    _existingImageUrl = member.imageUrl;

    if (member.joiningDate != null) {
      _startDateController.text =
          GymDateUtils.formatDisplayDate(member.joiningDate!);
    }
    if (member.membershipExpiryDate != null) {
      _dueDateController.text =
          GymDateUtils.formatDisplayDate(member.membershipExpiryDate!);
    }
    _paymentDateController.text = member.paymentDate != null
        ? GymDateUtils.formatDisplayDate(member.paymentDate!)
        : '';

    final plansValue = ref.read(plansProvider).valueOrNull;
    _plansHydrated = plansValue != null;
    final allPlans = plansValue ?? GymPlans.all;
    final resolvedById = GymPlans.byId(member.planId, plans: allPlans);
    _selectedPlanKey = resolvedById?.key ??
        GymPlans.resolvePlanKey(
          member.rawData,
          member.membershipFees,
          plans: allPlans,
        );

    final rawMonths = member.rawData['Months']?.toString().trim() ?? '';
    if (rawMonths.isNotEmpty) {
      _monthsController.text = rawMonths;
    } else if (resolvedById != null) {
      _monthsController.text = resolvedById.months.toString();
    } else if (_selectedPlanKey != null) {
      final plan = GymPlans.byKey(_selectedPlanKey!, plans: allPlans);
      if (plan != null) {
        _monthsController.text = plan.months.toString();
      }
    }

    _initialSrNo = _srNoController.text.trim();
    _initialName = _nameController.text.trim();
    _initialPhone = _phoneController.text.trim();
    _initialStartDate = _startDateController.text.trim();
    _initialMonths = _monthsController.text.trim();
    _initialDueDate = _dueDateController.text.trim();
    _initialPaymentDate = _paymentDateController.text.trim();
    _initialPlanKey = _selectedPlanKey;
    _initialImageUrl = _existingImageUrl?.trim();
    _hasChangesNotifier.value = _hasChanges;
  }

  int _getNextSerialNumber(List<Member> members) {
    if (members.isEmpty) return 1;
    final maxSerial = members.fold<int>(0, (max, member) {
      final srNoStr = member.srNo.trim();
      if (srNoStr.isEmpty || srNoStr.length > 5) return max;
      final num = int.tryParse(srNoStr) ?? 0;
      return num > max ? num : max;
    });
    return maxSerial + 1;
  }

  @override
  void dispose() {
    _hasChangesNotifier.dispose();
    _srNoController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _startDateController.dispose();
    _monthsController.dispose();
    _dueDateController.dispose();
    _paymentDateController.dispose();
    super.dispose();
  }

  void _updateExpiryDateFromMonths() {
    final startStr = _startDateController.text.trim();
    final monthsStr = _monthsController.text.trim();
    if (startStr.isEmpty || monthsStr.isEmpty) return;

    final months = int.tryParse(monthsStr);
    if (months == null || months <= 0) return;

    final startDate = GymDateUtils.parseDate(startStr);
    if (startDate == null) return;

    final expiry = GymDateUtils.addMonths(startDate, months)
        .subtract(const Duration(days: 1));
    final newDueDate = GymDateUtils.formatDisplayDate(expiry);
    if (_dueDateController.text != newDueDate) {
      setState(() {
        _dueDateController.text = newDueDate;
      });
    }
  }

  Future<void> _selectDate(
    TextEditingController controller, {
    bool isStartDate = false,
  }) async {
    final firstDate = DateTime(1900);
    final lastDate = DateTime.now().add(const Duration(days: 365 * 5));
    var initial =
        GymDateUtils.parseDate(controller.text.trim()) ?? DateTime.now();
    if (initial.isBefore(firstDate)) {
      initial = firstDate;
    } else if (initial.isAfter(lastDate)) {
      initial = lastDate;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: context.appColors.primary,
            onPrimary: context.appColors.onPrimary,
            surface: context.appColors.surfaceContainerLow,
            onSurface: context.appColors.onSurface,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        controller.text = GymDateUtils.formatDisplayDate(picked);
      });
      if (isStartDate) {
        _updateExpiryDateFromMonths();
      }
    }
  }

  String _computeInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final initials =
        parts.where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join();
    return initials.isEmpty ? '?' : initials.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.memberId != null;
    final detailAsync =
        isEdit ? ref.watch(memberDetailProvider(widget.memberId!)) : null;

    if (isEdit && !_initialized) {
      ref.listen<AsyncValue<Member?>>(
        memberDetailProvider(widget.memberId!),
        (_, next) {
          final m = next.valueOrNull;
          if (m != null && !_initialized && mounted) {
            setState(() {
              _initialized = true;
              _populateFromMember(m);
            });
          }
        },
      );
    }

    if (isEdit && _initialized && !_plansHydrated && !_planManuallySelected) {
      ref.listen<AsyncValue<List<GymPlan>>>(plansProvider, (_, next) {
        final plans = next.valueOrNull;
        if (plans == null ||
            _plansHydrated ||
            _planManuallySelected ||
            !mounted) {
          return;
        }
        final existingMember =
            ref.read(memberDetailProvider(widget.memberId!)).valueOrNull;
        if (existingMember == null) return;
        final resolvedById =
            GymPlans.byId(existingMember.planId, plans: plans);
        final resolvedKey = resolvedById?.key ??
            GymPlans.resolvePlanKey(
              existingMember.rawData,
              existingMember.membershipFees,
              plans: plans,
            );
        setState(() {
          _plansHydrated = true;
          if (resolvedKey != null) {
            _selectedPlanKey = resolvedKey;
            _initialPlanKey = resolvedKey;
            if (_monthsController.text.trim().isEmpty) {
              final plan = GymPlans.byKey(resolvedKey, plans: plans);
              if (plan != null) {
                _monthsController.text = plan.months.toString();
                _initialMonths = _monthsController.text.trim();
              }
            }
          }
          _hasChangesNotifier.value = _hasChanges;
        });
      });
    }

    final Widget bodyContent;
    if (isEdit && !_initialized) {
      if (detailAsync != null && detailAsync.isLoading) {
        bodyContent = const Center(
          child: ExpressiveLoader(semanticsLabel: 'Loading member details'),
        );
      } else {
        bodyContent = Center(
          child: Padding(
            padding: EdgeInsets.all(24.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48.w, color: context.appColors.error),
                SizedBox(height: 12.h),
                Text(
                  'Unable to load member details',
                  style: GoogleFonts.anton(
                    fontSize: 16.sp,
                    color: context.appColors.onSurface,
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 12.h),
                ElevatedButton(
                  onPressed: () =>
                      ref.invalidate(memberDetailProvider(widget.memberId!)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.appColors.primary,
                    foregroundColor: context.appColors.onPrimary,
                  ),
                  child: const Text('RETRY'),
                ),
              ],
            ),
          ),
        );
      }
    } else {
      bodyContent = Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(12.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _nameController,
                        builder: (context, nameValue, _) {
                          return AvatarPicker(
                            imageUrl: _existingImageUrl,
                            imageFile: _profileImage,
                            initials: _computeInitials(nameValue.text),
                            enabled: !_isSaving,
                            onImagePicked: (file) {
                              if (!mounted) return;
                              setState(() {
                                _profileImage = file;
                                _hasChangesNotifier.value = _hasChanges;
                              });
                            },
                          );
                        },
                      ),
                    ),
                    SizedBox(height: 14.h),
                    _buildHeader(isEdit),
                    SizedBox(height: 16.h),
                    _buildTextField(
                      controller: _srNoController,
                      label: 'Serial No.',
                      hint: 'Auto-generated',
                      icon: Icons.tag,
                      readOnly: true,
                    ),
                    _buildTextField(
                      controller: _nameController,
                      label: 'Name',
                      hint: 'Enter member name',
                      icon: Icons.person_outline,
                      isRequired: true,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Name is required';
                        }
                        return null;
                      },
                    ),
                    _buildTextField(
                      controller: _phoneController,
                      label: 'Phone Number',
                      hint: 'Enter phone number',
                      icon: Icons.phone_outlined,
                      isRequired: true,
                      keyboardType: TextInputType.phone,
                      validator: (v) {
                        final digits =
                            (v ?? '').replaceAll(RegExp(r'[^\d]'), '');
                        if (digits.length < 10 || digits.length > 15) {
                          return 'Enter a valid 10–15 digit phone number';
                        }
                        return null;
                      },
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'SELECT MEMBERSHIP PLAN',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.bold,
                        color: context.appColors.mutedText,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    PlanSelector(
                      selectedPlanKey: _selectedPlanKey,
                      onPlanSelected: (planKey, fee, months) {
                        setState(() {
                          _planManuallySelected = true;
                          _selectedPlanKey = planKey;
                          _planError = null;
                          _monthsController.text = months.toString();
                        });
                        _hasChangesNotifier.value = _hasChanges;
                        _updateExpiryDateFromMonths();
                      },
                    ),
                    if (_planError != null) ...[
                      SizedBox(height: 6.h),
                      Text(
                        _planError!,
                        style: TextStyle(
                          color: context.appColors.error,
                          fontSize: 12.sp,
                        ),
                      ),
                    ],
                    SizedBox(height: 12.h),
                    _buildDateField(
                      controller: _startDateController,
                      label: 'Start Date',
                      onTap: () => _selectDate(
                        _startDateController,
                        isStartDate: true,
                      ),
                    ),
                    _buildTextField(
                      controller: _monthsController,
                      label: 'Months',
                      hint: 'Enter months',
                      icon: Icons.calendar_month,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => _updateExpiryDateFromMonths(),
                      validator: (v) {
                        final text = v?.trim() ?? '';
                        if (text.isEmpty) {
                          return 'Months is required';
                        }
                        final num = int.tryParse(text);
                        if (num == null || num < 1 || num > 120) {
                          return 'Enter months between 1 and 120';
                        }
                        return null;
                      },
                    ),
                    _buildDateField(
                      controller: _dueDateController,
                      label: 'Due Date',
                      onTap: () => _selectDate(_dueDateController),
                    ),
                    _buildDateField(
                      controller: _paymentDateController,
                      label: 'Payment Date',
                      onTap: () => _selectDate(_paymentDateController),
                      onClear: _paymentDateController.text.isNotEmpty
                          ? () {
                              setState(() {
                                _paymentDateController.clear();
                              });
                            }
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            _buildBottomBar(context, isEdit),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.appColors.background,
      appBar: AppBar(
        title: Text(
          isEdit ? 'EDIT MEMBER' : 'ADD MEMBER',
          style: GoogleFonts.anton(
            fontSize: 18.sp,
            color: context.appColors.primary,
            letterSpacing: 1,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1.h),
          child: Divider(
            height: 1.h,
            thickness: 1.h,
            color: context.appColors.divider,
          ),
        ),
      ),
      body: bodyContent,
    );
  }

  Widget _buildHeader(bool isEdit) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(color: context.appColors.divider),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(10.w),
            decoration: BoxDecoration(
              color: context.appColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6.w),
            ),
            child: Icon(
              isEdit ? Icons.edit_outlined : Icons.person_add_outlined,
              color: context.appColors.primary,
              size: 20.w,
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEdit ? 'EDIT MEMBER' : 'ADD NEW MEMBER',
                  style: GoogleFonts.anton(
                    fontSize: 16.sp,
                    color: context.appColors.onSurface,
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  isEdit
                      ? 'Update member information'
                      : 'Fill in the member details below',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11.sp,
                    color: context.appColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool readOnly = false,
    bool isRequired = false,
    TextInputType keyboardType = TextInputType.text,
    ValueChanged<String>? onChanged,
    FormFieldValidator<String>? validator,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: TextFormField(
        controller: controller,
        enabled: !readOnly,
        readOnly: readOnly,
        keyboardType: keyboardType,
        onChanged: onChanged,
        validator: validator,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 12.sp,
          color: readOnly ? context.appColors.mutedText : context.appColors.onSurface,
          fontWeight: FontWeight.bold,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: GoogleFonts.jetBrainsMono(
            fontSize: 13.sp,
            color: context.appColors.mutedText,
            fontWeight: FontWeight.bold,
          ),
          hintText: hint,
          hintStyle: TextStyle(
            fontSize: 11.sp,
            color: context.appColors.mutedText.withValues(alpha: 0.5),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(
              color: context.appColors.divider,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(color: context.appColors.primary),
          ),
          filled: true,
          fillColor: readOnly
              ? context.appColors.surfaceContainerHighest
              : context.appColors.surfaceContainerLow,
          prefixIcon: Icon(icon, size: 18.w, color: context.appColors.mutedText),
          suffixIcon: isRequired
              ? Icon(Icons.circle, color: Colors.red, size: 6.w)
              : null,
          contentPadding:
              EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        ),
      ),
    );
  }

  Widget _buildDateField({
    required TextEditingController controller,
    required String label,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: TextFormField(
        controller: controller,
        readOnly: true,
        onTap: onTap,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 12.sp,
          color: context.appColors.onSurface,
          fontWeight: FontWeight.bold,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: GoogleFonts.jetBrainsMono(
            fontSize: 13.sp,
            color: context.appColors.mutedText,
            fontWeight: FontWeight.bold,
          ),
          hintText: 'Select date',
          hintStyle: TextStyle(
            fontSize: 11.sp,
            color: context.appColors.mutedText.withValues(alpha: 0.5),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(
              color: context.appColors.divider,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(color: context.appColors.primary),
          ),
          filled: true,
          fillColor: context.appColors.surfaceContainerLow,
          prefixIcon: Icon(
            Icons.calendar_today_outlined,
            size: 18.w,
            color: context.appColors.mutedText,
          ),
          suffixIcon: onClear != null
              ? IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 18.w,
                    color: context.appColors.mutedText,
                  ),
                  tooltip: 'Clear $label',
                  onPressed: onClear,
                )
              : null,
          contentPadding:
              EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        ),
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, bool isEdit) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: context.appColors.divider),
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSaving ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  side: BorderSide(color: context.appColors.subtleBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6.w),
                  ),
                ),
                child: Text(
                  'CANCEL',
                  style: GoogleFonts.anton(
                    fontSize: 14.sp,
                    color: context.appColors.mutedText,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: ValueListenableBuilder<bool>(
                valueListenable: _hasChangesNotifier,
                builder: (context, hasChanges, _) {
                  final canSubmit =
                      !_isSaving && (!isEdit || (_initialized && hasChanges));
                  return TactileScale(
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: canSubmit ? _saveMember : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: canSubmit
                              ? context.appColors.primary
                              : context.appColors.surfaceContainerHighest,
                          foregroundColor: context.appColors.onPrimary,
                          disabledBackgroundColor:
                              context.appColors.surfaceContainerHighest,
                          disabledForegroundColor: context.appColors.mutedText,
                          padding: EdgeInsets.symmetric(vertical: 12.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6.w),
                          ),
                          elevation: 0,
                        ),
                        child: _isSaving
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  ExpressiveLoader(
                                    size: 16.w,
                                    color: context.appColors.primary,
                                    semanticsLabel: 'Saving member',
                                  ),
                                  SizedBox(width: 8.w),
                                  Text(
                                    'SAVING...',
                                    style: GoogleFonts.anton(
                                      fontSize: 14.sp,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                isEdit ? 'UPDATE' : 'SAVE',
                                style: GoogleFonts.anton(
                                  fontSize: 14.sp,
                                  letterSpacing: 0.5,
                                ),
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveMember() async {
    if (widget.memberId != null && (!_initialized || !_hasChanges)) return;
    final formValid = _formKey.currentState?.validate() ?? false;
    if (_selectedPlanKey == null) {
      setState(() => _planError = 'Please select a membership plan');
    }
    if (!formValid || _selectedPlanKey == null) return;
    if (_isSaving) return;

    final startDate = GymDateUtils.parseDate(_startDateController.text.trim());
    final dueDate = GymDateUtils.parseDate(_dueDateController.text.trim());
    if (startDate != null && dueDate != null) {
      final startDay = DateTime(startDate.year, startDate.month, startDate.day);
      final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
      if (dueDay.isBefore(startDay)) {
        _showErrorToast('Due date cannot be before start date');
        return;
      }
    }

    setState(() => _isSaving = true);

    String? newImageUrl;
    final oldImageUrl = _existingImageUrl;
    final storage = ref.read(cloudinaryStorageServiceProvider);
    final isEdit = widget.memberId != null;
    final targetMemberId =
        widget.memberId ?? CloudinaryStorageService.generateMemberId();

    try {
      if (_profileImage != null) {
        newImageUrl =
            await storage.uploadMemberImage(_profileImage!, targetMemberId);
        if (newImageUrl == null || newImageUrl.isEmpty) {
          throw Exception('Failed to upload member image');
        }
      } else {
        newImageUrl = _existingImageUrl;
      }

      final plansValue = ref.read(plansProvider).valueOrNull;
    _plansHydrated = plansValue != null;
    final allPlans = plansValue ?? GymPlans.all;
      final plan = GymPlans.byKey(_selectedPlanKey!, plans: allPlans) ??
          GymPlans.byKey(_selectedPlanKey!);
      if (plan == null) {
        throw Exception('Selected plan is no longer available');
      }
      final existingMember = widget.memberId != null
          ? ref.read(memberDetailProvider(widget.memberId!)).valueOrNull
          : null;

      if (widget.memberId != null && existingMember == null) {
        throw Exception('Member not found');
      }

      final rawData = Map<String, dynamic>.from(
        existingMember?.rawData ?? const <String, dynamic>{},
      );
      for (final p in allPlans) {
        rawData[p.key] = '';
      }
      for (final key in GymPlans.keys) {
        rawData[key] = '';
      }
      final effectiveFee = (isEdit &&
              existingMember != null &&
              _selectedPlanKey == _initialPlanKey)
          ? existingMember.membershipFees
          : plan.fee;

      rawData[_selectedPlanKey!] =
          effectiveFee == effectiveFee.roundToDouble()
              ? effectiveFee.toInt().toString()
              : effectiveFee.toString();
      rawData['Sr_No'] = _srNoController.text.trim();
      rawData['Name'] = _nameController.text.trim();
      rawData['Phone_No'] = _phoneController.text.trim();
      rawData['Start_Date'] = _startDateController.text.trim();
      rawData['Months'] = _monthsController.text.trim();
      rawData['Due_Date'] = _dueDateController.text.trim();
      final paymentDateText = _paymentDateController.text.trim();
      final paymentDate = paymentDateText.isEmpty
          ? null
          : GymDateUtils.parseDate(paymentDateText);
      rawData['Payment_Date'] = paymentDate != null
          ? GymDateUtils.formatDisplayDate(paymentDate)
          : '';
      rawData['Image'] = newImageUrl ?? '';

      final member = Member(
        id: existingMember?.id ?? targetMemberId,
        srNo: _srNoController.text.trim().isNotEmpty
            ? _srNoController.text.trim()
            : (existingMember?.srNo ?? ''),
        name: _nameController.text.trim(),
        contactNumber: _phoneController.text.trim(),
        membershipFees: effectiveFee,
        admissionDate: existingMember?.admissionDate ?? startDate,
        joiningDate: startDate,
        membershipExpiryDate: dueDate,
        paymentDate: paymentDate,
        imageUrl: newImageUrl?.isNotEmpty == true ? newImageUrl : null,
        planId: plan.id,
        rawData: rawData,
      );

      final notifier = ref.read(memberListProvider.notifier);
      final result = isEdit
          ? await notifier.updateMember(member, planName: plan.label)
          : await notifier.addMember(member, planName: plan.label);

      await result.when(
        success: (_) async {
          if (isEdit) {
            ref.invalidate(membershipHistoryProvider(member.id));
            ref.invalidate(memberDetailProvider(member.id));
          }
          if (CloudinaryStorageService.shouldDeleteReplacedImage(
            oldImageUrl,
            newImageUrl,
          )) {
            try {
              await storage.deleteImageByUrl(oldImageUrl!);
            } catch (cleanupErr) {
              Logger.w(
                'SaveMember',
                'Failed to delete replaced image',
                cleanupErr,
              );
            }
          }
          if (mounted) {
            _showSuccessToast(isEdit);
            Navigator.pop(context);
          }
        },
        failure: (f) => throw Exception(f.message),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        _showErrorToast(friendlyErrorMessage(e, tag: 'SaveMember'));
      }
      final uploadedUrl = newImageUrl;
      if (_profileImage != null &&
          CloudinaryStorageService.shouldRollbackUploadedImage(
            uploadedUrl,
            oldImageUrl,
          )) {
        try {
          await storage.deleteImageByUrl(uploadedUrl!);
        } catch (cleanupErr) {
          Logger.w(
            'SaveMember',
            'Failed to clean up orphaned image',
            cleanupErr,
          );
        }
      }
    }
  }

  void _showSuccessToast(bool isUpdate) {
    Fluttertoast.showToast(
      msg: isUpdate
          ? 'Member updated successfully'
          : 'Member added successfully',
      backgroundColor: Colors.green,
      textColor: Colors.white,
      fontSize: 13.sp,
    );
  }

  void _showErrorToast(String error) {
    Fluttertoast.showToast(
      msg: 'Failed to save member: $error',
      backgroundColor: Colors.red,
      textColor: Colors.white,
      fontSize: 13.sp,
    );
  }
}
