import 'dart:io';

import 'package:classes/core/supabase/supabase_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../viewmodels/member_viewmodel.dart';
import '../models/member.dart';
import 'package:intl/intl.dart';
import 'package:fluttertoast/fluttertoast.dart';
import '../utils/logger.dart';
import 'package:image_picker/image_picker.dart';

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

class AddEditMemberPage extends StatefulWidget {
  final String? studentId;

  const AddEditMemberPage({super.key, this.studentId});

  @override
  State<AddEditMemberPage> createState() => _AddEditMemberPageState();
}

class _AddEditMemberPageState extends State<AddEditMemberPage> {
  final _formKey = GlobalKey<FormState>();
  late Map<String, TextEditingController> _controllers;
  bool _controllersInitialized = false;
  bool _isSaving = false;
  static final DateFormat _dateFormatter = DateFormat('d-M-yyyy');
  File? _profileImage;
  final ImagePicker _imagePicker = ImagePicker();

  String? _existingImageUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final viewModel = Provider.of<MemberViewModel>(context, listen: false);

    if (_controllersInitialized &&
        _controllers.length == viewModel.columns.length) {
      return;
    }

    _initializeControllers();
    _controllersInitialized = true;
  }

  void _initializeControllers() {
    final viewModel = Provider.of<MemberViewModel>(context, listen: false);
    _controllers = {};

    if (viewModel.columns.isEmpty) {
      Logger.w('Form', 'No columns available for form initialization');
      return;
    }

    for (String column in viewModel.columns) {
      String initialValue = '';

      if (widget.studentId != null) {
        final member = viewModel.getMemberById(widget.studentId!);
        if (member != null) {
          if (_isDateField(column)) {
            DateTime? dateToUse;
            final lowerCol = column.toLowerCase();
            if (lowerCol.contains('start') || lowerCol.contains('joining') || lowerCol.contains('join')) {
              dateToUse = member.joiningDate;
            } else if (lowerCol.contains('expir') || lowerCol.contains('expiry') || lowerCol.contains('due')) {
              dateToUse = member.membershipExpiryDate;
            } else if (column == 'Payment_Date') {
              final raw = member.data['Payment_Date'];
              if (raw != null) {
                dateToUse = Member.parseDate(raw);
              }
            }

            if (dateToUse != null) {
              initialValue = _dateFormatter.format(dateToUse);
            } else {
              final rawValue = member.data[column]?.toString().trim();
              if (rawValue != null && rawValue.isNotEmpty) {
                DateTime? parsed = Member.parseDate(rawValue);
                initialValue = parsed != null ? _dateFormatter.format(parsed) : rawValue;
              } else {
                initialValue = '';
              }
            }
          } else {
            initialValue = member.data[column]?.toString() ?? '';
          }
        }
      } else {
        if (column == 'Sr_No') {
          initialValue = _getNextSerialNumber(viewModel).toString();
        } else if (column == 'Start_Date' || column == 'Payment_Date') {
          initialValue = _dateFormatter.format(DateTime.now());
        }
      }
      _controllers[column] = TextEditingController(text: initialValue);
    }

    if (widget.studentId != null) {
      final member = viewModel.getMemberById(widget.studentId!);
      _existingImageUrl = member?.data['Image']?.toString() ?? '';

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateExpiryDateFromMonths();
      });
    }
  }

  int _getNextSerialNumber(MemberViewModel viewModel) {
    if (viewModel.members.isEmpty) return 1;
    
    final maxSerialNumber = viewModel.members.fold<int>(0, (max, member) {
      final srNoStr = member.data['Sr_No']?.toString().trim() ?? '';
      if (srNoStr.isEmpty || srNoStr.length > 5) return max;
      final num = int.tryParse(srNoStr) ?? 0;
      return num > max ? num : max;
    });
    
    return maxSerialNumber + 1;
  }

  @override
  void dispose() {
    if (_controllersInitialized) {
      for (var controller in _controllers.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        title: Text(
          widget.studentId != null ? 'EDIT MEMBER' : 'ADD MEMBER',
          style: GoogleFonts.anton(fontSize: 18.sp, color: const Color(0xFFC3F400), letterSpacing: 1),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1.h),
          child: Divider(height: 1.h, thickness: 1.h, color: Colors.white.withOpacity(0.05)),
        ),
      ),
      body: Consumer<MemberViewModel>(
        builder: (context, viewModel, child) {
          if (viewModel.columns.isEmpty) return _buildEmptyState();
          if (_controllers.isEmpty) return _buildLoadingState();
          return Form(
            key: _formKey,
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(12.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildProfileImagePicker(),
                        SizedBox(height: 12.h),
                        _buildHeader(context),
                        SizedBox(height: 16.h),
                        ..._getFormFields(viewModel),
                      ],
                    ),
                  ),
                ),
                _buildBottomBar(context, viewModel),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _getFormFields(MemberViewModel viewModel) {
    final fields = <Widget>[];
    final nonFeeColumns = viewModel.columns.where((col) => !_isFeePlanColumn(col)).toList();

    int insertIndex = nonFeeColumns.length;
    for (int i = 0; i < nonFeeColumns.length; i++) {
      final col = nonFeeColumns[i].toLowerCase();
      if (col.contains('phone') || col.contains('contact') || col.contains('number')) {
        insertIndex = i + 1;
        break;
      }
    }

    for (int i = 0; i < nonFeeColumns.length; i++) {
      fields.add(_buildField(nonFeeColumns[i]));
      if (i == insertIndex - 1) {
        fields.add(_buildFeePlanDropdown(viewModel));
      }
    }

    if (insertIndex >= nonFeeColumns.length) {
      fields.add(_buildFeePlanDropdown(viewModel));
    }

    return fields;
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

  Future<void> _pickFromCamera() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 75,
    );
    if (picked != null) {
      setState(() => _profileImage = File(picked.path));
    }
  }

  Future<void> _pickFromGallery() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
    );
    if (picked != null) {
      setState(() => _profileImage = File(picked.path));
    }
  }

  Widget _buildProfileImagePicker() {
    return Column(
      children: [
        Center(
          child: Stack(
            children: [
              CircleAvatar(
                radius: 46.w,
                backgroundColor: const Color(0xFF131313),
                backgroundImage:
                    _profileImage != null ? FileImage(_profileImage!) : null,
                child: _profileImage == null
                    ? Icon(Icons.person, size: 42.w, color: const Color(0xFF8E9379))
                    : null,
              ),
            ],
          ),
        ),
        SizedBox(height: 8.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _pickFromCamera,
              icon: Icon(Icons.camera_alt_outlined, size: 18.w, color: const Color(0xFFC3F400)),
              label: Text('Click photo', style: GoogleFonts.anton(fontSize: 12.sp, color: const Color(0xFFC3F400), letterSpacing: 0.5)),
            ),
            SizedBox(width: 8.w),
            TextButton.icon(
              onPressed: _pickFromGallery,
              icon: Icon(Icons.photo_library_outlined, size: 18.w, color: const Color(0xFFC3F400)),
              label: Text('Select file', style: GoogleFonts.anton(fontSize: 12.sp, color: const Color(0xFFC3F400), letterSpacing: 0.5)),
            ),
          ],
        ),
      ],
    );
  }

  void _updateExpiryDateFromMonths() {
    final startDateController = _controllers['Start_Date'];
    final monthsController = _controllers['Months'];
    final dueDateController = _controllers['Due_Date'];
    if (startDateController == null ||
        monthsController == null ||
        dueDateController == null) {
      Logger.w('AutoExpiry', 'Required controllers missing');
      return;
    }
    final startDateStr = startDateController.text.trim();
    final monthsStr = monthsController.text.trim();
    if (startDateStr.isEmpty || monthsStr.isEmpty) return;
    final months = int.tryParse(monthsStr);
    if (months == null || months <= 0 || months > 12) return;
    try {
      final startDate = Member.parseDate(startDateStr) ?? _dateFormatter.parse(startDateStr);
      final finalExpiry = _addMonths(startDate, months).subtract(const Duration(days: 1));
      final newDueDate = _dateFormatter.format(finalExpiry);
      if (dueDateController.text != newDueDate) {
        dueDateController.text = newDueDate;
        if (mounted) setState(() {});
      }
    } catch (e) {
      Logger.w('AutoExpiry', 'Failed to update Due_Date: $e');
    }
  }

  Widget _buildMonthsField(String column, bool isRequired) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: TextFormField(
        controller: _controllers[column],
        decoration: InputDecoration(
          labelText: column,
          labelStyle: GoogleFonts.jetBrainsMono(fontSize: 13.sp, color: const Color(0xFF8E9379), fontWeight: FontWeight.bold),
          hintText: 'Enter months (max 12)',
          hintStyle: TextStyle(fontSize: 11.sp, color: const Color(0xFF8E9379).withOpacity(0.5)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.04)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: const BorderSide(color: Color(0xFFC3F400)),
          ),
          filled: true,
          fillColor: const Color(0xFF131313),
          prefixIcon: Icon(Icons.calendar_month, size: 18.w, color: const Color(0xFF8E9379)),
          suffixIcon: isRequired ? Icon(Icons.circle, color: Colors.red, size: 6.w) : null,
          contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        ),
        style: GoogleFonts.jetBrainsMono(fontSize: 12.sp, color: Colors.white, fontWeight: FontWeight.bold),
        keyboardType: TextInputType.number,
        onChanged: (value) => _updateExpiryDateFromMonths(),
        validator: (value) {
          if (value != null && value.isNotEmpty) {
            final num = int.tryParse(value);
            if (num == null || num <= 0 || num > 12) {
              return 'Months must be between 1 and 12';
            }
          }
          return null;
        },
      ),
    );
  }

  Widget _buildField(String column) {
    final isRequired = _isRequiredField(column);
    final isCalculated = _isCalculatedField(column);
    final isDateField = _isDateField(column);
    final isSerialNumber = column == 'Sr_No';
    final isMonthsField = column == 'Months';
    if (isMonthsField) return _buildMonthsField(column, isRequired);
    if (isDateField && !isCalculated) return _buildDateField(column, isRequired);
    return _buildTextFormField(column, isRequired, isCalculated, isSerialNumber);
  }

  Widget _buildDateField(String column, bool isRequired) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: GestureDetector(
        onTap: () => _selectDate(column),
        child: AbsorbPointer(
          child: TextFormField(
            controller: _controllers[column],
            decoration: InputDecoration(
              labelText: column,
              labelStyle: GoogleFonts.jetBrainsMono(fontSize: 13.sp, color: const Color(0xFF8E9379), fontWeight: FontWeight.bold),
              hintText: 'Select date',
              hintStyle: TextStyle(fontSize: 11.sp, color: const Color(0xFF8E9379).withOpacity(0.5)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6.w),
                borderSide: BorderSide(color: Colors.white.withOpacity(0.04)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6.w),
                borderSide: const BorderSide(color: Color(0xFFC3F400)),
              ),
              filled: true,
              fillColor: const Color(0xFF131313),
              prefixIcon: Icon(Icons.calendar_today_outlined, size: 18.w, color: const Color(0xFF8E9379)),
              suffixIcon: isRequired
                  ? Icon(Icons.circle, color: Colors.red, size: 6.w)
                  : null,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            ),
            style: GoogleFonts.jetBrainsMono(fontSize: 12.sp, color: Colors.white, fontWeight: FontWeight.bold),
            validator: (value) {
              if (isRequired && (value == null || value.trim().isEmpty)) {
                return '$column is required';
              }
              return null;
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTextFormField(
      String column, bool isRequired, bool isCalculated, bool isSerialNumber) {
    final isDisabled = isCalculated || isSerialNumber;
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: TextFormField(
        controller: _controllers[column],
        enabled: !isDisabled,
        readOnly: isDisabled,
        decoration: InputDecoration(
          labelText: column,
          labelStyle: GoogleFonts.jetBrainsMono(fontSize: 13.sp, color: const Color(0xFF8E9379), fontWeight: FontWeight.bold),
          hintText: isCalculated
              ? 'Auto-calculated'
              : isSerialNumber
                  ? 'Auto-generated'
                  : 'Enter ${column.toLowerCase()}',
          hintStyle: TextStyle(fontSize: 11.sp, color: const Color(0xFF8E9379).withOpacity(0.5)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.04)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: const BorderSide(color: Color(0xFFC3F400)),
          ),
          filled: true,
          fillColor: isDisabled
              ? const Color(0xFF0F0F0F)
              : const Color(0xFF131313),
          prefixIcon: Icon(_getFieldIcon(column), size: 18.w, color: const Color(0xFF8E9379)),
          suffixIcon: isRequired
              ? Icon(Icons.circle, color: Colors.red, size: 6.w)
              : null,
          contentPadding:
              EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        ),
        style: GoogleFonts.jetBrainsMono(
          fontSize: 12.sp,
          color: isDisabled
              ? const Color(0xFF8E9379)
              : Colors.white,
          fontWeight: FontWeight.bold,
        ),
        validator: (value) => _validateField(column, value, isRequired),
        keyboardType: _getKeyboardType(column),
      ),
    );
  }

  String? _validateField(String column, String? value, bool isRequired) {
    if (isRequired && (value == null || value.trim().isEmpty)) {
      return '$column is required';
    }
    return null;
  }

  bool _isDateField(String column) {
    final lower = column.toLowerCase();
    if (column == 'Start_Date' ||
        column == 'Due_Date' ||
        column == 'Payment_Date') {
      return true;
    }
    if ((lower.contains('date') || lower.contains('due')) &&
        !lower.contains('paid') &&
        !lower.contains('payment')) {
      return true;
    }
    return false;
  }

  Future<void> _selectDate(String column) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _parseExistingDate(_controllers[column]?.text ?? ''),
      firstDate: DateTime(1900),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFFC3F400),
            onPrimary: Color(0xFF161E00),
            surface: Color(0xFF131313),
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      _controllers[column]?.text = _dateFormatter.format(picked);
      if (column == 'Start_Date') _updateExpiryDateFromMonths();
    }
  }

  DateTime _parseExistingDate(String dateStr) {
    if (dateStr.isEmpty) return DateTime.now();
    final parsed = Member.parseDate(dateStr);
    return parsed ?? DateTime.now();
  }

  bool _isRequiredField(String column) {
    if (_isFeePlanColumn(column)) return false;
    final lower = column.toLowerCase();
    return lower.contains('name') &&
        !lower.contains('school') &&
        !lower.contains('plan');
  }

  bool _isCalculatedField(String column) {
    final lower = column.toLowerCase();
    return lower.contains('revenue') ||
        (lower.contains('pending') && lower.contains('fee')) ||
        (lower.contains('balance') && lower.contains('fee'));
  }

  bool _isFeePlanColumn(String column) => _feePlans.containsKey(column);

  IconData _getFieldIcon(String column) {
    final lower = column.toLowerCase();
    if (lower.contains('name')) return Icons.person_outline;
    if (lower.contains('phone') || lower.contains('contact')) {
      return Icons.phone_outlined;
    }
    if (lower.contains('email')) return Icons.email_outlined;
    if (lower.contains('date') || lower.contains('due')) {
      return Icons.calendar_today_outlined;
    }
    if (lower.contains('fee') || lower.contains('amount')) {
      return Icons.currency_rupee;
    }
    return Icons.edit_outlined;
  }

  TextInputType _getKeyboardType(String column) {
    final lower = column.toLowerCase();
    if (lower.contains('phone') || lower.contains('contact')) {
      return TextInputType.phone;
    }
    if (lower.contains('email')) return TextInputType.emailAddress;
    if (lower.contains('fee') ||
        lower.contains('amount') ||
        lower.contains('number')) {
      return TextInputType.number;
    }
    return TextInputType.text;
  }

  Widget _buildFeePlanDropdown(MemberViewModel viewModel) {
    String? currentSelection;
    for (final plan in _feePlans.keys) {
      final controller = _controllers[plan];
      if (controller?.text.trim() == _feePlans[plan]!.toString()) {
        currentSelection = plan;
        break;
      }
    }

    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: DropdownButtonFormField<String>(
        initialValue: currentSelection,
        dropdownColor: const Color(0xFF131313),
        decoration: InputDecoration(
          labelText: 'Select Membership Plan',
          labelStyle: GoogleFonts.jetBrainsMono(fontSize: 13.sp, color: const Color(0xFF8E9379), fontWeight: FontWeight.bold),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.04)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6.w),
            borderSide: const BorderSide(color: Color(0xFFC3F400)),
          ),
          filled: true,
          fillColor: const Color(0xFF131313),
          prefixIcon: Icon(Icons.list_alt, size: 18.w, color: const Color(0xFF8E9379)),
          contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        ),
        items: _feePlans.entries.map((e) {
          return DropdownMenuItem(
            value: e.key,
            child: Text(
              '${e.key.replaceAll('_', ' ')} (₹${e.value})',
              style: TextStyle(color: Colors.white, fontSize: 12.sp),
            ),
          );
        }).toList(),
        onChanged: (String? selectedPlan) {
          if (selectedPlan == null) return;

          for (final plan in _feePlans.keys) {
            _controllers[plan]?.text = '';
          }

          final feeCtrl = _controllers[selectedPlan];
          if (feeCtrl != null) {
            feeCtrl.text = _feePlans[selectedPlan]!.toString();
          }

          final startCtrl = _controllers['Start_Date'];
          if (startCtrl != null && startCtrl.text.trim().isEmpty) {
            startCtrl.text = _dateFormatter.format(DateTime.now());
          }

          final monthsCtrl = _controllers['Months'];
          if (monthsCtrl != null) {
            final months = _planToMonths[selectedPlan];
            if (months != null) {
              monthsCtrl.text = months.toString();
              _updateExpiryDateFromMonths();
            }
          }

          if (mounted) setState(() {});
        },
        validator: (value) {
          bool hasValidFee = _feePlans.entries.any((entry) {
            String? text = _controllers[entry.key]?.text.trim();
            return text == entry.value.toString();
          });
          if (!hasValidFee) {
            return 'Please select a membership plan';
          }
          return null;
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 56.w, color: Colors.grey[400]),
          SizedBox(height: 12.h),
          Text('No data structure available',
              style: TextStyle(fontSize: 14.sp, color: Colors.grey[600])),
          SizedBox(height: 6.h),
          Text('Please upload an Excel file first',
              style: TextStyle(fontSize: 12.sp, color: Colors.grey[500])),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.black87, strokeWidth: 2.w),
          SizedBox(height: 12.h),
          Text('Initializing form...',
              style: TextStyle(color: Colors.black54, fontSize: 12.sp)),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: const Color(0xFF131313),
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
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
              widget.studentId != null
                  ? Icons.edit_outlined
                  : Icons.person_add_outlined,
              color: const Color(0xFFC3F400),
              size: 20.w,
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.studentId != null ? 'EDIT MEMBER' : 'ADD NEW MEMBER',
                  style: GoogleFonts.anton(
                      fontSize: 16.sp,
                      color: Colors.white,
                      letterSpacing: 0.5),
                ),
                SizedBox(height: 2.h),
                Text(
                  widget.studentId != null
                      ? 'Update member information'
                      : 'Fill in the member details below',
                  style: GoogleFonts.jetBrainsMono(fontSize: 11.sp, color: const Color(0xFF8E9379)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, MemberViewModel viewModel) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: const Color(0xFF131313),
        border: Border(top: BorderSide(color: Colors.white.withOpacity(0.05))),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSaving ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  side: BorderSide(color: Colors.white.withOpacity(0.1)),
                  shape:
                      RoundedRectangleBorder(borderRadius: BorderRadius.circular(6.w)),
                ),
                child: Text('CANCEL',
                    style: GoogleFonts.anton(
                        fontSize: 14.sp,
                        color: Colors.white70,
                        letterSpacing: 0.5)),
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: ElevatedButton(
                onPressed: _isSaving ? null : () => _saveMember(viewModel),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isSaving ? Colors.grey[800] : const Color(0xFFC3F400),
                  foregroundColor: const Color(0xFF161E00),
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  shape:
                      RoundedRectangleBorder(borderRadius: BorderRadius.circular(6.w)),
                  elevation: 0,
                ),
                child: Text(
                  _isSaving
                      ? 'SAVING...'
                      : (widget.studentId != null ? 'UPDATE' : 'SAVE'),
                  style: GoogleFonts.anton(fontSize: 14.sp, letterSpacing: 0.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _saveMember(MemberViewModel viewModel) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isSaving) return;
    setState(() => _isSaving = true);

    String? newImageUrl;

    try {
      if (_profileImage != null) {
        final storageService = SupabaseStorageService();
        final memberId = widget.studentId ?? DateTime.now().millisecondsSinceEpoch.toString();
        newImageUrl = await storageService.uploadMemberImage(_profileImage!, memberId);

        if (_existingImageUrl != null && _existingImageUrl!.contains('supabase')) {
          await storageService.deleteImageByUrl(_existingImageUrl!);
        }
      } else {
        newImageUrl = _existingImageUrl;
      }

      final studentData = _collectMemberData(viewModel);
      studentData['Image'] = newImageUrl ?? '';

      if (widget.studentId != null) {
        await _updateExistingMember(viewModel, studentData);
      } else {
        await _addNewMember(viewModel, studentData);
      }

      if (mounted) {
        _showSuccessToast(widget.studentId != null);
        Navigator.pop(context);
      }
    } catch (e) {
      Logger.e('SaveMember', 'Error saving member', e);
      if (mounted) {
        setState(() => _isSaving = false);
        _showErrorToast(e.toString());
      }

      if (_profileImage != null && newImageUrl != null && newImageUrl.contains('supabase')) {
        try {
          await SupabaseStorageService().deleteImageByUrl(newImageUrl);
        } catch (cleanupError) {
          Logger.w('SaveMember', 'Failed to rollback uploaded image: $cleanupError');
        }
      }
    }
  }

  Map<String, dynamic> _collectMemberData(MemberViewModel viewModel) {
    final studentData = <String, dynamic>{};
    for (String column in viewModel.columns) {
      final value = _controllers[column]?.text ?? '';
      if (column == 'Sr_No' && value.isNotEmpty) {
        studentData[column] = int.tryParse(value)?.toString() ?? value;
      } else {
        studentData[column] = value;
      }
    }
    return studentData;
  }

  Future<void> _updateExistingMember(
      MemberViewModel viewModel, Map<String, dynamic> studentData) async {
    final existingStudent = viewModel.getMemberById(widget.studentId!);
    if (existingStudent == null) throw Exception('Member not found');

    if (studentData['Sr_No'] == null ||
        studentData['Sr_No'].toString().trim().isEmpty) {
      studentData['Sr_No'] = existingStudent.data['Sr_No']?.toString() ?? '';
    }

    final updatedStudent = Member.fromMap(studentData, existingStudent.id);
    await viewModel.updateMember(updatedStudent);
  }

  Future<void> _addNewMember(
      MemberViewModel viewModel, Map<String, dynamic> studentData) async {
    final uniqueId = DateTime.now().millisecondsSinceEpoch.toString();
    final newStudent = Member.fromMap(studentData, uniqueId);
    await viewModel.addMember(newStudent);
  }

  void _showSuccessToast(bool isUpdate) {
    Fluttertoast.showToast(
      msg: isUpdate ? 'Member updated successfully' : 'Member added successfully',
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
