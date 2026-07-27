import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/member.dart';
import '../viewmodels/member_viewmodel.dart';

class RenewalPage extends StatefulWidget {
  final Member member;

  const RenewalPage({super.key, required this.member});

  @override
  State<RenewalPage> createState() => _RenewalPageState();
}

class _RenewalPageState extends State<RenewalPage> {
  final DateFormat _dateFormatter = DateFormat('d-M-yyyy');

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

  String? _selectedPlan;
  late DateTime _selectedPaymentDate;
  late DateTime _selectedStartDate;
  late DateTime _selectedExpiryDate;
  bool _isUpdating = false;
  bool _markAsPaid = true;

  @override
  void initState() {
    super.initState();

    // Auto-detect current plan from raw data
    for (final plan in _feePlans.keys) {
      final storedValue = widget.member.data[plan]?.toString().trim();
      if (storedValue == _feePlans[plan]!.toString()) {
        _selectedPlan = plan;
        break;
      }
    }
    // Default to first if none detected
    _selectedPlan ??= _feePlans.keys.first;

    _selectedPaymentDate = DateTime.now();
    _selectedStartDate = widget.member.membershipExpiryDate != null
        ? widget.member.membershipExpiryDate!.add(const Duration(days: 1))
        : DateTime.now();

    _recalculateExpiry();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _recalculateExpiry() {
    if (_selectedPlan == null) return;
    final months = _planToMonths[_selectedPlan!] ?? 1;
    
    setState(() {
      _selectedExpiryDate = _addMonths(_selectedStartDate, months).subtract(const Duration(days: 1));
    });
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

  String _formatPlanName(String plan) {
    return plan
        .replaceAll('Cardio_Weight', 'Cardio + Weight')
        .replaceAll('Weight', 'Weight Training')
        .replaceAll('_Month', ' (1 Month)')
        .replaceAll('_Quarterly', ' (Quarterly)')
        .replaceAll('_HalfYear', ' (Half-Yearly)')
        .replaceAll('_Yearly', ' (Yearly)');
  }

  Widget _buildInitialsAvatar(String name, bool isExpired) {
    final initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase();
    return Container(
      color: isExpired ? const Color(0xFF3A1F1F) : const Color(0xFF1F3A22),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            color: isExpired ? const Color(0xFFFFA5A5) : const Color(0xFFC3F400),
            fontWeight: FontWeight.w600,
            fontSize: 16.sp,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  ({String title, String subtitle}) _getCompactPlanInfo(String plan) {
    if (plan.startsWith('Cardio_Weight')) {
      final sub = plan.replaceFirst('Cardio_Weight_', '');
      return (
        title: 'CARDIO+WT',
        subtitle: _monthsLabel(sub),
      );
    } else {
      final sub = plan.replaceFirst('Weight_', '');
      return (
        title: 'WEIGHT',
        subtitle: _monthsLabel(sub),
      );
    }
  }

  String _monthsLabel(String key) {
    switch (key) {
      case 'Month': return '1 MONTH';
      case 'Quarterly': return '3 MONTHS';
      case 'HalfYear': return '6 MONTHS';
      case 'Yearly': return '12 MONTHS';
      default: return '1 MONTH';
    }
  }

  Future<void> _selectDate(BuildContext context, DateTime initial, ValueChanged<DateTime> onPicked, {DateTime? firstDate}) async {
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
              primary: Color(0xFFC3F400),
              onPrimary: Color(0xFF161E00),
              surface: Color(0xFF131313),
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
    if (_selectedPlan == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a membership plan'), backgroundColor: Colors.red),
      );
      return;
    }
    final months = _planToMonths[_selectedPlan!] ?? 1;

    setState(() => _isUpdating = true);

    try {
      final updatedData = Map<String, dynamic>.from(widget.member.data);

      // Clean old plans
      for (final plan in _feePlans.keys) {
        updatedData[plan] = '';
      }
      
      // Update with new plan and details
      updatedData[_selectedPlan!] = _feePlans[_selectedPlan!]!.toString();
      updatedData['Months'] = months.toString();
      updatedData['Start_Date'] = _dateFormatter.format(_selectedStartDate);
      updatedData['Due_Date'] = _dateFormatter.format(_selectedExpiryDate);
      
      if (_markAsPaid) {
        updatedData['Payment_Date'] = _dateFormatter.format(_selectedPaymentDate);
      } else {
        updatedData['Payment_Date'] = '';
      }

      final newFee = (_feePlans[_selectedPlan!] ?? 0).toDouble();
      final updatedMember = widget.member.copyWith(
        rawData: updatedData,
        joiningDate: _selectedStartDate,
        membershipExpiryDate: _selectedExpiryDate,
        membershipFees: newFee,
        clearPaymentDate: !_markAsPaid,
        paymentDate: _markAsPaid ? _selectedPaymentDate : null,
      );

      final viewModel = Provider.of<MemberViewModel>(context, listen: false);
      await viewModel.updateMember(updatedMember);

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      setState(() => _isUpdating = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to renew membership: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'RENEW MEMBERSHIP',
          style: GoogleFonts.anton(
            letterSpacing: 1.5,
            fontSize: 18.sp,
            color: const Color(0xFFC3F400),
          ),
        ),
      ),
      body: _isUpdating
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFC3F400)))
          : SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Member Info Header Card with Avatar and Name
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131313),
                      border: Border.all(color: Colors.white.withOpacity(0.04), width: 1),
                      borderRadius: BorderRadius.circular(8.w),
                    ),
                    child: Row(
                      children: [
                        // Avatar
                        Container(
                          width: 54.w,
                          height: 54.w,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4.w),
                            border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3.w),
                            child: widget.member.imageUrl != null
                                ? CachedNetworkImage(
                                    imageUrl: widget.member.imageUrl!,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => _buildInitialsAvatar(widget.member.name, false),
                                    errorWidget: (context, url, error) => _buildInitialsAvatar(widget.member.name, false),
                                  )
                                : _buildInitialsAvatar(widget.member.name, false),
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.member.name.toUpperCase(),
                                style: GoogleFonts.anton(
                                  fontSize: 18.sp,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              SizedBox(height: 4.h),
                              Row(
                                children: [
                                  Text(
                                    'SR NO: ${widget.member.data['Sr_No'] ?? (widget.member.id.length > 8 ? widget.member.id.substring(0, 8) : widget.member.id)}',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 11.sp,
                                      color: const Color(0xFF8E9379),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (widget.member.membershipExpiryDate != null)
                                    Text(
                                      'EXPIRY: ${_dateFormatter.format(widget.member.membershipExpiryDate!)}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 11.sp,
                                        color: widget.member.membershipExpiryDate!.isBefore(DateTime.now())
                                            ? const Color(0xFFFFA5A5)
                                            : const Color(0xFFC3F400),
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

                  // Plans 3-column square grid
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8.w,
                      mainAxisSpacing: 8.h,
                      childAspectRatio: 1.05,
                    ),
                    itemCount: _feePlans.length,
                    itemBuilder: (context, index) {
                      final planKey = _feePlans.keys.elementAt(index);
                      final planValue = _feePlans[planKey]!;
                      final isSelected = _selectedPlan == planKey;
                      final info = _getCompactPlanInfo(planKey);
                      
                      return InkWell(
                        onTap: () {
                          setState(() {
                            _selectedPlan = planKey;
                            _recalculateExpiry();
                          });
                        },
                        borderRadius: BorderRadius.circular(6.w),
                        child: Container(
                          padding: EdgeInsets.all(6.w),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFF1E2600) : const Color(0xFF131313),
                            border: Border.all(
                              color: isSelected ? const Color(0xFFC3F400) : Colors.white.withOpacity(0.04),
                              width: 1.2,
                            ),
                            borderRadius: BorderRadius.circular(6.w),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  info.title,
                                  style: GoogleFonts.anton(
                                    color: isSelected ? const Color(0xFFC3F400) : const Color(0xFF8E9379),
                                    fontSize: 10.sp,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              SizedBox(height: 2.h),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  info.subtitle,
                                  style: GoogleFonts.anton(
                                    color: isSelected ? const Color(0xFFC3F400) : Colors.white,
                                    fontSize: 12.sp,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              SizedBox(height: 6.h),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '₹$planValue',
                                  style: GoogleFonts.jetBrainsMono(
                                    color: isSelected ? const Color(0xFFC3F400) : const Color(0xFF8E9379),
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),



                  SizedBox(height: 20.h),
                  _buildSectionTitle('DATES'),
                  SizedBox(height: 8.h),

                  // Mark as Paid Switch Row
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
                        activeThumbColor: const Color(0xFFC3F400),
                        activeTrackColor: const Color(0xFF1E2600),
                        inactiveThumbColor: const Color(0xFF8E9379),
                        inactiveTrackColor: const Color(0xFF131313),
                      ),
                    ],
                  ),
                  SizedBox(height: 8.h),

                  // Dates layout (Payment and Start Dates side by side)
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
                              (date) => setState(() => _selectedPaymentDate = date),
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
                            (date) => setState(() {
                              _selectedStartDate = date;
                              _recalculateExpiry();
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),

                  SizedBox(height: 24.h),

                  // New Expiry Preview Card
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(16.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111700),
                      border: Border.all(color: const Color(0xFFC3F400).withOpacity(0.3), width: 1.2),
                      borderRadius: BorderRadius.circular(8.w),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'NEW EXPIRY DATE',
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: const Color(0xFF8E9379),
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          _dateFormatter.format(_selectedExpiryDate),
                          style: GoogleFonts.anton(
                            fontSize: 26.sp,
                            color: const Color(0xFFC3F400),
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: 30.h),

                  // Confirm button
                  SizedBox(
                    width: double.infinity,
                    height: 52.h,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC3F400),
                        foregroundColor: const Color(0xFF161E00),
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
        color: const Color(0xFF8E9379),
        fontSize: 12.sp,
        letterSpacing: 1,
      ),
    );
  }

  Widget _buildDatePickerTile(String label, DateTime date, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6.w),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        decoration: BoxDecoration(
          color: const Color(0xFF131313),
          border: Border.all(color: Colors.white.withOpacity(0.04), width: 1),
          borderRadius: BorderRadius.circular(6.w),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18.w, color: const Color(0xFF8E9379)),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10.sp,
                      color: const Color(0xFF8E9379),
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    _dateFormatter.format(date),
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
