import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../viewmodels/member_viewmodel.dart';
import '../views/add_edit_member_page.dart';
import '../models/member.dart';
import '../features/members/domain/membership_history.dart';
import 'renewal_page.dart';
import '../utils/sharing_utils.dart';

class MemberDetailPage extends StatefulWidget {
  final String studentId;

  const MemberDetailPage({super.key, required this.studentId});

  @override
  State<MemberDetailPage> createState() => _MemberDetailPageState();
}

class _MemberDetailPageState extends State<MemberDetailPage> {
  late Future<List<MembershipHistoryModel>> _historyFuture;
  final DateFormat _dateFormatter = DateFormat('d-M-yyyy');

  @override
  void initState() {
    super.initState();
    _historyFuture = Provider.of<MemberViewModel>(context, listen: false)
        .fetchMembershipHistory(widget.studentId);
  }

  void _refreshHistory() {
    setState(() {
      _historyFuture = Provider.of<MemberViewModel>(context, listen: false)
          .fetchMembershipHistory(widget.studentId);
    });
  }

  String _getMembershipPlanName(Member member) {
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
      final value = member.data[col]?.toString().trim();
      if (value != null && value.isNotEmpty && value != '0') {
        return _formatPlanName(col);
      }
    }
    return 'No Plan Configured';
  }

  String _formatPlanName(String raw) {
    return raw
        .replaceAll('_', ' ')
        .replaceAll('Weight', 'Weight Training')
        .replaceAll('Cardio', 'Cardio')
        .replaceAll('Month', '1 Month')
        .replaceAll('Quarterly', 'Quarterly')
        .replaceAll('HalfYear', 'Half-Yearly')
        .replaceAll('Yearly', 'Yearly');
  }



  Future<void> _showCollectPaymentDialog(BuildContext context, Member student) async {
    DateTime selectedPaymentDate = DateTime.now();
    bool isUpdating = false;
    final DateFormat dialogDateFormatter = DateFormat('M/d/yyyy');

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) {
            FocusManager.instance.primaryFocus?.unfocus();
          },
          child: StatefulBuilder(
            builder: (builderContext, setDialogState) {
              return AlertDialog(
                title: Text(
                  'COLLECT PAYMENT',
                  style: GoogleFonts.anton(letterSpacing: 1.5),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name.toUpperCase(),
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 14.sp,
                        color: const Color(0xFFC3F400),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 12.h),
                    Text(
                      'Select the date payment was received.',
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: const Color(0xFFE5E2E1),
                      ),
                    ),
                    SizedBox(height: 16.h),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () async {
                          FocusManager.instance.primaryFocus?.unfocus();
                          await Future.delayed(const Duration(milliseconds: 100));
                          if (!builderContext.mounted) return;
                          final date = await showDatePicker(
                            context: builderContext,
                            initialDate: selectedPaymentDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2030),
                          );
                          if (date != null && builderContext.mounted) {
                            setDialogState(() => selectedPaymentDate = date);
                          }
                        },
                        borderRadius: BorderRadius.circular(4.w),
                        child: Container(
                          padding: EdgeInsets.all(12.w),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white10),
                            borderRadius: BorderRadius.circular(4.w),
                            color: const Color(0xFF131313),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.payment_outlined, size: 20.w, color: const Color(0xFF8E9379)),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Payment Date',
                                      style: TextStyle(
                                        fontSize: 11.sp,
                                        color: const Color(0xFF8E9379),
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      dialogDateFormatter.format(selectedPaymentDate),
                                      style: TextStyle(
                                        fontSize: 13.sp,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 18.w,
                                color: const Color(0xFF8E9379),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop(false);
                    },
                    child: Text(
                      'CANCEL',
                      style: GoogleFonts.anton(color: Colors.white70, fontSize: 14.sp),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isUpdating ? Colors.grey[800] : const Color(0xFFC3F400),
                      foregroundColor: const Color(0xFF161E00),
                      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 10.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4.w),
                      ),
                    ),
                    onPressed: isUpdating ? null : () async {
                      setDialogState(() => isUpdating = true);

                      try {
                        final updatedData = Map<String, dynamic>.from(student.data);
                        updatedData['Payment_Date'] = dialogDateFormatter.format(selectedPaymentDate);

                        final updatedMember = student.copyWith(
                          rawData: updatedData,
                          paymentDate: selectedPaymentDate,
                        );

                        final viewModel = Provider.of<MemberViewModel>(context, listen: false);
                        await viewModel.updateMember(updatedMember);

                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop(true);
                        }
                      } catch (e) {
                        debugPrint('Error collecting payment: $e');
                        if (builderContext.mounted) {
                          setDialogState(() => isUpdating = false);
                        }
                      }
                    },
                    child: isUpdating 
                        ? SizedBox(
                            width: 16.w,
                            height: 16.w,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF161E00)),
                            ),
                          )
                        : Text('CONFIRM', style: GoogleFonts.anton(fontSize: 14.sp)),
                  ),
                ],
              );
            },
          ),
        );
      },
    );

    if (result == true) {
      _refreshHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0A0A),
        appBar: AppBar(
          title: Text(
            'MEMBER PROFILE',
            style: GoogleFonts.anton(fontSize: 18.sp, letterSpacing: 1),
          ),
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: const Color(0xFFC3F400),
          actions: [
            Consumer<MemberViewModel>(
              builder: (context, viewModel, child) {
                final student = viewModel.getMemberById(widget.studentId);
                if (student != null) {
                  return PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, size: 24.w, color: const Color(0xFFE5E2E1)),
                    onSelected: (value) async {
                      switch (value) {
                        case 'edit':
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => AddEditMemberPage(studentId: widget.studentId),
                            ),
                          );
                          _refreshHistory();
                          break;
                        case 'delete':
                          _showDeleteDialog(context, viewModel, student);
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 20.w, color: Colors.white),
                            SizedBox(width: 12.w),
                            Text('EDIT PROFILE', style: GoogleFonts.anton(fontSize: 12.sp, color: Colors.white, letterSpacing: 0.5)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 20.w,
                              color: const Color(0xFFFFA5A5),
                            ),
                            SizedBox(width: 12.w),
                            Text(
                              'DELETE MEMBER',
                              style: GoogleFonts.anton(
                                color: const Color(0xFFFFA5A5),
                                fontSize: 12.sp,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ],
        ),
        body: Selector<MemberViewModel, Member?>(
          selector: (_, vm) => vm.getMemberById(widget.studentId),
          builder: (context, student, _) {
            if (student == null) {
              return Center(
                child: Text(
                  'Member not found',
                  style: GoogleFonts.anton(color: const Color(0xFF8E9379), fontSize: 14.sp, letterSpacing: 1),
                ),
              );
            }

            final now = DateTime.now();
            final expiryDate = student.membershipExpiryDate;
            final remainingDays = expiryDate?.difference(now).inDays;
            final isExpired = remainingDays != null && remainingDays < 0;

            final isUnpaid = student.membershipExpiryDate != null &&
                remainingDays != null &&
                remainingDays >= 0 &&
                student.membershipFees > 0 &&
                student.paymentDate == null;

            return NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) {
                return [
                  SliverToBoxAdapter(
                    child: _buildHeaderCard(context, student, isExpired, isUnpaid, remainingDays),
                  ),
                ];
              },
              body: Column(
                children: [
                  TabBar(
                    tabs: const [
                      Tab(
                        icon: Icon(Icons.person_outline),
                        text: 'OVERVIEW',
                      ),
                      Tab(
                        icon: Icon(Icons.history_outlined),
                        text: 'PAYMENT HISTORY',
                      ),
                    ],
                    indicatorColor: const Color(0xFFC3F400),
                    labelColor: const Color(0xFFC3F400),
                    unselectedLabelColor: const Color(0xFF8E9379),
                    indicatorSize: TabBarIndicatorSize.tab,
                    labelStyle: GoogleFonts.anton(fontSize: 12.sp, letterSpacing: 1),
                    unselectedLabelStyle: GoogleFonts.anton(fontSize: 12.sp, letterSpacing: 1),
                    dividerColor: Colors.white.withOpacity(0.05),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildOverviewTab(context, student),
                        _buildHistoryTab(context, student),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeaderCard(
    BuildContext context,
    Member student,
    bool isExpired,
    bool isUnpaid,
    int? remainingDays,
  ) {
    final statusColor = isUnpaid
        ? const Color(0xFFFFA5A5)
        : isExpired
            ? const Color(0xFFFFA5A5)
            : const Color(0xFFC3F400);

    final statusBgColor = isUnpaid
        ? const Color(0xFF3A1F1F)
        : isExpired
            ? const Color(0xFF3A1F1F)
            : const Color(0xFF1F3A22);

    final statusText = isUnpaid
        ? 'PAYMENT PENDING'
        : isExpired
            ? 'EXPIRED ${remainingDays?.abs() ?? 0} DAYS AGO'
            : '${remainingDays ?? 0} DAYS REMAINING';

    final planName = _getMembershipPlanName(student);
    final srNo = student.data['Sr_No']?.toString() ?? student.id;

    return Container(
      margin: EdgeInsets.all(16.w),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.white.withOpacity(0.08), width: 1),
      ),
      child: Column(
        children: [
          // Row 1: Profile Image + Name + Status Tag
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile image container
              Container(
                width: 90.w,
                height: 90.w,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4.w),
                  border: Border.all(color: statusColor, width: 2.w),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2.w),
                  child: student.imageUrl != null
                      ? CachedNetworkImage(
                          imageUrl: student.imageUrl!,
                          cacheKey: 'member_${student.data['Sr_No'] ?? student.id}_header_new',
                          fit: BoxFit.cover,
                          placeholder: (context, url) => _buildFallbackAvatar(student.name, statusBgColor, statusColor),
                          errorWidget: (context, url, error) => _buildFallbackAvatar(student.name, statusBgColor, statusColor),
                        )
                      : _buildFallbackAvatar(student.name, statusBgColor, statusColor),
                ),
              ),
              SizedBox(width: 16.w),
              // Name and ID details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name.toUpperCase(),
                      style: GoogleFonts.anton(
                        textStyle: TextStyle(
                          fontSize: 22.sp,
                          color: Colors.white,
                          letterSpacing: 0.5,
                          height: 1.1,
                        ),
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'ID: $srNo • JOINED: ${student.joiningDate != null ? _dateFormatter.format(student.joiningDate!).toUpperCase() : "N/A"}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.sp,
                        color: const Color(0xFFC4C9AC),
                      ),
                    ),
                    SizedBox(height: 12.h),
                    // Status Badge
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: statusBgColor,
                        borderRadius: BorderRadius.circular(2.w),
                        border: Border.all(color: statusColor.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6.w,
                            height: 6.w,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            statusText,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 9.sp,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          SizedBox(height: 20.h),
          Divider(color: Colors.white.withOpacity(0.05), height: 1),
          SizedBox(height: 16.h),

          // Metrics grid: Plan, Fee, Joining Date, Expiry Date
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10.h,
            crossAxisSpacing: 10.w,
            childAspectRatio: 2.2,
            children: [
              _buildMetricItem('PLAN', planName.toUpperCase()),
              _buildMetricItem('FEES', '₹${student.membershipFees.toStringAsFixed(0)}'),
              _buildMetricItem(
                'JOINING DATE',
                student.joiningDate != null ? _dateFormatter.format(student.joiningDate!) : 'N/A',
              ),
              _buildMetricItem(
                'EXPIRY DATE',
                student.membershipExpiryDate != null ? _dateFormatter.format(student.membershipExpiryDate!) : 'N/A',
                valueColor: isExpired ? const Color(0xFFFFA5A5) : const Color(0xFFC3F400),
              ),
            ],
          ),

          if (isUnpaid || isExpired) ...[
            SizedBox(height: 16.h),
            Divider(color: Colors.white.withOpacity(0.05), height: 1),
            SizedBox(height: 12.h),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => RenewalPage(member: student),
                        ),
                      );
                      if (result == true) {
                        _refreshHistory();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC3F400),
                      foregroundColor: const Color(0xFF161E00),
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6.w),
                      ),
                      elevation: 0,
                    ),
                    icon: Icon(Icons.account_balance_wallet_outlined, size: 16.w),
                    label: Text(
                      isUnpaid ? 'COLLECT PAYMENT' : 'RENEW MEMBERSHIP',
                      style: GoogleFonts.anton(fontSize: 12.sp, letterSpacing: 0.5),
                    ),
                  ),
                ),
                SizedBox(width: 8.w),
                Container(
                  width: 44.w,
                  height: 44.w,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F3A22),
                    borderRadius: BorderRadius.circular(6.w),
                    border: Border.all(color: const Color(0xFFC3F400).withOpacity(0.3)),
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => SharingUtils.sendWhatsApp(context, student),
                    icon: Icon(Icons.chat, color: const Color(0xFFC3F400), size: 18.w),
                    tooltip: 'Send WhatsApp Reminder',
                  ),
                ),
                SizedBox(width: 8.w),
                Container(
                  width: 44.w,
                  height: 44.w,
                  decoration: BoxDecoration(
                    color: const Color(0xFF131313),
                    borderRadius: BorderRadius.circular(6.w),
                    border: Border.all(color: Colors.white.withOpacity(0.05)),
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => SharingUtils.sendSms(context, student),
                    icon: Icon(Icons.message_outlined, color: const Color(0xFF8E9379), size: 18.w),
                    tooltip: 'Send SMS Reminder',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricItem(String label, String value, {Color? valueColor}) {
    return Container(
      padding: EdgeInsets.all(8.w),
      decoration: BoxDecoration(
        color: const Color(0xFF131313),
        border: Border.all(color: Colors.white.withOpacity(0.04), width: 1),
        borderRadius: BorderRadius.circular(4.w),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 8.sp,
              color: const Color(0xFF8E9379),
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 2.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: GoogleFonts.anton(
                fontSize: 13.sp,
                color: valueColor ?? Colors.white,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackAvatar(String name, Color bgColor, Color textColor) {
    final initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase();
    return Container(
      color: bgColor,
      child: Center(
        child: Text(
          initials,
          style: GoogleFonts.anton(
            fontSize: 24.sp,
            fontWeight: FontWeight.bold,
            color: textColor,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, Member student) {
    final phoneNo = student.data['Phone_No']?.toString() ?? student.contactNumber;
    final srNo = student.data['Sr_No']?.toString() ?? student.id;

    return SingleChildScrollView(
      padding: EdgeInsets.all(16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoSection(
            context,
            'BASIC DETAILS',
            Icons.info_outline,
            [
              _buildDetailItem(context, 'Serial Number', srNo.isNotEmpty ? srNo : 'Not Set'),
              _buildDetailItem(context, 'Full Name', student.name),
              _buildDetailItem(context, 'Phone Number', phoneNo.isNotEmpty ? phoneNo : 'Not Set'),
            ],
          ),
          SizedBox(height: 16.h),
          _buildInfoSection(
            context,
            'MEMBERSHIP DETAILS',
            Icons.card_membership_outlined,
            [
              _buildDetailItem(
                context,
                'Start Date',
                student.joiningDate != null ? _dateFormatter.format(student.joiningDate!) : 'Not Set',
              ),
              _buildDetailItem(
                context,
                'Expiry Date',
                student.membershipExpiryDate != null
                    ? _dateFormatter.format(student.membershipExpiryDate!)
                    : 'Not Set',
              ),
              _buildDetailItem(
                context,
                'Payment Date',
                student.paymentDate != null ? _dateFormatter.format(student.paymentDate!) : 'Payment Pending',
                valueColor: student.paymentDate == null ? const Color(0xFFFFA5A5) : null,
              ),
              _buildDetailItem(
                context,
                'Cycle Duration',
                student.data['Months'] != null ? '${student.data['Months']} Months' : 'Not Set',
              ),
            ],
          ),
          SizedBox(height: 16.h),
          _buildActivePlansSection(context, student),
        ],
      ),
    );
  }

  Widget _buildInfoSection(
    BuildContext context,
    String title,
    IconData icon,
    List<Widget> children,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20.w, color: const Color(0xFFC3F400)),
              SizedBox(width: 8.w),
              Text(
                title,
                style: GoogleFonts.anton(
                  fontSize: 14.sp,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          ...children,
        ],
      ),
    );
  }

  Widget _buildDetailItem(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130.w,
            child: Text(
              label.toUpperCase(),
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11.sp,
                color: const Color(0xFF8E9379),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: valueColor ?? const Color(0xFFE5E2E1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivePlansSection(BuildContext context, Member student) {
    final wtPlans = {
      'Monthly Plan': student.data['Weight_Month'],
      'Quarterly Plan': student.data['Weight_Quarterly'],
      'Half-Yearly Plan': student.data['Weight_HalfYear'],
      'Yearly Plan': student.data['Weight_Yearly'],
    };

    final cardioPlans = {
      'Monthly Plan': student.data['Cardio_Weight_Month'],
      'Quarterly Plan': student.data['Cardio_Weight_Quarterly'],
      'Half-Yearly Plan': student.data['Cardio_Weight_HalfYear'],
      'Yearly Plan': student.data['Cardio_Weight_Yearly'],
    };

    final hasWt = wtPlans.values.any((v) => v != null && v.toString().isNotEmpty && v != '0');
    final hasCardio = cardioPlans.values.any((v) => v != null && v.toString().isNotEmpty && v != '0');

    if (!hasWt && !hasCardio) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fitness_center, size: 20.w, color: const Color(0xFFC3F400)),
              SizedBox(width: 8.w),
              Text(
                'SUBSCRIBED TRAINING PLANS',
                style: GoogleFonts.anton(
                  fontSize: 14.sp,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          if (hasWt) ...[
            Text(
              'WEIGHT TRAINING',
              style: GoogleFonts.jetBrainsMono(fontSize: 11.sp, fontWeight: FontWeight.bold, color: const Color(0xFFC3F400)),
            ),
            SizedBox(height: 6.h),
            ...wtPlans.entries
                .where((e) => e.value != null && e.value.toString().isNotEmpty && e.value != '0')
                .map((e) => _buildPlanRow(e.key, e.value.toString())),
            SizedBox(height: 12.h),
          ],
          if (hasCardio) ...[
            Text(
              'CARDIO + WEIGHTS',
              style: GoogleFonts.jetBrainsMono(fontSize: 11.sp, fontWeight: FontWeight.bold, color: const Color(0xFFC3F400)),
            ),
            SizedBox(height: 6.h),
            ...cardioPlans.entries
                .where((e) => e.value != null && e.value.toString().isNotEmpty && e.value != '0')
                .map((e) => _buildPlanRow(e.key, e.value.toString())),
          ],
        ],
      ),
    );
  }

  Widget _buildPlanRow(String name, String rate) {
    return Container(
      margin: EdgeInsets.symmetric(vertical: 4.h),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: const Color(0xFF131313),
        borderRadius: BorderRadius.circular(4.w),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(name.toUpperCase(), style: GoogleFonts.jetBrainsMono(fontSize: 11.sp, color: const Color(0xFFE5E2E1))),
          Text('₹$rate', style: GoogleFonts.anton(fontSize: 13.sp, color: const Color(0xFFC3F400))),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(BuildContext context, Member student) {
    return FutureBuilder<List<MembershipHistoryModel>>(
      future: _historyFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: Color(0xFFC3F400)),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(24.w),
              child: Text(
                'Failed to load history:\n${snapshot.error}',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.red[300], fontSize: 13.sp),
              ),
            ),
          );
        }

        final history = snapshot.data ?? [];
        if (history.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.history_toggle_off, size: 48.w, color: const Color(0xFF8E9379)),
                SizedBox(height: 12.h),
                Text(
                  'No past membership records found.',
                  style: GoogleFonts.anton(color: const Color(0xFF8E9379), fontSize: 13.sp, letterSpacing: 0.5),
                ),
              ],
            ),
          );
        }

        history.sort((a, b) => b.startDate.compareTo(a.startDate));

        return ListView.builder(
          padding: EdgeInsets.all(16.w),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final item = history[index];
            final isLast = index == history.length - 1;
            return _buildTimelineItem(context, item, isLast);
          },
        );
      },
    );
  }

  Widget _buildTimelineItem(BuildContext context, MembershipHistoryModel item, bool isLast) {
    final hasPaid = item.paymentDate != null;
    final dotColor = hasPaid ? const Color(0xFFC3F400) : const Color(0xFFFFA5A5);
    final dotBg = hasPaid ? const Color(0xFF1F3A22) : const Color(0xFF3A1F1F);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline indicator line + dot
          Column(
            children: [
              Container(
                margin: EdgeInsets.only(top: 8.h),
                width: 14.w,
                height: 14.w,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotBg,
                  border: Border.all(color: dotColor, width: 2.w),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2.w,
                    color: Colors.white.withOpacity(0.08),
                  ),
                ),
            ],
          ),
          SizedBox(width: 16.w),
          // History Card Content
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: 16.h),
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(8.w),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        (item.planName ?? 'Renewed Membership').toUpperCase(),
                        style: GoogleFonts.anton(
                          fontSize: 13.sp,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: dotBg,
                          borderRadius: BorderRadius.circular(2.w),
                        ),
                        child: Text(
                          hasPaid ? 'PAID' : 'UNPAID',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 9.sp,
                            fontWeight: FontWeight.bold,
                            color: dotColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    '${_dateFormatter.format(item.startDate)}  to  ${_dateFormatter.format(item.endDate)}',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      color: const Color(0xFFC4C9AC),
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Amount: ₹${item.membershipFees.toStringAsFixed(0)}',
                        style: GoogleFonts.anton(
                          fontSize: 12.sp,
                          color: const Color(0xFFC3F400),
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        hasPaid ? 'Paid on: ${_dateFormatter.format(item.paymentDate!)}' : 'Payment Pending',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10.sp,
                          color: hasPaid ? const Color(0xFF8E9379) : const Color(0xFFFFA5A5),
                          fontWeight: hasPaid ? FontWeight.normal : FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(
    BuildContext context,
    MemberViewModel viewModel,
    Member student,
  ) {
    final TextEditingController confirmController = TextEditingController();
    String? errorText;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (builderContext, setDialogState) => AlertDialog(
          title: Text('DELETE MEMBER', style: GoogleFonts.anton(letterSpacing: 1)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This will permanently delete ${student.name.toUpperCase()}.\n\n'
                'Type the name to confirm:',
                style: TextStyle(fontSize: 13.sp),
              ),
              SizedBox(height: 12.h),
              TextField(
                controller: confirmController,
                decoration: InputDecoration(
                  hintText: 'Type member name here',
                  hintStyle: GoogleFonts.jetBrainsMono(
                    fontSize: 12.sp,
                    color: const Color(0xFF8E9379),
                  ),
                  errorText: errorText,
                  errorStyle: const TextStyle(color: Color(0xFFFFA5A5)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4.w),
                    borderSide: const BorderSide(color: Colors.white10),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4.w),
                    borderSide: const BorderSide(color: Colors.white10),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(4.w),
                    borderSide: const BorderSide(color: Color(0xFFC3F400), width: 1.5),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF131313),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 10.h,
                  ),
                ),
                style: GoogleFonts.jetBrainsMono(fontSize: 13.sp, color: Colors.white, fontWeight: FontWeight.bold),
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('CANCEL', style: GoogleFonts.anton(color: Colors.white70)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (confirmController.text.trim().toLowerCase() != student.name.trim().toLowerCase()) {
                  setDialogState(() {
                    errorText = 'Name does not match.';
                  });
                  return;
                }
                try {
                  await viewModel.deleteMember(student.id);
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    Navigator.pop(context);
                  }
                } catch (e) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to delete: $e')),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFA5A5),
                foregroundColor: const Color(0xFF690005),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4.w),
                ),
              ),
              child: Text('DELETE', style: GoogleFonts.anton()),
            ),
          ],
        ),
      ),
    );
  }
}
