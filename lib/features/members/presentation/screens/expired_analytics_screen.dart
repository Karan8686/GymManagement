import 'dart:async';
import 'package:animations/animations.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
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
import '../../../plans/presentation/providers/plan_providers.dart';
import '../../../whatsapp/data/whatsapp_backend_service.dart';
import '../../../whatsapp/presentation/providers/whatsapp_providers.dart';
import '../../../whatsapp/presentation/whatsapp_sharing_service.dart';
import '../../domain/expiry_range.dart';
import '../../domain/member.dart';
import '../providers/member_providers.dart';
import '../widgets/member_shimmer_list.dart';
import 'renewal_screen.dart';

class ExpiredAnalyticsScreen extends ConsumerStatefulWidget {
  const ExpiredAnalyticsScreen({super.key});

  @override
  ConsumerState<ExpiredAnalyticsScreen> createState() =>
      _ExpiredAnalyticsScreenState();
}

class _ExpiredAnalyticsScreenState
    extends ConsumerState<ExpiredAnalyticsScreen>
    with AutomaticKeepAliveClientMixin {
  static const List<ExpiryRange> _expiryRanges = [
    ExpiryRange('All', 1, 90),
    ExpiryRange('1–10 days', 1, 10),
    ExpiryRange('11–20 days', 11, 20),
    ExpiryRange('21–30 days', 21, 30),
    ExpiryRange('31–60 days', 31, 60),
    ExpiryRange('61–90 days', 61, 90),
  ];

  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<Set<String>> _expandedIds = ValueNotifier(<String>{});
  Timer? _debounceTimer;
  bool _isSearching = false;
  DateTime? _dismissedFinishedAt;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    _expandedIds.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(sentMemberDueKeysProvider);
    ref.invalidate(bulkSendStatusProvider);
    await ref.read(memberListProvider.notifier).refresh();
  }

  bool _isMemberSent(Member member, Map<String, Set<String>> sentMap) {
    final expiry = member.membershipExpiryDate;
    if (expiry == null) return false;
    final dueKey = formatDueDateKey(expiry);
    return sentMap[member.id]?.contains(dueKey) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final membersAsync = ref.watch(memberListProvider);
    final expiredAsync = ref.watch(expiredMembersProvider);
    final selectedRange =
        ref.watch(expiredRangeFilterProvider) ?? _expiryRanges.first;
    final sentMap =
        ref.watch(sentMemberDueKeysProvider).valueOrNull ?? const {};
    final bulkStatus =
        ref.watch(bulkSendStatusProvider).valueOrNull ?? const BulkSendStatus.idle();
    final plans = ref.watch(plansProvider).valueOrNull ?? GymPlans.all;

    final Widget bodyChild;
    if (membersAsync.isLoading && !membersAsync.hasValue) {
      bodyChild = const MemberShimmerList(key: ValueKey('expired_loading'));
    } else if (membersAsync.hasError && !membersAsync.hasValue) {
      bodyChild = KeyedSubtree(
        key: const ValueKey('expired_error'),
        child: _buildErrorState(
          friendlyErrorMessage(membersAsync.error!, tag: 'ExpiredAnalytics'),
        ),
      );
    } else {
      final filteredMembers = expiredAsync.valueOrNull ?? const <Member>[];

      bodyChild = Column(
        key: const ValueKey('expired_content'),
        children: [
          // Filter Chips
          Container(
            height: 44.h,
            color: AppTheme.background,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
              children: [
                for (final range in _expiryRanges)
                  Padding(
                    padding: EdgeInsets.only(right: 6.w),
                    child: _buildFilterChip(range, selectedRange),
                  ),
              ],
            ),
          ),

          // Info Banner
          Container(
            color: AppTheme.background,
            padding: EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 12.h),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(4.w),
                border: Border.all(
                  color: Colors.red.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: AppTheme.error,
                        size: 18.w,
                      ),
                      SizedBox(width: 6.w),
                      Expanded(
                        child: Text(
                          'EXPIRED: ${filteredMembers.length}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.error,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.restart_alt_rounded,
                          size: 18.w,
                          color: AppTheme.mutedText,
                        ),
                        tooltip: 'Reset Sent',
                        onPressed: bulkStatus.running
                            ? null
                            : _confirmResetSent,
                        style: IconButton.styleFrom(
                          minimumSize: Size(36.w, 36.h),
                          padding: EdgeInsets.all(6.w),
                          backgroundColor: Colors.white.withValues(alpha: 0.05),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6.w),
                          ),
                        ),
                      ),
                      SizedBox(width: 6.w),
                      FilledButton.icon(
                        onPressed: bulkStatus.running
                            ? null
                            : () => _openBulkSendSheet(selectedRange),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: AppTheme.onPrimary,
                          disabledBackgroundColor:
                              AppTheme.primary.withValues(alpha: 0.3),
                          minimumSize: Size(0, 36.h),
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 6.h,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6.w),
                          ),
                        ),
                        icon: Icon(Icons.send_rounded, size: 14.w),
                        label: Text(
                          'SEND BULK',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    selectedRange.label == 'All'
                        ? 'Within 90 days of expiry (after 90 days = inactive).'
                        : 'Showing members expired in: ${selectedRange.label.toUpperCase()}',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: AppTheme.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (bulkStatus.total > 0 &&
              (bulkStatus.running ||
                  (bulkStatus.finishedAt != null &&
                      bulkStatus.finishedAt != _dismissedFinishedAt)))
            _buildBulkProgressBanner(bulkStatus),

          // List
          Expanded(
            child: ExpressiveRefreshIndicator(
              color: AppTheme.primary,
              backgroundColor: AppTheme.surfaceContainerLow,
              onRefresh: _refresh,
              child: AnimatedSwitcher(
                duration: AppMotion.duration(context, AppMotion.medium),
                child: filteredMembers.isEmpty
                    ? ListView(
                        key: const ValueKey('expired_empty'),
                        children: [
                          SizedBox(
                            height: MediaQuery.of(context).size.height * 0.5,
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.check_circle_outline,
                                    size: 56.w,
                                    color: AppTheme.mutedText,
                                  ),
                                  SizedBox(height: 12.h),
                                  Text(
                                    'No expired members',
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : ValueListenableBuilder<Set<String>>(
                        key: const ValueKey('expired_list'),
                        valueListenable: _expandedIds,
                        builder: (context, expandedIds, _) {
                          return ListView.builder(
                            addAutomaticKeepAlives: false,
                            addRepaintBoundaries: true,
                            padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 80.h),
                            itemCount: filteredMembers.length,
                            itemBuilder: (context, index) {
                              return RepaintBoundary(
                                child: _buildMemberCard(
                                  filteredMembers[index],
                                  expandedIds,
                                  sentMap,
                                  plans,
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _buildAppBar(),
      body: AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.medium),
        child: bodyChild,
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 56.w, color: AppTheme.error),
            SizedBox(height: 16.h),
            Text(
              'Failed to load expired members',
              style: GoogleFonts.anton(
                fontSize: 18.sp,
                color: Colors.white,
                letterSpacing: 1,
              ),
            ),
            SizedBox(height: 8.h),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.sp, color: AppTheme.mutedText),
            ),
            SizedBox(height: 24.h),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                minimumSize: Size(48.w, 48.h),
                padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
              ),
              icon: Icon(Icons.refresh, size: 18.w),
              label: Text(
                'Retry',
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600),
              ),
              onPressed: _refresh,
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.fast),
        child: _isSearching
            ? TextField(
                key: const ValueKey('expired_search_field'),
                controller: _searchController,
                autofocus: true,
                style: GoogleFonts.jetBrainsMono(
                  color: Colors.white,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  hintText: 'SEARCH BY NAME OR PHONE...',
                  hintStyle: GoogleFonts.jetBrainsMono(
                    color: AppTheme.mutedText,
                    fontSize: 12.sp,
                  ),
                  border: InputBorder.none,
                ),
                onChanged: (value) {
                  _debounceTimer?.cancel();
                  _debounceTimer = Timer(const Duration(milliseconds: 300), () {
                    if (mounted) {
                      ref.read(expiredSearchQueryProvider.notifier).state =
                          value.trim();
                    }
                  });
                },
              )
            : Align(
                key: const ValueKey('expired_title'),
                alignment: Alignment.centerLeft,
                child: Text(
                  'EXPIRED MEMBERS',
                  style: GoogleFonts.anton(letterSpacing: 1.5),
                ),
              ),
      ),
      centerTitle: false,
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(1.h),
        child: Divider(
          height: 1.h,
          thickness: 1.h,
          color: Colors.white.withValues(alpha: 0.05),
        ),
      ),
      actions: [
        IconButton(
          icon: AnimatedSwitcher(
            duration: AppMotion.duration(context, AppMotion.fast),
            child: Icon(
              _isSearching ? Icons.close : Icons.search,
              key: ValueKey(_isSearching),
              size: 20.w,
              color: AppTheme.primary,
            ),
          ),
          onPressed: _toggleSearch,
        ),
      ],
    );
  }

  void _toggleSearch() {
    if (_isSearching) {
      _closeSearch();
    } else {
      setState(() => _isSearching = true);
    }
  }

  void _closeSearch() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _searchController.clear();
    ref.read(expiredSearchQueryProvider.notifier).state = '';
    setState(() => _isSearching = false);
  }

  Widget _buildFilterChip(ExpiryRange range, ExpiryRange selectedRange) {
    final isSelected = selectedRange == range;
    const accentColor = AppTheme.primary;
    return InkWell(
      onTap: () => ref.read(expiredRangeFilterProvider.notifier).state = range,
      borderRadius: BorderRadius.circular(20.w),
      child: AnimatedContainer(
        duration: AppMotion.duration(context, AppMotion.fast),
        curve: AppMotion.standardCurve,
        constraints: BoxConstraints(minHeight: 36.h),
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.16)
              : AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20.w),
          border: Border.all(
            color: isSelected
                ? accentColor
                : Colors.white.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        child: Center(
          child: Text(
            range.label,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11.sp,
              fontWeight: FontWeight.bold,
              color: isSelected ? accentColor : AppTheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberCard(
    Member member,
    Set<String> expandedIds,
    Map<String, Set<String>> sentMap,
    List<GymPlan> plans,
  ) {
    final expiryDate = member.membershipExpiryDate;
    final daysExpired = member.daysExpired;
    final isExpanded = expandedIds.contains(member.id);
    final isSent = _isMemberSent(member, sentMap);
    final planName = member.activePlanNameFor(plans) ?? 'N/A';
    final imageUrl = member.imageUrl;
    final displayId = member.srNo.isNotEmpty ? member.srNo : member.id;

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
        borderRadius: BorderRadius.circular(8.w),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            InkWell(
              onTap: () {
                final ids = {..._expandedIds.value};
                if (ids.contains(member.id)) {
                  ids.remove(member.id);
                } else {
                  ids.add(member.id);
                }
                _expandedIds.value = ids;
              },
              child: Padding(
                padding: EdgeInsets.all(16.w),
                child: Row(
                  children: [
                    // Avatar
                    Hero(
                      tag: 'member-avatar-${member.id}',
                      child: Container(
                        width: 48.w,
                        height: 48.w,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4.w),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                            width: 1,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3.w),
                          child: imageUrl != null && imageUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl:
                                      CloudinaryStorageService.optimizedUrl(
                                    imageUrl,
                                    width: 200,
                                    height: 200,
                                    cropFace: true,
                                  ),
                                  fit: BoxFit.cover,
                                  placeholder: (context, url) =>
                                      _buildInitialsAvatar(member.name),
                                  errorWidget: (context, url, error) =>
                                      _buildInitialsAvatar(member.name),
                                )
                              : _buildInitialsAvatar(member.name),
                        ),
                      ),
                    ),
                    SizedBox(width: 12.w),
                    // Name & Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name.toUpperCase(),
                            style: GoogleFonts.anton(
                              textStyle: TextStyle(
                                fontSize: 16.sp,
                                color: Colors.white,
                                letterSpacing: 0.5,
                                height: 1.2,
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'ID: $displayId',
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 11.sp,
                                color: const Color(0xFFC4C9AC),
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'EXPIRED: $daysExpired DAYS AGO',
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Actions row
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed: () async {
                            final result = await Navigator.push<bool>(
                              context,
                              SharedAxisPageRoute(
                                builder: (_) => RenewalScreen(member: member),
                                transitionType:
                                    SharedAxisTransitionType.vertical,
                              ),
                            );
                            if (result == true && mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Membership renewed successfully',
                                    style: TextStyle(
                                      fontSize: 13.sp,
                                      color: AppTheme.onPrimary,
                                    ),
                                  ),
                                  backgroundColor: AppTheme.primary,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                            backgroundColor:
                                AppTheme.primary.withValues(alpha: 0.1),
                            minimumSize: Size(48.w, 48.h),
                            padding: EdgeInsets.symmetric(horizontal: 10.w),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6.w),
                            ),
                          ),
                          icon: Icon(
                            Icons.autorenew_rounded,
                            size: 16.w,
                          ),
                          label: Text(
                            'RENEW',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (member.contactNumber.isNotEmpty) ...[
                          SizedBox(width: 6.w),
                          IconButton(
                            icon: Icon(
                              Icons.chat_bubble_outline,
                              size: 20.w,
                              color: isSent
                                  ? AppTheme.mutedText
                                  : const Color(0xFF25D366),
                            ),
                            tooltip: isSent
                                ? 'Reminder sent (tap to send again)'
                                : 'Send WhatsApp',
                            onPressed: () => _handleMemberWhatsAppTap(
                              member,
                              alreadySent: isSent,
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: Size(48.w, 48.h),
                              backgroundColor: (isSent
                                      ? AppTheme.mutedText
                                      : const Color(0xFF25D366))
                                  .withValues(alpha: 0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6.w),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            ClipRect(
              child: AnimatedAlign(
                alignment: Alignment.topCenter,
                heightFactor: isExpanded ? 1.0 : 0.0,
                duration: AppMotion.duration(context, AppMotion.medium),
                curve: AppMotion.standardCurve,
                child: AnimatedOpacity(
                  opacity: isExpanded ? 1.0 : 0.0,
                  duration: AppMotion.duration(context, AppMotion.fast),
                  curve: AppMotion.standardCurve,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    child: Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoItem(
                                'Plan Type',
                                planName.toUpperCase(),
                                AppTheme.onSurface,
                              ),
                            ),
                            Expanded(
                              child: _buildInfoItem(
                                'Membership Fee',
                                '₹${member.membershipFees.toStringAsFixed(0)}',
                                AppTheme.primary,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 12.h),
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoItem(
                                'Expired On',
                                expiryDate != null
                                    ? GymDateUtils.formatDisplayDate(expiryDate)
                                    : 'N/A',
                                AppTheme.error,
                              ),
                            ),
                            Expanded(
                              child: _buildInfoItem(
                                'Contact Number',
                                member.contactNumber.isNotEmpty
                                    ? member.contactNumber
                                    : 'N/A',
                                AppTheme.onSurface,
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
              ),
            ),
          ],
      ),
    );
  }

  Widget _buildInitialsAvatar(String name) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .map((e) => e[0])
        .take(2)
        .join()
        .toUpperCase();
    return Container(
      color: const Color(0xFF3A1F1F),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            color: AppTheme.error,
            fontWeight: FontWeight.w600,
            fontSize: 18.sp,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Future<void> _handleMemberWhatsAppTap(
    Member member, {
    required bool alreadySent,
  }) async {
    if (alreadySent) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppTheme.surfaceContainer,
          title: Text(
            'Send message again?',
            style: GoogleFonts.anton(
              fontSize: 18.sp,
              color: Colors.white,
              letterSpacing: 0.8,
            ),
          ),
          content: Text(
            'A reminder was already sent to ${member.name} for this expiry date. Do you want to send it again?',
            style: TextStyle(fontSize: 13.sp, color: AppTheme.onSurface),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'No',
                style: GoogleFonts.jetBrainsMono(
                  color: AppTheme.mutedText,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                'Yes',
                style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }

    await ref.read(whatsAppSharingServiceProvider).sendWhatsApp(
      context,
      member,
      onAutoSendSuccess: () {
        if (mounted) {
          ref.invalidate(sentMemberDueKeysProvider);
        }
      },
    );
  }

  Future<void> _confirmResetSent() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.surfaceContainer,
        title: Text(
          'Reset Sent Status?',
          style: GoogleFonts.anton(
            fontSize: 18.sp,
            color: Colors.white,
            letterSpacing: 0.8,
          ),
        ),
        content: Text(
          'This will clear all sent reminder markers so expired members can be included in bulk sends again.',
          style: TextStyle(fontSize: 13.sp, color: AppTheme.onSurface),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.jetBrainsMono(
                color: AppTheme.mutedText,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: AppTheme.onPrimary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Reset',
              style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    try {
      await ref.read(bulkSendStatusProvider.notifier).resetSent();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sent reminder markers cleared',
            style: TextStyle(fontSize: 13.sp, color: AppTheme.onPrimary),
          ),
          backgroundColor: AppTheme.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to reset sent status: ${friendlyErrorMessage(e, tag: 'ResetSent')}',
            style: TextStyle(fontSize: 13.sp, color: Colors.white),
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildBulkProgressBanner(BulkSendStatus status) {
    final isRunning = status.running;
    final hasError = status.error != null && status.error!.isNotEmpty;
    final accentColor = hasError
        ? AppTheme.error
        : (isRunning ? AppTheme.primary : const Color(0xFF25D366));

    return Container(
      color: AppTheme.background,
      padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 12.h),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(12.w),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(6.w),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isRunning
                      ? Icons.sync_rounded
                      : (hasError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded),
                  color: accentColor,
                  size: 16.w,
                ),
                SizedBox(width: 6.w),
                Expanded(
                  child: Text(
                    isRunning
                        ? 'BULK SENDING • Sent ${status.sent} / ${status.total}'
                        : 'BULK COMPLETE • Sent ${status.sent} / ${status.total}',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ),
                if (!isRunning)
                  IconButton(
                    tooltip: 'Dismiss',
                    onPressed: () {
                      setState(() {
                        _dismissedFinishedAt = status.finishedAt;
                      });
                    },
                    constraints: BoxConstraints(
                      minWidth: 48.w,
                      minHeight: 48.h,
                    ),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.close,
                      size: 16.w,
                      color: AppTheme.mutedText,
                    ),
                  ),
              ],
            ),
            SizedBox(height: 8.h),
            ClipRRect(
              borderRadius: BorderRadius.circular(4.w),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: status.progress),
                duration: AppMotion.duration(context, AppMotion.medium),
                curve: AppMotion.standardCurve,
                builder: (context, value, _) {
                  return LinearProgressIndicator(
                    value: value,
                    minHeight: 6.h,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                  );
                },
              ),
            ),
            SizedBox(height: 6.h),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isRunning &&
                            status.currentMemberName != null &&
                            status.currentMemberName!.isNotEmpty
                        ? 'Current: ${status.currentMemberName}'
                        : (hasError
                            ? 'Error: ${status.error}'
                            : 'Processed ${status.processed} of ${status.total}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: hasError ? AppTheme.error : AppTheme.mutedText,
                    ),
                  ),
                ),
                if (status.failed > 0 || status.skipped > 0)
                  Text(
                    'Failed: ${status.failed} • Skipped: ${status.skipped}',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 10.sp,
                      color: AppTheme.mutedText,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openBulkSendSheet(ExpiryRange initialRange) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.w)),
      ),
      builder: (sheetContext) {
        return _BulkSendBottomSheet(
          expiryRanges: _expiryRanges,
          initialRange: initialRange,
          isMemberSent: _isMemberSent,
        );
      },
    );
  }

  Widget _buildInfoItem(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: GoogleFonts.jetBrainsMono(
            fontSize: 9.sp,
            color: AppTheme.mutedText,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 2.h),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}

class _BulkSendBottomSheet extends ConsumerStatefulWidget {
  const _BulkSendBottomSheet({
    required this.expiryRanges,
    required this.initialRange,
    required this.isMemberSent,
  });

  final List<ExpiryRange> expiryRanges;
  final ExpiryRange initialRange;
  final bool Function(Member, Map<String, Set<String>>) isMemberSent;

  @override
  ConsumerState<_BulkSendBottomSheet> createState() =>
      _BulkSendBottomSheetState();
}

class _BulkSendBottomSheetState extends ConsumerState<_BulkSendBottomSheet> {
  static const List<String> _chunkOptions = ['10', '25', '50%', 'All'];

  late ExpiryRange _selectedRange;
  String _selectedChunk = '25';
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedRange = widget.initialRange;
  }

  int _computeSelectedCount(int unsentCount) {
    if (unsentCount <= 0) return 0;
    return switch (_selectedChunk) {
      '10' => unsentCount < 10 ? unsentCount : 10,
      '25' => unsentCount < 25 ? unsentCount : 25,
      '50%' => (unsentCount / 2).ceil().clamp(1, unsentCount),
      _ => unsentCount,
    };
  }

  String _formatEstimatedTime(int count) {
    if (count <= 0) return '0 min';
    final minSeconds = count * 15;
    final maxSeconds = count * 45;
    final minMinutes = (minSeconds / 60).ceil();
    final maxMinutes = (maxSeconds / 60).ceil();
    if (minMinutes == maxMinutes) return '~$minMinutes min';
    return '~$minMinutes–$maxMinutes min';
  }

  @override
  Widget build(BuildContext context) {
    final sentMap =
        ref.watch(sentMemberDueKeysProvider).valueOrNull ?? const {};
    final allMembers =
        ref.watch(memberListProvider).valueOrNull ?? const <Member>[];
    final allExpired = allMembers
        .where((m) => m.status == MemberStatus.expired)
        .toList()
      ..sort((a, b) => b.daysExpired.compareTo(a.daysExpired));

    final inFilter = _selectedRange.label == 'All'
        ? allExpired
        : allExpired
            .where((m) =>
                m.membershipExpiryDate != null &&
                _selectedRange.includes(m.daysExpired))
            .toList();

    final unsentMembers = inFilter
        .where(
          (m) =>
              m.contactNumber.isNotEmpty && !widget.isMemberSent(m, sentMap),
        )
        .toList();

    final selectedCount = _computeSelectedCount(unsentMembers.length);
    final selectedIds =
        unsentMembers.take(selectedCount).map((m) => m.id).toList();

    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.88;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.w,
            12.h,
            16.w,
            16.h + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2.w),
                ),
              ),
            ),
            SizedBox(height: 14.h),
            Text(
              'BULK WHATSAPP REMINDERS',
              style: GoogleFonts.anton(
                fontSize: 18.sp,
                color: Colors.white,
                letterSpacing: 1.2,
              ),
            ),
            SizedBox(height: 4.h),
            Text(
              '${unsentMembers.length} unsent of ${inFilter.length} expired',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12.sp,
                fontWeight: FontWeight.bold,
                color: AppTheme.primary,
              ),
            ),
            SizedBox(height: 14.h),
            Text(
              'EXPIRY FILTER',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 10.sp,
                fontWeight: FontWeight.bold,
                color: AppTheme.mutedText,
              ),
            ),
            SizedBox(height: 8.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: [
                for (final range in widget.expiryRanges)
                  ChoiceChip(
                    label: Text(range.label),
                    selected: _selectedRange == range,
                    onSelected: (_) {
                      setState(() => _selectedRange = range);
                    },
                    selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                    backgroundColor: AppTheme.surfaceContainer,
                    side: BorderSide(
                      color: _selectedRange == range
                          ? AppTheme.primary
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                    labelStyle: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: _selectedRange == range
                          ? AppTheme.primary
                          : AppTheme.onSurface,
                    ),
                  ),
              ],
            ),
            SizedBox(height: 16.h),
            Text(
              'BATCH SIZE',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 10.sp,
                fontWeight: FontWeight.bold,
                color: AppTheme.mutedText,
              ),
            ),
            SizedBox(height: 8.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: [
                for (final option in _chunkOptions)
                  ChoiceChip(
                    label: Text(option),
                    selected: _selectedChunk == option,
                    onSelected: (_) {
                      setState(() => _selectedChunk = option);
                    },
                    selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                    backgroundColor: AppTheme.surfaceContainer,
                    side: BorderSide(
                      color: _selectedChunk == option
                          ? AppTheme.primary
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                    labelStyle: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: _selectedChunk == option
                          ? AppTheme.primary
                          : AppTheme.onSurface,
                    ),
                  ),
              ],
            ),
            SizedBox(height: 10.h),
            Text(
              selectedCount > 0
                  ? 'Sending to first $selectedCount unsent members • Est. ${_formatEstimatedTime(selectedCount)}'
                  : 'No unsent expired members with phone numbers in this filter',
              style: TextStyle(
                fontSize: 12.sp,
                color: AppTheme.mutedText,
              ),
            ),
            SizedBox(height: 16.h),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: selectedCount == 0 || _isSubmitting
                    ? null
                    : () async {
                        setState(() => _isSubmitting = true);
                        try {
                          await ref
                              .read(bulkSendStatusProvider.notifier)
                              .startBulk(selectedIds);
                          if (!context.mounted) return;
                          Navigator.of(context).pop();
                        } catch (e) {
                          if (!context.mounted) return;
                          setState(() => _isSubmitting = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                friendlyErrorMessage(e, tag: 'BulkSendSheet'),
                                style: const TextStyle(color: Colors.white),
                              ),
                              backgroundColor: Colors.red.shade700,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  disabledBackgroundColor:
                      AppTheme.primary.withValues(alpha: 0.25),
                  minimumSize: Size(double.infinity, 48.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.w),
                  ),
                ),
                child: _isSubmitting
                    ? SizedBox(
                        width: 18.w,
                        height: 18.w,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.onPrimary,
                        ),
                      )
                    : Text(
                        'SEND TO $selectedCount MEMBERS',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }
}
