import 'package:animations/animations.dart';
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
import '../../../../core/utils/error_message_utils.dart';
import '../../../whatsapp/presentation/whatsapp_sharing_service.dart';
import '../../../whatsapp/presentation/widgets/whatsapp_icon.dart';
import '../../domain/member.dart';
import '../../domain/membership_history.dart';
import '../../../plans/presentation/providers/plan_providers.dart';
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
    final cachedMember = ref.watch(memberByIdProvider(widget.memberId));
    final detailedMember =
        ref.watch(memberDetailProvider(widget.memberId)).valueOrNull;
    final member = detailedMember ?? cachedMember;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: context.appColors.background,
        appBar: AppBar(
          title: Text(
            'MEMBER PROFILE',
            style: GoogleFonts.anton(fontSize: 18.sp, letterSpacing: 1),
          ),
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: context.appColors.primary,
          actions: [
            if (member != null)
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, size: 24.w, color: context.appColors.onSurface),
                onSelected: (value) async {
                  switch (value) {
                    case 'edit':
                      await Navigator.push(
                        context,
                        SharedAxisPageRoute(
                          transitionType: SharedAxisTransitionType.horizontal,
                          builder: (_) =>
                              AddEditMemberScreen(memberId: widget.memberId),
                        ),
                      );
                      if (!mounted) return;
                      _refreshHistory();
                      break;
                    case 'delete':
                      await _showDeleteDialog(context, member);
                      break;
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 20.w, color: context.appColors.onSurface),
                        SizedBox(width: 12.w),
                        Text(
                          'EDIT PROFILE',
                          style: GoogleFonts.anton(
                            fontSize: 12.sp,
                            color: context.appColors.onSurface,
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
                          color: context.appColors.error,
                        ),
                        SizedBox(width: 12.w),
                        Text(
                          'DELETE MEMBER',
                          style: GoogleFonts.anton(
                            color: context.appColors.error,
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
                    color: context.appColors.mutedText,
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

    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) {
        return [
          SliverToBoxAdapter(
            child: _buildHeaderCard(
              context,
              member,
              isExpired,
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
            indicatorColor: context.appColors.primary,
            labelColor: context.appColors.primary,
            unselectedLabelColor: context.appColors.mutedText,
            indicatorSize: TabBarIndicatorSize.tab,
            labelStyle: GoogleFonts.anton(fontSize: 12.sp, letterSpacing: 1),
            unselectedLabelStyle:
                GoogleFonts.anton(fontSize: 12.sp, letterSpacing: 1),
            dividerColor: context.appColors.divider,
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
    int? remainingDays,
  ) {
    final statusColor = isExpired ? context.appColors.error : context.appColors.primary;

    final statusBgColor = isExpired
        ? context.appColors.error.withValues(alpha: 0.14)
        : context.appColors.primary.withValues(alpha: 0.14);

    final detailText = isExpired
        ? '${remainingDays?.abs() ?? 0} DAYS OVERDUE'
        : remainingDays != null
            ? '$remainingDays DAYS REMAINING'
            : null;

    final allPlans = ref.watch(plansProvider).valueOrNull ?? GymPlans.all;
    final planName = member.activePlanNameFor(allPlans) ?? 'No Plan Configured';
    final srNo = member.srNo.isNotEmpty ? member.srNo : member.id;

    return Container(
      margin: EdgeInsets.all(16.w),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(
          color: context.appColors.subtleBorder,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Hero(
                tag: 'member-avatar-${member.id}',
                child: Container(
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
                            imageUrl: CloudinaryStorageService.optimizedUrl(
                              member.imageUrl!,
                              width: 600,
                            ),
                            cacheKey:
                                'member_${srNo}_header_${member.imageUrl.hashCode}',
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
                          color: context.appColors.onSurface,
                          letterSpacing: 0.5,
                          height: 1.1,
                        ),
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'ID: $srNo',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.sp,
                        color: context.appColors.mutedText,
                      ),
                    ),
                    SizedBox(height: 10.h),
                    Wrap(
                      spacing: 8.w,
                      runSpacing: 6.h,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusBadge(status: member.status, compact: true),
                        if (detailText != null)
                          Row(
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
                              Flexible(
                                child: Text(
                                  detailText,
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.bold,
                                    color: statusColor,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 20.h),
          Divider(color: context.appColors.divider, height: 1),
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
                'START DATE',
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
                valueColor: isExpired ? context.appColors.error : context.appColors.primary,
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Divider(color: context.appColors.divider, height: 1),
          SizedBox(height: 12.h),
          _buildActionButtonsRow(context, member),
        ],
      ),
    );
  }

  Widget _buildActionButtonsRow(BuildContext context, Member member) {
    final actionsEnabled = member.status != MemberStatus.active;
    final disabledIconColor = context.appColors.mutedText.withValues(alpha: 0.4);
    final disabledBorderColor = context.appColors.divider;
    const disabledTooltip = 'Only available when expiring soon or expired';

    final renewButton = ElevatedButton.icon(
      onPressed: actionsEnabled
          ? () async {
              final result = await Navigator.push<bool>(
                context,
                SharedAxisPageRoute(
                  transitionType: SharedAxisTransitionType.vertical,
                  builder: (_) => RenewalScreen(member: member),
                ),
              );
              if (!mounted) return;
              if (result == true) {
                _refreshHistory();
              }
            }
          : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: context.appColors.primary,
        foregroundColor: context.appColors.onPrimary,
        disabledBackgroundColor: context.appColors.surfaceContainerHighest,
        disabledForegroundColor: context.appColors.mutedText,
        padding: EdgeInsets.symmetric(vertical: 12.h),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6.w),
        ),
        elevation: 0,
      ),
      icon: Icon(Icons.account_balance_wallet_outlined, size: 16.w),
      label: Text(
        'RENEW MEMBERSHIP',
        style: GoogleFonts.anton(
          fontSize: 12.sp,
          letterSpacing: 0.5,
        ),
      ),
    );

    return Row(
      children: [
        Expanded(
          flex: 2,
          child: actionsEnabled
              ? TactileScale(child: renewButton)
              : renewButton,
        ),
        SizedBox(width: 8.w),
        Container(
          width: 48.w,
          height: 48.w,
          decoration: BoxDecoration(
            color: actionsEnabled
                ? context.appColors.primary.withValues(alpha: 0.14)
                : context.appColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(6.w),
            border: Border.all(
              color: actionsEnabled
                  ? context.appColors.primary.withValues(alpha: 0.3)
                  : disabledBorderColor,
            ),
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: actionsEnabled
                ? () => ref
                    .read(whatsAppSharingServiceProvider)
                    .sendWhatsApp(context, member)
                : null,
            icon: WhatsAppIcon(
              color: actionsEnabled ? context.appColors.primary : disabledIconColor,
              size: 18.w,
            ),
            tooltip:
                actionsEnabled ? 'Send WhatsApp Reminder' : disabledTooltip,
          ),
        ),
        SizedBox(width: 8.w),
        Container(
          width: 48.w,
          height: 48.w,
          decoration: BoxDecoration(
            color: context.appColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(6.w),
            border: Border.all(
              color: actionsEnabled
                  ? context.appColors.divider
                  : disabledBorderColor,
            ),
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: actionsEnabled
                ? () => ref
                    .read(whatsAppSharingServiceProvider)
                    .sendSms(context, member)
                : null,
            icon: Icon(
              Icons.message_outlined,
              color: actionsEnabled ? context.appColors.mutedText : disabledIconColor,
              size: 18.w,
            ),
            tooltip: actionsEnabled ? 'Send SMS Reminder' : disabledTooltip,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricItem(String label, String value, {Color? valueColor}) {
    return Container(
      padding: EdgeInsets.all(8.w),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainerLow,
        border: Border.all(
          color: context.appColors.divider,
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
              color: context.appColors.mutedText,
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
                color: valueColor ?? context.appColors.onSurface,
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
    final monthsRaw = member.rawData['Months']?.toString().trim();
    final allPlans = ref.watch(plansProvider).valueOrNull ?? GymPlans.all;
    final resolvedById = GymPlans.byId(member.planId, plans: allPlans);
    final activePlan = resolvedById?.key ??
        GymPlans.resolvePlanKey(
          member.rawData,
          member.membershipFees,
          plans: allPlans,
        );
    final monthsText = (monthsRaw != null && monthsRaw.isNotEmpty)
        ? '$monthsRaw Months'
        : (resolvedById != null
            ? '${resolvedById.months} Months'
            : (activePlan != null
                ? '${GymPlans.byKey(activePlan, plans: allPlans)?.months ?? ''} Months'
                : 'Not Set'));

    return SingleChildScrollView(
      padding: EdgeInsets.all(16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoSection(
            'CONTACT & BILLING',
            Icons.receipt_long_outlined,
            [
              _buildDetailItem(
                'Phone Number',
                phoneNo.isNotEmpty ? phoneNo : 'Not Set',
              ),
              _buildDetailItem(
                'Payment Date',
                member.paymentDate != null
                    ? GymDateUtils.formatDisplayDate(member.paymentDate!)
                    : 'Not Set',
              ),
              _buildDetailItem('Cycle Duration', monthsText),
            ],
          ),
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
        color: context.appColors.surfaceContainer,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: context.appColors.subtleBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20.w, color: context.appColors.primary),
              SizedBox(width: 8.w),
              Text(
                title,
                style: GoogleFonts.anton(
                  fontSize: 14.sp,
                  color: context.appColors.onSurface,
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
                color: context.appColors.mutedText,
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
                color: valueColor ?? context.appColors.onSurface,
              ),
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
        child: ExpressiveLoader(),
      ),
      error: (error, _) => Center(
        child: Padding(
          padding: EdgeInsets.all(24.w),
          child: Text(
            'Failed to load history:\n${friendlyErrorMessage(error, tag: 'MemberDetail')}',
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
                  color: context.appColors.mutedText,
                ),
                SizedBox(height: 12.h),
                Text(
                  'No past membership records found.',
                  style: GoogleFonts.anton(
                    color: context.appColors.mutedText,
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

  Widget _buildTimelineItem(
    MembershipHistory item,
    bool isLast,
  ) {
    final hasPaid = item.paymentDate != null;
    final dotColor = hasPaid ? context.appColors.primary : context.appColors.mutedText;
    final dotBg = hasPaid
        ? context.appColors.primary.withValues(alpha: 0.14)
        : context.appColors.surfaceContainerHighest;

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
                    color: context.appColors.subtleBorder,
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
                color: context.appColors.surfaceContainer,
                borderRadius: BorderRadius.circular(8.w),
                border: Border.all(
                  color: context.appColors.subtleBorder,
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
                            color: context.appColors.onSurface,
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
                      color: context.appColors.mutedText,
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
                          color: context.appColors.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        hasPaid
                            ? 'Paid on: ${GymDateUtils.formatDisplayDate(item.paymentDate!)}'
                            : 'Paid on: N/A',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10.sp,
                          color: context.appColors.mutedText,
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

  Future<void> _showDeleteDialog(BuildContext context, Member member) async {
    final confirmController = TextEditingController();
    String? errorText;
    bool isDeleting = false;

    try {
      await showModal<void>(
        context: context,
        configuration: const FadeScaleTransitionConfiguration(),
        builder: (dialogContext) => StatefulBuilder(
          builder: (builderContext, setDialogState) => AlertDialog(
            title:
                Text('DELETE MEMBER', style: GoogleFonts.anton(letterSpacing: 1)),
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
                      color: context.appColors.mutedText,
                    ),
                    errorText: errorText,
                    errorStyle: TextStyle(color: context.appColors.error),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4.w),
                      borderSide: BorderSide(color: context.appColors.subtleBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4.w),
                      borderSide: BorderSide(color: context.appColors.subtleBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4.w),
                      borderSide:
                          BorderSide(color: context.appColors.primary, width: 1.5),
                    ),
                    filled: true,
                    fillColor: context.appColors.surfaceContainerLow,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12.w,
                      vertical: 10.h,
                    ),
                  ),
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 13.sp,
                    color: context.appColors.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                  autofocus: true,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed:
                    isDeleting ? null : () => Navigator.pop(dialogContext),
                child: Text(
                  'CANCEL',
                  style: GoogleFonts.anton(color: context.appColors.mutedText),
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
                        await result.when(
                          success: (_) async {
                            if (mounted &&
                                member.imageUrl != null &&
                                member.imageUrl!.contains('cloudinary.com')) {
                              try {
                                await ref
                                    .read(cloudinaryStorageServiceProvider)
                                    .deleteImageByUrl(member.imageUrl!);
                              } catch (_) {
                                // Best-effort image cleanup; member is already deleted.
                              }
                            }
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                            if (mounted) {
                              Navigator.pop(this.context);
                            }
                          },
                          failure: (f) async {
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content:
                                      Text('Failed to delete: ${f.message}'),
                                ),
                              );
                            }
                          },
                        );
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.appColors.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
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
    } finally {
      confirmController.dispose();
    }
  }
}
