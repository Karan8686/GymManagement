import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../viewmodels/member_viewmodel.dart';
import '../views/add_edit_member_page.dart';
import '../models/member.dart';
import '../utils/sharing_utils.dart';
import '../features/members/domain/membership_history.dart';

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

  Future<void> _makeCall(String phoneNumber) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final callUri = Uri(scheme: 'tel', path: cleanPhone);
    if (await canLaunchUrl(callUri)) {
      await launchUrl(callUri);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not launch dialer'), backgroundColor: Colors.red),
      );
    }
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
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Collect Payment',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      student.name,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select the date payment was received.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 16),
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
                        borderRadius: BorderRadius.circular(8.w),
                        child: Container(
                          padding: EdgeInsets.all(12.w),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey[300]!),
                            borderRadius: BorderRadius.circular(8.w),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.payment_outlined, size: 20.w, color: Colors.grey[600]),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Payment Date',
                                      style: TextStyle(
                                        fontSize: 12.sp,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      dialogDateFormatter.format(selectedPaymentDate),
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 18.w,
                                color: Colors.grey[500],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop(false);
                    },
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.black87, fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isUpdating ? Colors.grey[400] : Colors.black87,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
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
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Text('Confirm'),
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
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          title: Text(
            'Member Profile',
            style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold),
          ),
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          actions: [
            Consumer<MemberViewModel>(
              builder: (context, viewModel, child) {
                final student = viewModel.getMemberById(widget.studentId);
                if (student != null) {
                  return PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, size: 24.w),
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
                            Icon(Icons.edit_outlined, size: 20.w),
                            SizedBox(width: 12.w),
                            Text('Edit Profile', style: TextStyle(fontSize: 14.sp)),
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
                              color: Colors.red,
                            ),
                            SizedBox(width: 12.w),
                            Text(
                              'Delete Member',
                              style: TextStyle(
                                color: Colors.red,
                                fontSize: 14.sp,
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
                  style: TextStyle(color: Colors.grey, fontSize: 14.sp),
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

            return Column(
              children: [
                _buildHeaderCard(context, student, isExpired, isUnpaid, remainingDays),
                TabBar(
                  tabs: const [
                    Tab(
                      icon: Icon(Icons.person_outline),
                      text: 'Overview',
                    ),
                    Tab(
                      icon: Icon(Icons.history_outlined),
                      text: 'Payment History',
                    ),
                  ],
                  indicatorColor: Theme.of(context).colorScheme.primary,
                  labelColor: Theme.of(context).colorScheme.primary,
                  unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelStyle: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
                  unselectedLabelStyle: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.normal),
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
        ? Colors.red[700]!
        : isExpired
            ? Colors.orange[700]!
            : Colors.green[700]!;

    final statusBgColor = isUnpaid
        ? Colors.red[50]!
        : isExpired
            ? Colors.orange[50]!
            : Colors.green[50]!;

    final statusText = isUnpaid
        ? 'Payment Pending'
        : isExpired
            ? 'Expired ${remainingDays?.abs() ?? 0} days ago'
            : '${remainingDays ?? 0} days remaining';

    final planName = _getMembershipPlanName(student);

    return Container(
      margin: EdgeInsets.all(16.w),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16.w),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 80.w,
                height: 80.w,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: statusColor, width: 2.w),
                ),
                child: ClipOval(
                  child: student.imageUrl != null
                      ? CachedNetworkImage(
                          imageUrl: student.imageUrl!,
                          cacheKey: 'member_${student.data['Sr_No'] ?? student.id}_header',
                          fit: BoxFit.cover,
                          placeholder: (context, url) => _buildFallbackAvatar(student.name, statusBgColor, statusColor),
                          errorWidget: (context, url, error) => _buildFallbackAvatar(student.name, statusBgColor, statusColor),
                        )
                      : _buildFallbackAvatar(student.name, statusBgColor, statusColor),
                ),
              ),
              SizedBox(width: 16.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      style: TextStyle(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      planName,
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: statusBgColor,
                        borderRadius: BorderRadius.circular(8.w),
                        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isUnpaid
                                ? Icons.warning_amber_rounded
                                : isExpired
                                    ? Icons.cancel_outlined
                                    : Icons.check_circle_outline,
                            size: 14.w,
                            color: statusColor,
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            statusText,
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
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
          SizedBox(height: 16.h),
          Divider(color: Theme.of(context).colorScheme.outlineVariant, height: 1),
          SizedBox(height: 12.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (student.contactNumber.isNotEmpty) ...[
                _buildActionCircle(
                  context,
                  Icons.phone_outlined,
                  'Call',
                  Colors.blue,
                  () => _makeCall(student.contactNumber),
                ),
                _buildActionCircle(
                  context,
                  Icons.chat_bubble_outline,
                  'WhatsApp',
                  Colors.green,
                  () => SharingUtils.sendWhatsApp(context, student),
                ),
                _buildActionCircle(
                  context,
                  Icons.message_outlined,
                  'SMS',
                  Colors.amber,
                  () => SharingUtils.sendSms(context, student),
                ),
              ],
              if (isUnpaid)
                _buildActionCircle(
                  context,
                  Icons.account_balance_wallet_outlined,
                  'Pay Now',
                  Colors.teal,
                  () => _showCollectPaymentDialog(context, student),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionCircle(
    BuildContext context,
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8.w),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44.w,
                height: 44.w,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 20.w,
                  color: color,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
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
          style: TextStyle(
            fontSize: 24.sp,
            fontWeight: FontWeight.bold,
            color: textColor,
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
            'Basic Details',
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
            'Membership Details',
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
                valueColor: student.paymentDate == null ? Colors.red[700] : null,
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
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12.w),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20.w, color: Theme.of(context).colorScheme.primary),
              SizedBox(width: 8.w),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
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
              label,
              style: TextStyle(
                fontSize: 13.sp,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: valueColor ?? Theme.of(context).colorScheme.onSurface,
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
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12.w),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fitness_center, size: 20.w, color: Theme.of(context).colorScheme.primary),
              SizedBox(width: 8.w),
              Text(
                'Subscribed Training Plans',
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          if (hasWt) ...[
            Text(
              'Weight Training',
              style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
            ),
            SizedBox(height: 6.h),
            ...wtPlans.entries
                .where((e) => e.value != null && e.value.toString().isNotEmpty && e.value != '0')
                .map((e) => _buildPlanRow(e.key, e.value.toString())),
            SizedBox(height: 12.h),
          ],
          if (hasCardio) ...[
            Text(
              'Cardio + Weights',
              style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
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
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8.w),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(name, style: TextStyle(fontSize: 13.sp, color: Theme.of(context).colorScheme.onSurface)),
          Text('₹$rate', style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold, color: Colors.green[800])),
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
            child: CircularProgressIndicator(),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(24.w),
              child: Text(
                'Failed to load history:\n${snapshot.error}',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.red[700], fontSize: 13.sp),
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
                Icon(Icons.history_toggle_off, size: 48.w, color: Colors.grey[400]),
                SizedBox(height: 12.h),
                Text(
                  'No past membership records found.',
                  style: TextStyle(color: Colors.grey[500], fontSize: 13.sp),
                ),
              ],
            ),
          );
        }

        // Sort descending by start date (latest cycle first)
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
    final dotColor = hasPaid ? Colors.green[600]! : Colors.red[600]!;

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
                  color: dotColor,
                  border: Border.all(color: Colors.white, width: 2.w),
                  boxShadow: [
                    BoxShadow(
                      color: dotColor.withValues(alpha: 0.3),
                      blurRadius: 4,
                      spreadRadius: 1,
                    )
                  ],
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2.w,
                    color: Theme.of(context).colorScheme.outlineVariant,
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
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12.w),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.planName ?? 'Renewed Membership',
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: hasPaid ? Colors.green[50] : Colors.red[50],
                          borderRadius: BorderRadius.circular(6.w),
                        ),
                        child: Text(
                          hasPaid ? 'Paid' : 'Unpaid',
                          style: TextStyle(
                            fontSize: 10.sp,
                            fontWeight: FontWeight.bold,
                            color: hasPaid ? Colors.green[700] : Colors.red[700],
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    '${_dateFormatter.format(item.startDate)}  to  ${_dateFormatter.format(item.endDate)}',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Amount: ₹${item.membershipFees.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: Colors.green[800],
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        hasPaid ? 'Paid on: ${_dateFormatter.format(item.paymentDate!)}' : 'Payment Pending',
                        style: TextStyle(
                          fontSize: 11.sp,
                          color: hasPaid ? Colors.grey[600] : Colors.red[700],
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
          title: Text('Delete Member', style: TextStyle(fontSize: 18.sp)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This will permanently delete ${student.name}.\n\n'
                'Type "${student.name}" to confirm:',
                style: TextStyle(fontSize: 14.sp),
              ),
              SizedBox(height: 12.h),
              TextField(
                controller: confirmController,
                decoration: InputDecoration(
                  hintText: 'Type member name here',
                  hintStyle: TextStyle(
                    fontSize: 13.sp,
                    color: Colors.grey[400],
                  ),
                  errorText: errorText,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6.w),
                  ),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 10.h,
                  ),
                ),
                style: TextStyle(fontSize: 14.sp),
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Cancel', style: TextStyle(fontSize: 14.sp)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (confirmController.text.trim() != student.name) {
                  setDialogState(() {
                    errorText =
                        'Name does not match. Please type "${student.name}" exactly.';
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
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: Text('Delete', style: TextStyle(fontSize: 14.sp)),
            ),
          ],
        ),
      ),
    );
  }
}
