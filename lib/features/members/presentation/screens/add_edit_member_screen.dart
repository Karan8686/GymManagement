import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../../core/supabase/supabase_storage_service.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../utils/logger.dart';
import '../../domain/member.dart';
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
  bool _isSaving = false;
  String? _planError;

  @override
  void initState() {
    super.initState();
    _srNoController = TextEditingController();
    _nameController = TextEditingController();
    _phoneController = TextEditingController();
    _startDateController = TextEditingController();
    _monthsController = TextEditingController();
    _dueDateController = TextEditingController();
    _paymentDateController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final members = ref.read(memberListProvider).valueOrNull ?? const <Member>[];

    if (widget.memberId != null) {
      final member = ref.read(memberByIdProvider(widget.memberId!));
      if (member != null) {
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
        if (member.paymentDate != null) {
          _paymentDateController.text =
              GymDateUtils.formatDisplayDate(member.paymentDate!);
        }

        _selectedPlanKey = GymPlans.resolvePlanKey(
          member.rawData,
          member.membershipFees,
        );

        final rawMonths = member.rawData['Months']?.toString().trim() ?? '';
        if (rawMonths.isNotEmpty) {
          _monthsController.text = rawMonths;
        } else if (_selectedPlanKey != null) {
          final plan = GymPlans.byKey(_selectedPlanKey!);
          if (plan != null) {
            _monthsController.text = plan.months.toString();
          }
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _updateExpiryDateFromMonths();
        });
      }
    } else {
      _srNoController.text = _getNextSerialNumber(members).toString();
      _startDateController.text =
          GymDateUtils.formatDisplayDate(DateTime.now());
    }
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
    if (months == null || months <= 0 || months > 12) return;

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
    final initial =
        GymDateUtils.parseDate(controller.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppTheme.primary,
            onPrimary: AppTheme.onPrimary,
            surface: AppTheme.surfaceContainerLow,
            onSurface: Colors.white,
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

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(
          isEdit ? 'EDIT MEMBER' : 'ADD MEMBER',
          style: GoogleFonts.anton(
            fontSize: 18.sp,
            color: AppTheme.primary,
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
            color: Colors.white.withValues(alpha: 0.05),
          ),
        ),
      ),
      body: Form(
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
                      child: AvatarPicker(
                        imageUrl: _existingImageUrl,
                        imageFile: _profileImage,
                        initials: _computeInitials(_nameController.text),
                        enabled: !_isSaving,
                        onImagePicked: (file) {
                          setState(() => _profileImage = file);
                        },
                      ),
                    ),
                    SizedBox(height: 14.h),
                    _buildHeader(isEdit),
                    SizedBox(height: 16.h),
                    _buildTextField(
                      controller: _srNoController,
                      label: 'Sr_No',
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
                      onChanged: (_) => setState(() {}),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Name is required';
                        }
                        return null;
                      },
                    ),
                    _buildTextField(
                      controller: _phoneController,
                      label: 'Phone_No',
                      hint: 'Enter phone number',
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'SELECT MEMBERSHIP PLAN',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.mutedText,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    PlanSelector(
                      selectedPlanKey: _selectedPlanKey,
                      onPlanSelected: (planKey, fee, months) {
                        setState(() {
                          _selectedPlanKey = planKey;
                          _planError = null;
                          _monthsController.text = months.toString();
                        });
                        _updateExpiryDateFromMonths();
                      },
                    ),
                    if (_planError != null) ...[
                      SizedBox(height: 6.h),
                      Text(
                        _planError!,
                        style: TextStyle(
                          color: AppTheme.error,
                          fontSize: 12.sp,
                        ),
                      ),
                    ],
                    SizedBox(height: 12.h),
                    _buildDateField(
                      controller: _startDateController,
                      label: 'Start_Date',
                      onTap: () => _selectDate(
                        _startDateController,
                        isStartDate: true,
                      ),
                    ),
                    _buildTextField(
                      controller: _monthsController,
                      label: 'Months',
                      hint: 'Enter months (max 12)',
                      icon: Icons.calendar_month,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => _updateExpiryDateFromMonths(),
                      validator: (v) {
                        if (v != null && v.trim().isNotEmpty) {
                          final num = int.tryParse(v.trim());
                          if (num == null || num <= 0 || num > 12) {
                            return 'Months must be between 1 and 12';
                          }
                        }
                        return null;
                      },
                    ),
                    _buildDateField(
                      controller: _dueDateController,
                      label: 'Due_Date',
                      onTap: () => _selectDate(_dueDateController),
                    ),
                    _buildDateField(
                      controller: _paymentDateController,
                      label: 'Payment_Date',
                      onTap: () => _selectDate(_paymentDateController),
                    ),
                  ],
                ),
              ),
            ),
            _buildBottomBar(context, isEdit),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isEdit) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(10.w),
            decoration: BoxDecoration(
              color: const Color(0xFF1E2600),
              borderRadius: BorderRadius.circular(6.w),
            ),
            child: Icon(
              isEdit ? Icons.edit_outlined : Icons.person_add_outlined,
              color: AppTheme.primary,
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
                    color: Colors.white,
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
                    color: AppTheme.mutedText,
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
          color: readOnly ? AppTheme.mutedText : Colors.white,
          fontWeight: FontWeight.bold,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: GoogleFonts.jetBrainsMono(
            fontSize: 13.sp,
            color: AppTheme.mutedText,
            fontWeight: FontWeight.bold,
          ),
          hintText: hint,
          hintStyle: TextStyle(
            fontSize: 11.sp,
            color: AppTheme.mutedText.withValues(alpha: 0.5),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(
              color: Colors.white.withValues(alpha: 0.04),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: const BorderSide(color: AppTheme.primary),
          ),
          filled: true,
          fillColor: readOnly
              ? const Color(0xFF0F0F0F)
              : AppTheme.surfaceContainerLow,
          prefixIcon: Icon(icon, size: 18.w, color: AppTheme.mutedText),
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
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: GestureDetector(
        onTap: onTap,
        child: AbsorbPointer(
          child: TextFormField(
            controller: controller,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 12.sp,
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              labelText: label,
              labelStyle: GoogleFonts.jetBrainsMono(
                fontSize: 13.sp,
                color: AppTheme.mutedText,
                fontWeight: FontWeight.bold,
              ),
              hintText: 'Select date',
              hintStyle: TextStyle(
                fontSize: 11.sp,
                color: AppTheme.mutedText.withValues(alpha: 0.5),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6.w),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.04),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6.w),
                borderSide: const BorderSide(color: AppTheme.primary),
              ),
              filled: true,
              fillColor: AppTheme.surfaceContainerLow,
              prefixIcon: Icon(
                Icons.calendar_today_outlined,
                size: 18.w,
                color: AppTheme.mutedText,
              ),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, bool isEdit) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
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
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6.w),
                  ),
                ),
                child: Text(
                  'CANCEL',
                  style: GoogleFonts.anton(
                    fontSize: 14.sp,
                    color: Colors.white70,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveMember,
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      _isSaving ? Colors.grey[800] : AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6.w),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  _isSaving ? 'SAVING...' : (isEdit ? 'UPDATE' : 'SAVE'),
                  style: GoogleFonts.anton(
                    fontSize: 14.sp,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveMember() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    if (_selectedPlanKey == null) {
      setState(() => _planError = 'Please select a membership plan');
    }
    if (!formValid || _selectedPlanKey == null) return;
    if (_isSaving) return;

    setState(() => _isSaving = true);

    String? newImageUrl;
    final storageService = SupabaseStorageService();

    try {
      if (_profileImage != null) {
        final uploadId = widget.memberId ??
            DateTime.now().millisecondsSinceEpoch.toString();
        newImageUrl =
            await storageService.uploadMemberImage(_profileImage!, uploadId);
        if (_existingImageUrl != null &&
            _existingImageUrl!.contains('supabase')) {
          await storageService.deleteImageByUrl(_existingImageUrl!);
        }
      } else {
        newImageUrl = _existingImageUrl;
      }

      final plan = GymPlans.byKey(_selectedPlanKey!)!;
      final existingMember = widget.memberId != null
          ? ref.read(memberByIdProvider(widget.memberId!))
          : null;

      if (widget.memberId != null && existingMember == null) {
        throw Exception('Member not found');
      }

      final rawData = Map<String, dynamic>.from(
        existingMember?.rawData ?? const <String, dynamic>{},
      );
      for (final key in GymPlans.keys) {
        rawData[key] = '';
      }
      rawData[_selectedPlanKey!] = plan.fee.toInt().toString();
      rawData['Sr_No'] = _srNoController.text.trim();
      rawData['Name'] = _nameController.text.trim();
      rawData['Phone_No'] = _phoneController.text.trim();
      rawData['Start_Date'] = _startDateController.text.trim();
      rawData['Months'] = _monthsController.text.trim();
      rawData['Due_Date'] = _dueDateController.text.trim();
      rawData['Payment_Date'] = _paymentDateController.text.trim();
      rawData['Image'] = newImageUrl ?? '';

      final startDate = GymDateUtils.parseDate(_startDateController.text.trim());
      final dueDate = GymDateUtils.parseDate(_dueDateController.text.trim());
      final paymentDate =
          GymDateUtils.parseDate(_paymentDateController.text.trim());

      final member = Member(
        id: existingMember?.id ?? '',
        srNo: _srNoController.text.trim().isNotEmpty
            ? _srNoController.text.trim()
            : (existingMember?.srNo ?? ''),
        name: _nameController.text.trim(),
        contactNumber: _phoneController.text.trim(),
        membershipFees: plan.fee,
        admissionDate: existingMember?.admissionDate ?? startDate,
        joiningDate: startDate,
        membershipExpiryDate: dueDate,
        paymentDate: paymentDate,
        imageUrl: newImageUrl?.isNotEmpty == true ? newImageUrl : null,
        rawData: rawData,
      );

      final notifier = ref.read(memberListProvider.notifier);
      final result = widget.memberId != null
          ? await notifier.updateMember(member)
          : await notifier.addMember(member);

      result.when(
        success: (_) {
          if (mounted) {
            _showSuccessToast(widget.memberId != null);
            Navigator.pop(context);
          }
        },
        failure: (f) => throw Exception(f.message),
      );
    } catch (e) {
      Logger.e('SaveMember', 'Error saving member', e);
      if (mounted) {
        setState(() => _isSaving = false);
        _showErrorToast(e.toString());
      }

      if (_profileImage != null &&
          newImageUrl != null &&
          newImageUrl.contains('supabase')) {
        try {
          await storageService.deleteImageByUrl(newImageUrl);
        } catch (cleanupError) {
          Logger.w(
            'SaveMember',
            'Failed to rollback uploaded image: $cleanupError',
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
