import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/utils/sharing_utils.dart';
import '../../domain/member.dart';
import '../../domain/membership_history.dart';
import '../providers/member_providers.dart';
import '../widgets/status_badge.dart';
import 'add_edit_member_screen.dart';
import 'renewal_screen.dart';

class MemberDetailScreen extends ConsumerStatefulWidget {
  const MemberDetailScreen({super.key, required this.memberId});

  final String memberId;

  @override
  ConsumerState<MemberDetailScreen> createState() => _MemberDetailScreenState();
}

class _MemberDetailScreenState extends ConsumerState<MemberDetailScreen> {
  void _refreshHistory() {
    ref.invalidate(membershipHistoryProvider(widget.memberId));
  }

  @override
  Widget build(BuildContext context) {
    final member = ref.watch(memberByIdProvider(widget.memberId));

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          title: Text(
            'MEMBER PROFILE',
            style: GoogleFonts.anton(fontSize: 18.sp, letterSpacing: 1),
          ),
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: AppTheme.primary,
          actions: [
            if (member != null)
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, size: 24.w, color: AppTheme.onSurface),
                onSelected: (value) async {
                  switch (value) {
                    case 'edit':
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              AddEditMemberScreen(memberId: widget.memberId),
                        ),
                      );
                      _refreshHistory();
                      break;
                    case 'delete':
                      _showDeleteDialog(context, member);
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
                        Text(
                          'EDIT PROFILE',
                          style: GoogleFonts.anton(
                            fontSize: 12.sp,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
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
                          color: AppTheme.error,
                        ),
                        SizedBox(width: 12.w),
                        Text(
                          'DELETE MEMBER',
                          style: GoogleFonts.anton(
                            color: AppTheme.error,
                            fontSize: 12.sp,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: member == null
            ? Center(
                child: Text(
                  'Member not found',
                  style: GoogleFonts.anton(
                    color: AppTheme.mutedText,
                    fontSize: 14.sp,
                    letterSpacing: 1,
                  ),
                ),
              )
            : _buildBody(context, member),
      ),
    );
  }

  Widget _buildBody(BuildContext context, Member member) {
    final remainingDays = member.daysUntilExpiry;
    final isExpired = remainingDays != null && remainingDays < 0;
    final isUnpaid = member.membershipExpiryDate != null &&
        remainingDays != null &&
        remainingDays >= 0 &&
        member.membershipFees > 0 &&
        member.paymentDate == null;

    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) {
        return [
          SliverToBoxAdapter(
            child: _buildHeaderCard(
              context,
              member,
              isExpired,
              isUnpaid,
              remainingDays,
            ),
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
            indicatorColor: AppTheme.primary,
            labelColor: AppTheme.primary,
            unselectedLabelColor: AppTheme.mutedText,
            indicatorSize: TabBarIndicatorSize.tab,
            labelStyle: GoogleFonts.anton(fontSize: 12.sp, letterSpacing: 1),
            unselectedLabelStyle:
                GoogleFonts.anton(fontSize: 12.sp, letterSpacing: 1),
            dividerColor: Colors.white.withValues(alpha: 0.05),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildOverviewTab(context, member),
                _buildHistoryTab(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderCard(
    BuildContext context,
    Member member,
    bool isExpired,
    bool isUnpaid,
    int? remainingDays,
  ) {
    final statusColor = (isUnpaid || isExpired)
        ? AppTheme.error
        : AppTheme.primary;

    final statusBgColor = (isUnpaid || isExpired)
        ? const Color(0xFF3A1F1F)
        : const Color(0xFF1F3A22);

    final statusText = isUnpaid
        ? 'PAYMENT PENDING'
        : isExpired
            ? 'EXPIRED ${remainingDays?.abs() ?? 0} DAYS AGO'
            : '${remainingDays ?? 0} DAYS REMAINING';

    final planName = member.activePlanName ?? 'No Plan Configured';
    final srNo = member.srNo.isNotEmpty ? member.srNo : member.id;

    return Container(
      margin: EdgeInsets.all(16.w),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 90.w,
                height: 90.w,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4.w),
                  border: Border.all(color: statusColor, width: 2.w),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2.w),
                  child: member.imageUrl != null
                      ? CachedNetworkImage(
                          imageUrl: member.imageUrl!,
                          cacheKey: 'member_${srNo}_header_new',
                          fit: BoxFit.cover,
                          placeholder: (context, url) => _buildFallbackAvatar(
                            member.name,
                            statusBgColor,
                            statusColor,
                          ),
                          errorWidget: (context, url, error) =>
                              _buildFallbackAvatar(
                            member.name,
                            statusBgColor,
                            statusColor,
                          ),
                        )
                      : _buildFallbackAvatar(
                          member.name,
                          statusBgColor,
                          statusColor,
                        ),
                ),
              ),
              SizedBox(width: 16.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name.toUpperCase(),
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
                      'ID: $srNo • JOINED: ${member.joiningDate != null ? GymDateUtils.formatDisplayDate(member.joiningDate!).toUpperCase() : "N/A"}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.sp,
                        color: const Color(0xFFC4C9AC),
                      ),
                    ),
                    SizedBox(height: 10.h),
                    Wrap(
                      spacing: 6.w,
                      runSpacing: 6.h,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusBadge(status: member.status, compact: true),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8.w,
                            vertical: 4.h,
                          ),
                          decoration: BoxDecoration(
                            color: statusBgColor,
                            borderRadius: BorderRadius.circular(2.w),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.3),
                            ),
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
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 20.h),
          Divider(color: Colors.white.withValues(alpha: 0.05), height: 1),
          SizedBox(height: 16.h),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10.h,
            crossAxisSpacing: 10.w,
            childAspectRatio: 2.2,
            children: [
              _buildMetricItem('PLAN', planName.toUpperCase()),
              _buildMetricItem(
                'FEES',
                '₹${member.membershipFees.toStringAsFixed(0)}',
              ),
              _buildMetricItem(
                'JOINING DATE',
                member.joiningDate != null
                    ? GymDateUtils.formatDisplayDate(member.joiningDate!)
                    : 'N/A',
              ),
              _buildMetricItem(
                'EXPIRY DATE',
                member.membershipExpiryDate != null
                    ? GymDateUtils.formatDisplayDate(
                        member.membershipExpiryDate!,
                      )
                    : 'N/A',
                valueColor: isExpired ? AppTheme.error : AppTheme.primary,
              ),
            ],
          ),
          if (isUnpaid || isExpired) ...[
            SizedBox(height: 16.h),
            Divider(color: Colors.white.withValues(alpha: 0.05), height: 1),
            SizedBox(height: 12.h),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final result = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RenewalScreen(member: member),
                        ),
                      );
                      if (result == true) {
                        _refreshHistory();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: AppTheme.onPrimary,
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6.w),
                      ),
                      elevation: 0,
                    ),
                    icon: Icon(Icons.account_balance_wallet_outlined, size: 16.w),
                    label: Text(
                      isUnpaid ? 'COLLECT PAYMENT' : 'RENEW MEMBERSHIP',
                      style: GoogleFonts.anton(
                        fontSize: 12.sp,
                        letterSpacing: 0.5,
                      ),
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
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => SharingUtils.sendWhatsApp(context, member),
                    icon: Icon(Icons.chat, color: AppTheme.primary, size: 18.w),
                    tooltip: 'Send WhatsApp Reminder',
                  ),
                ),
                SizedBox(width: 8.w),
                Container(
                  width: 44.w,
                  height: 44.w,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(6.w),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => SharingUtils.sendSms(context, member),
                    icon: Icon(
                      Icons.message_outlined,
                      color: AppTheme.mutedText,
                      size: 18.w,
                    ),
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
        color: AppTheme.surfaceContainerLow,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.04),
          width: 1,
        ),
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
              color: AppTheme.mutedText,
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
    final initials = name
        .split(' ')
        .map((e) => e.isNotEmpty ? e[0] : '')
        .take(2)
        .join()
        .toUpperCase();
    return Container(
      color: bgColor,
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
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

  Widget _buildOverviewTab(BuildContext context, Member member) {
    final phoneNo =
        member.rawData['Phone_No']?.toString() ?? member.contactNumber;
    final srNo = member.srNo.isNotEmpty ? member.srNo : member.id;
    final monthsRaw = member.rawData['Months']?.toString().trim();
    final activePlan = GymPlans.resolvePlanKey(
      member.rawData,
      member.membershipFees,
    );
    final monthsText = (monthsRaw != null && monthsRaw.isNotEmpty)
        ? '$monthsRaw Months'
        : (activePlan != null
            ? '${GymPlans.byKey(activePlan)?.months ?? ''} Months'
            : 'Not Set');

    return SingleChildScrollView(
      padding: EdgeInsets.all(16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoSection(
            'BASIC DETAILS',
            Icons.info_outline,
            [
              _buildDetailItem(
                'Serial Number',
                srNo.isNotEmpty ? srNo : 'Not Set',
              ),
              _buildDetailItem('Full Name', member.name),
              _buildDetailItem(
                'Phone Number',
                phoneNo.isNotEmpty ? phoneNo : 'Not Set',
              ),
            ],
          ),
          SizedBox(height: 16.h),
          _buildInfoSection(
            'MEMBERSHIP DETAILS',
            Icons.card_membership_outlined,
            [
              _buildDetailItem(
                'Start Date',
                member.joiningDate != null
                    ? GymDateUtils.formatDisplayDate(member.joiningDate!)
                    : 'Not Set',
              ),
              _buildDetailItem(
                'Expiry Date',
                member.membershipExpiryDate != null
                    ? GymDateUtils.formatDisplayDate(
                        member.membershipExpiryDate!,
                      )
                    : 'Not Set',
              ),
              _buildDetailItem(
                'Payment Date',
                member.paymentDate != null
                    ? GymDateUtils.formatDisplayDate(member.paymentDate!)
                    : 'Payment Pending',
                valueColor: member.paymentDate == null ? AppTheme.error : null,
              ),
              _buildDetailItem('Cycle Duration', monthsText),
            ],
          ),
          SizedBox(height: 16.h),
          _buildActivePlansSection(member),
        ],
      ),
    );
  }

  Widget _buildInfoSection(
    String title,
    IconData icon,
    List<Widget> children,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20.w, color: AppTheme.primary),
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
                color: AppTheme.mutedText,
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
                color: valueColor ?? AppTheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivePlansSection(Member member) {
    final wtPlans = {
      'Monthly Plan': member.rawData['Weight_Month'],
      'Quarterly Plan': member.rawData['Weight_Quarterly'],
      'Half-Yearly Plan': member.rawData['Weight_HalfYear'],
      'Yearly Plan': member.rawData['Weight_Yearly'],
    };

    final cardioPlans = {
      'Monthly Plan': member.rawData['Cardio_Weight_Month'],
      'Quarterly Plan': member.rawData['Cardio_Weight_Quarterly'],
      'Half-Yearly Plan': member.rawData['Cardio_Weight_HalfYear'],
      'Yearly Plan': member.rawData['Cardio_Weight_Yearly'],
    };

    final hasWt = wtPlans.values
        .any((v) => v != null && v.toString().isNotEmpty && v.toString() != '0');
    final hasCardio = cardioPlans.values
        .any((v) => v != null && v.toString().isNotEmpty && v.toString() != '0');

    if (!hasWt && !hasCardio) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fitness_center, size: 20.w, color: AppTheme.primary),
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
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11.sp,
                fontWeight: FontWeight.bold,
                color: AppTheme.primary,
              ),
            ),
            SizedBox(height: 6.h),
            ...wtPlans.entries
                .where((e) =>
                    e.value != null &&
                    e.value.toString().isNotEmpty &&
                    e.value.toString() != '0')
                .map((e) => _buildPlanRow(e.key, e.value.toString())),
            SizedBox(height: 12.h),
          ],
          if (hasCardio) ...[
            Text(
              'CARDIO + WEIGHTS',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11.sp,
                fontWeight: FontWeight.bold,
                color: AppTheme.primary,
              ),
            ),
            SizedBox(height: 6.h),
            ...cardioPlans.entries
                .where((e) =>
                    e.value != null &&
                    e.value.toString().isNotEmpty &&
                    e.value.toString() != '0')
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
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(4.w),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            name.toUpperCase(),
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11.sp,
              color: AppTheme.onSurface,
            ),
          ),
          Text(
            '₹$rate',
            style: GoogleFonts.anton(
              fontSize: 13.sp,
              color: AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(BuildContext context) {
    final historyAsync = ref.watch(membershipHistoryProvider(widget.memberId));

    return historyAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      ),
      error: (error, _) => Center(
        child: Padding(
          padding: EdgeInsets.all(24.w),
          child: Text(
            'Failed to load history:\n$error',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.red[300], fontSize: 13.sp),
          ),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.history_toggle_off,
                  size: 48.w,
                  color: AppTheme.mutedText,
                ),
                SizedBox(height: 12.h),
                Text(
                  'No past membership records found.',
                  style: GoogleFonts.anton(
                    color: AppTheme.mutedText,
                    fontSize: 13.sp,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          );
        }

        final history = List<MembershipHistory>.from(items)
          ..sort((a, b) => b.startDate.compareTo(a.startDate));

        return ListView.builder(
          padding: EdgeInsets.all(16.w),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final item = history[index];
            final isLast = index == history.length - 1;
            return _buildTimelineItem(item, isLast);
          },
        );
      },
    );
  }

  Widget _buildTimelineItem(MembershipHistory item, bool isLast) {
    final hasPaid = item.paymentDate != null;
    final dotColor = hasPaid ? AppTheme.primary : AppTheme.error;
    final dotBg =
        hasPaid ? const Color(0xFF1F3A22) : const Color(0xFF3A1F1F);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
            ],
          ),
          SizedBox(width: 16.w),
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: 16.h),
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainer,
                borderRadius: BorderRadius.circular(8.w),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          (item.planName ?? 'Renewed Membership').toUpperCase(),
                          style: GoogleFonts.anton(
                            fontSize: 13.sp,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 2.h,
                        ),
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
                    '${GymDateUtils.formatDisplayDate(item.startDate)}  to  ${GymDateUtils.formatDisplayDate(item.endDate)}',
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
                          color: AppTheme.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        hasPaid
                            ? 'Paid on: ${GymDateUtils.formatDisplayDate(item.paymentDate!)}'
                            : 'Payment Pending',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10.sp,
                          color: hasPaid ? AppTheme.mutedText : AppTheme.error,
                          fontWeight:
                              hasPaid ? FontWeight.normal : FontWeight.bold,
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

  void _showDeleteDialog(BuildContext context, Member member) {
    final confirmController = TextEditingController();
    String? errorText;
    bool isDeleting = false;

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
                'This will permanently delete ${member.name.toUpperCase()}.\n\n'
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
                    color: AppTheme.mutedText,
                  ),
                  errorText: errorText,
                  errorStyle: const TextStyle(color: AppTheme.error),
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
                    borderSide:
                        const BorderSide(color: AppTheme.primary, width: 1.5),
                  ),
                  filled: true,
                  fillColor: AppTheme.surfaceContainerLow,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 10.h,
                  ),
                ),
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 13.sp,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(dialogContext),
              child: Text(
                'CANCEL',
                style: GoogleFonts.anton(color: Colors.white70),
              ),
            ),
            ElevatedButton(
              onPressed: isDeleting
                  ? null
                  : () async {
                      if (confirmController.text.trim().toLowerCase() !=
                          member.name.trim().toLowerCase()) {
                        setDialogState(() {
                          errorText = 'Name does not match.';
                        });
                        return;
                      }
                      setDialogState(() => isDeleting = true);
                      final result = await ref
                          .read(memberListProvider.notifier)
                          .deleteMember(member.id);
                      if (!dialogContext.mounted) return;
                      result.when(
                        success: (_) {
                          Navigator.pop(dialogContext);
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                        },
                        failure: (f) {
                          Navigator.pop(dialogContext);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to delete: ${f.message}'),
                              ),
                            );
                          }
                        },
                      );
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.error,
                foregroundColor: const Color(0xFF690005),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4.w),
                ),
              ),
              child: Text(
                isDeleting ? 'DELETING...' : 'DELETE',
                style: GoogleFonts.anton(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
