import 'dart:async';
import 'package:animations/animations.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../../whatsapp/presentation/widgets/whatsapp_icon.dart';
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
    ExpiryRange('All', 1, 89),
    ExpiryRange('1–10 days', 1, 10),
    ExpiryRange('11–20 days', 11, 20),
    ExpiryRange('21–30 days', 21, 30),
    ExpiryRange('31–60 days', 31, 60),
    ExpiryRange('61–89 days', 61, 89),
  ];

  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<Set<String>> _expandedIds = ValueNotifier(<String>{});
  final ValueNotifier<Set<String>> _selectedIds = ValueNotifier(<String>{});
  Timer? _debounceTimer;
  bool _isSearching = false;
  bool _isSelectionMode = false;
  bool _isSubmittingSelection = false;
  DateTime? _dismissedFinishedAt;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    _expandedIds.dispose();
    _selectedIds.dispose();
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
    ref.listen<AsyncValue<List<Member>>>(expiredMembersProvider, (_, next) {
      final visible = next.valueOrNull;
      if (visible == null || _selectedIds.value.isEmpty) return;
      final visibleIds = visible.map((m) => m.id).toSet();
      final pruned = _selectedIds.value.where(visibleIds.contains).toSet();
      if (pruned.length != _selectedIds.value.length) {
        _selectedIds.value = pruned;
      }
    });
    final selectedRange =
        ref.watch(expiredRangeFilterProvider) ?? _expiryRanges.first;
    final sentMap =
        ref.watch(sentMemberDueKeysProvider).valueOrNull ?? const {};
    final bulkStatus =
        ref.watch(bulkSendStatusProvider).valueOrNull ?? const BulkSendStatus.idle();
    final plans = ref.watch(plansProvider).valueOrNull ?? GymPlans.all;
    final filteredMembers = expiredAsync.valueOrNull ?? const <Member>[];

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
      bodyChild = Column(
        key: const ValueKey('expired_content'),
        children: [
          // Filter Chips
          Container(
            height: 44.h,
            color: context.appColors.background,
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
            color: context.appColors.background,
            padding: EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 12.h),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainerLow,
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
                        color: context.appColors.error,
                        size: 18.w,
                      ),
                      SizedBox(width: 6.w),
                      Expanded(
                        child: Text(
                          'EXPIRED: ${filteredMembers.length}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.bold,
                            color: context.appColors.error,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.restart_alt_rounded,
                          size: 18.w,
                          color: context.appColors.mutedText,
                        ),
                        tooltip: 'Reset Sent',
                        onPressed: bulkStatus.running
                            ? null
                            : _confirmResetSent,
                        style: IconButton.styleFrom(
                          minimumSize: Size(36.w, 36.h),
                          padding: EdgeInsets.all(6.w),
                          backgroundColor: context.appColors.divider,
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
                          backgroundColor: context.appColors.primary,
                          foregroundColor: context.appColors.onPrimary,
                          disabledBackgroundColor:
                              context.appColors.primary.withValues(alpha: 0.3),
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
                      color: context.appColors.mutedText,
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
              color: context.appColors.primary,
              backgroundColor: context.appColors.surfaceContainerLow,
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
                                    color: context.appColors.mutedText,
                                  ),
                                  SizedBox(height: 12.h),
                                  Text(
                                    'No expired members',
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      color: context.appColors.mutedText,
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
                              final member = filteredMembers[index];
                              return RepaintBoundary(
                                key: ValueKey(member.id),
                                child: _isSelectionMode
                                    ? ValueListenableBuilder<Set<String>>(
                                        valueListenable: _selectedIds,
                                        builder: (context, selectedIds, _) {
                                          return _buildMemberCard(
                                            member,
                                            expandedIds,
                                            selectedIds,
                                            sentMap,
                                            plans,
                                          );
                                        },
                                      )
                                    : _buildMemberCard(
                                        member,
                                        expandedIds,
                                        const <String>{},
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

    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelectionMode) {
          _exitSelectionMode();
        }
      },
      child: Scaffold(
        backgroundColor: context.appColors.background,
        appBar: _buildAppBar(filteredMembers),
        body: AnimatedSwitcher(
          duration: AppMotion.duration(context, AppMotion.medium),
          child: bodyChild,
        ),
        bottomNavigationBar: _isSelectionMode
            ? ValueListenableBuilder<Set<String>>(
                valueListenable: _selectedIds,
                builder: (context, selectedIds, _) {
                  return _buildSelectionBottomBar(
                    filteredMembers: filteredMembers,
                    selectedIds: selectedIds,
                    sentMap: sentMap,
                    bulkStatus: bulkStatus,
                  );
                },
              )
            : null,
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
            Icon(Icons.error_outline, size: 56.w, color: context.appColors.error),
            SizedBox(height: 16.h),
            Text(
              'Failed to load expired members',
              style: GoogleFonts.anton(
                fontSize: 18.sp,
                color: context.appColors.onSurface,
                letterSpacing: 1,
              ),
            ),
            SizedBox(height: 8.h),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.sp, color: context.appColors.mutedText),
            ),
            SizedBox(height: 24.h),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.appColors.primary,
                foregroundColor: context.appColors.onPrimary,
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

  PreferredSizeWidget _buildAppBar(List<Member> filteredMembers) {
    if (_isSelectionMode) {
      return PreferredSize(
        preferredSize: Size.fromHeight(kToolbarHeight + 1.h),
        child: ValueListenableBuilder<Set<String>>(
          valueListenable: _selectedIds,
          builder: (context, selectedIds, _) {
            final eligibleIds = filteredMembers
                .where((m) => m.contactNumber.isNotEmpty)
                .map((m) => m.id)
                .toSet();
            final allEligibleSelected = eligibleIds.isNotEmpty &&
                eligibleIds.every((id) => selectedIds.contains(id));

            return AppBar(
              leading: IconButton(
                icon: Icon(Icons.close_rounded, color: context.appColors.onSurface),
                tooltip: 'Cancel selection',
                onPressed: _exitSelectionMode,
              ),
              title: Text(
                '${selectedIds.length} SELECTED',
                style: GoogleFonts.anton(letterSpacing: 1.5),
              ),
              centerTitle: false,
              bottom: PreferredSize(
                preferredSize: Size.fromHeight(1.h),
                child: Divider(
                  height: 1.h,
                  thickness: 1.h,
                  color: context.appColors.divider,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: eligibleIds.isEmpty
                      ? null
                      : () => _toggleSelectAll(eligibleIds, allEligibleSelected),
                  child: Text(
                    allEligibleSelected ? 'CLEAR' : 'SELECT ALL',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: eligibleIds.isEmpty
                          ? context.appColors.mutedText
                          : context.appColors.primary,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

    return AppBar(
      title: AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.fast),
        child: _isSearching
            ? TextField(
                key: const ValueKey('expired_search_field'),
                controller: _searchController,
                autofocus: true,
                style: GoogleFonts.jetBrainsMono(
                  color: context.appColors.onSurface,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  hintText: 'SEARCH BY NAME OR PHONE...',
                  hintStyle: GoogleFonts.jetBrainsMono(
                    color: context.appColors.mutedText,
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
          color: context.appColors.divider,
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
              color: context.appColors.primary,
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

  void _enterSelectionMode(Member member) {
    HapticFeedback.selectionClick();
    if (member.contactNumber.isEmpty) {
      _showNoPhoneSnackBar();
      return;
    }
    setState(() {
      _isSelectionMode = true;
    });
    _selectedIds.value = {..._selectedIds.value, member.id};
  }

  void _exitSelectionMode() {
    _selectedIds.value = <String>{};
    if (_isSelectionMode) {
      setState(() {
        _isSelectionMode = false;
        _isSubmittingSelection = false;
      });
    }
  }

  void _toggleSelectMember(Member member) {
    if (member.contactNumber.isEmpty) {
      _showNoPhoneSnackBar();
      return;
    }
    final next = {..._selectedIds.value};
    if (next.contains(member.id)) {
      next.remove(member.id);
    } else {
      next.add(member.id);
    }
    _selectedIds.value = next;
  }

  void _toggleSelectAll(Set<String> eligibleIds, bool allSelected) {
    final next = {..._selectedIds.value};
    if (allSelected) {
      next.removeAll(eligibleIds);
    } else {
      next.addAll(eligibleIds);
    }
    _selectedIds.value = next;
  }

  void _showNoPhoneSnackBar() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Member has no phone number',
          style: TextStyle(fontSize: 13.sp, color: context.appColors.onSurface),
        ),
        backgroundColor: context.appColors.surfaceContainer,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _sendSelectedBulk(List<String> memberIds) async {
    if (memberIds.isEmpty || _isSubmittingSelection) return;
    setState(() => _isSubmittingSelection = true);
    try {
      await ref.read(bulkSendStatusProvider.notifier).startBulk(memberIds);
      if (!mounted) return;
      _exitSelectionMode();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmittingSelection = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, tag: 'BulkSendSelection'),
            style: TextStyle(color: context.appColors.onSurface),
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildSelectionBottomBar({
    required List<Member> filteredMembers,
    required Set<String> selectedIds,
    required Map<String, Set<String>> sentMap,
    required BulkSendStatus bulkStatus,
  }) {
    final selectedMembers =
        filteredMembers.where((m) => selectedIds.contains(m.id)).toList();
    final visibleSelectedIds =
        selectedMembers.map((m) => m.id).toList(growable: false);
    final count = selectedMembers.length;
    final alreadySentCount =
        selectedMembers.where((m) => _isMemberSent(m, sentMap)).length;
    final canSend = count > 0 && !bulkStatus.running && !_isSubmittingSelection;

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 12.h),
        decoration: BoxDecoration(
          color: context.appColors.surfaceContainer,
          border: Border(
            top: BorderSide(
              color: context.appColors.subtleBorder,
              width: 1,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    count > 0
                        ? '$count selected • Est. ${_formatBulkEstimatedTime(count)}'
                        : 'Tap members to select',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: context.appColors.onSurface,
                    ),
                  ),
                  if (alreadySentCount > 0) ...[
                    SizedBox(height: 2.h),
                    Text(
                      'Includes $alreadySentCount already sent',
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: context.appColors.mutedText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 10.w),
            FilledButton.icon(
              onPressed: canSend
                  ? () => _sendSelectedBulk(visibleSelectedIds)
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: context.appColors.primary,
                foregroundColor: context.appColors.onPrimary,
                disabledBackgroundColor:
                    context.appColors.primary.withValues(alpha: 0.25),
                minimumSize: Size(0, 42.h),
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.w),
                ),
              ),
              icon: _isSubmittingSelection
                  ? SizedBox(
                      width: 14.w,
                      height: 14.w,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.appColors.onPrimary,
                      ),
                    )
                  : Icon(Icons.send_rounded, size: 15.w),
              label: Text(
                'SEND BULK ($count)',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(ExpiryRange range, ExpiryRange selectedRange) {
    final isSelected = selectedRange == range;
    final accentColor = context.appColors.primary;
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
              : context.appColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20.w),
          border: Border.all(
            color: isSelected
                ? accentColor
                : context.appColors.subtleBorder,
            width: 1,
          ),
        ),
        child: Center(
          child: Text(
            range.label,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11.sp,
              fontWeight: FontWeight.bold,
              color: isSelected ? accentColor : context.appColors.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberCard(
    Member member,
    Set<String> expandedIds,
    Set<String> selectedIds,
    Map<String, Set<String>> sentMap,
    List<GymPlan> plans,
  ) {
    final expiryDate = member.membershipExpiryDate;
    final daysExpired = member.daysExpired;
    final isExpanded = !_isSelectionMode && expandedIds.contains(member.id);
    final isSelected = _isSelectionMode && selectedIds.contains(member.id);
    final isSent = _isMemberSent(member, sentMap);
    final planName = member.activePlanNameFor(plans) ?? 'N/A';
    final imageUrl = member.imageUrl;
    final displayId = member.srNo.isNotEmpty ? member.srNo : member.id;

    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      decoration: BoxDecoration(
        color: isSelected
            ? context.appColors.primary.withValues(alpha: 0.08)
            : context.appColors.surfaceContainer,
        border: Border.all(
          color: isSelected
              ? context.appColors.primary
              : context.appColors.subtleBorder,
          width: isSelected ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(8.w),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            InkWell(
              onTap: () {
                if (_isSelectionMode) {
                  _toggleSelectMember(member);
                  return;
                }
                final ids = {..._expandedIds.value};
                if (ids.contains(member.id)) {
                  ids.remove(member.id);
                } else {
                  ids.add(member.id);
                }
                _expandedIds.value = ids;
              },
              onLongPress: () {
                if (_isSelectionMode) {
                  _toggleSelectMember(member);
                } else {
                  _enterSelectionMode(member);
                }
              },
              borderRadius: BorderRadius.circular(8.w),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                child: Row(
                  children: [
                    // Avatar
                    Hero(
                      tag: 'member-avatar-${member.id}',
                      child: Container(
                        width: 42.w,
                        height: 42.w,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4.w),
                          border: Border.all(
                            color: context.appColors.subtleBorder,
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
                    SizedBox(width: 10.w),
                    // Name & Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.anton(
                              textStyle: TextStyle(
                                fontSize: 15.sp,
                                color: context.appColors.onSurface,
                                letterSpacing: 0.5,
                                height: 1.2,
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'ID: $displayId',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 10.5.sp,
                                color: context.appColors.mutedText,
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            expiryDate == null
                                ? 'EXPIRY DATE NOT SET'
                                : 'EXPIRED: $daysExpired DAYS AGO',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.bold,
                                color: context.appColors.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 6.w),
                    // Actions row or selection indicator
                    if (_isSelectionMode)
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6.w),
                        child: Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 24.w,
                          color: isSelected
                              ? context.appColors.primary
                              : (member.contactNumber.isEmpty
                                  ? context.appColors.mutedText.withValues(alpha: 0.3)
                                  : context.appColors.mutedText),
                        ),
                      )
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.autorenew_rounded,
                              size: 19.w,
                              color: context.appColors.primary,
                            ),
                            tooltip: 'Renew Membership',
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
                                        color: context.appColors.onPrimary,
                                      ),
                                    ),
                                    backgroundColor: context.appColors.primary,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                            style: IconButton.styleFrom(
                              minimumSize: Size(40.w, 40.h),
                              padding: EdgeInsets.all(8.w),
                              backgroundColor:
                                  context.appColors.primary.withValues(alpha: 0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6.w),
                              ),
                            ),
                          ),
                          if (member.contactNumber.isNotEmpty) ...[
                            SizedBox(width: 6.w),
                            IconButton(
                              icon: WhatsAppIcon(
                                size: 19.w,
                                color: isSent
                                    ? context.appColors.mutedText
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
                                minimumSize: Size(40.w, 40.h),
                                padding: EdgeInsets.all(8.w),
                                backgroundColor: (isSent
                                        ? context.appColors.mutedText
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
                      color: context.appColors.divider,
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
                                context.appColors.onSurface,
                              ),
                            ),
                            Expanded(
                              child: _buildInfoItem(
                                'Membership Fee',
                                '₹${member.membershipFees.toStringAsFixed(0)}',
                                context.appColors.primary,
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
                                context.appColors.error,
                              ),
                            ),
                            Expanded(
                              child: _buildInfoItem(
                                'Contact Number',
                                member.contactNumber.isNotEmpty
                                    ? member.contactNumber
                                    : 'N/A',
                                context.appColors.onSurface,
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
      color: context.appColors.error.withValues(alpha: 0.14),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            color: context.appColors.error,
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
          backgroundColor: context.appColors.surfaceContainer,
          title: Text(
            'Send message again?',
            style: GoogleFonts.anton(
              fontSize: 18.sp,
              color: context.appColors.onSurface,
              letterSpacing: 0.8,
            ),
          ),
          content: Text(
            'A reminder was already sent to ${member.name} for this expiry date. Do you want to send it again?',
            style: TextStyle(fontSize: 13.sp, color: context.appColors.onSurface),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'No',
                style: GoogleFonts.jetBrainsMono(
                  color: context.appColors.mutedText,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.appColors.primary,
                foregroundColor: context.appColors.onPrimary,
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
        backgroundColor: context.appColors.surfaceContainer,
        title: Text(
          'Reset Sent Status?',
          style: GoogleFonts.anton(
            fontSize: 18.sp,
            color: context.appColors.onSurface,
            letterSpacing: 0.8,
          ),
        ),
        content: Text(
          'This will clear all sent reminder markers so expired members can be included in bulk sends again.',
          style: TextStyle(fontSize: 13.sp, color: context.appColors.onSurface),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.jetBrainsMono(
                color: context.appColors.mutedText,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.appColors.error,
              foregroundColor: context.appColors.onPrimary,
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
            style: TextStyle(fontSize: 13.sp, color: context.appColors.onPrimary),
          ),
          backgroundColor: context.appColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to reset sent status: ${friendlyErrorMessage(e, tag: 'ResetSent')}',
            style: TextStyle(fontSize: 13.sp, color: context.appColors.onSurface),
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
        ? context.appColors.error
        : (isRunning ? context.appColors.primary : const Color(0xFF25D366));

    return Container(
      color: context.appColors.background,
      padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 12.h),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(12.w),
        decoration: BoxDecoration(
          color: context.appColors.surfaceContainerLow,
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
                      color: context.appColors.mutedText,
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
                    backgroundColor: context.appColors.subtleBorder,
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
                      color: hasError ? context.appColors.error : context.appColors.mutedText,
                    ),
                  ),
                ),
                if (status.failed > 0 || status.skipped > 0)
                  Text(
                    'Failed: ${status.failed} • Skipped: ${status.skipped}',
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
    );
  }

  Future<void> _openBulkSendSheet(ExpiryRange initialRange) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surfaceContainerLow,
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
            color: context.appColors.mutedText,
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

String _formatBulkEstimatedTime(int count) {
  if (count <= 0) return '0 min';
  final minSeconds = count * 15;
  final maxSeconds = count * 45;
  final minMinutes = (minSeconds / 60).ceil();
  final maxMinutes = (maxSeconds / 60).ceil();
  if (minMinutes == maxMinutes) return '~$minMinutes min';
  return '~$minMinutes–$maxMinutes min';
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
  String? _submitError;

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

  String _formatEstimatedTime(int count) => _formatBulkEstimatedTime(count);

  @override
  Widget build(BuildContext context) {
    final sentMap =
        ref.watch(sentMemberDueKeysProvider).valueOrNull ?? const {};
    final allMembers =
        ref.watch(memberListProvider).valueOrNull ?? const <Member>[];
    final now = DateTime.now();
    final allExpired = allMembers
        .where((m) => m.status == MemberStatus.expired)
        .toList()
      ..sort((a, b) => b.daysExpiredAt(now).compareTo(a.daysExpiredAt(now)));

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
                  color: context.appColors.outline,
                  borderRadius: BorderRadius.circular(2.w),
                ),
              ),
            ),
            SizedBox(height: 14.h),
            Text(
              'BULK WHATSAPP REMINDERS',
              style: GoogleFonts.anton(
                fontSize: 18.sp,
                color: context.appColors.onSurface,
                letterSpacing: 1.2,
              ),
            ),
            SizedBox(height: 4.h),
            Text(
              '${unsentMembers.length} unsent of ${inFilter.length} expired',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12.sp,
                fontWeight: FontWeight.bold,
                color: context.appColors.primary,
              ),
            ),
            SizedBox(height: 14.h),
            Text(
              'EXPIRY FILTER',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 10.sp,
                fontWeight: FontWeight.bold,
                color: context.appColors.mutedText,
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
                      setState(() {
                        _selectedRange = range;
                        _submitError = null;
                      });
                    },
                    selectedColor: context.appColors.primary.withValues(alpha: 0.18),
                    backgroundColor: context.appColors.surfaceContainer,
                    side: BorderSide(
                      color: _selectedRange == range
                          ? context.appColors.primary
                          : context.appColors.subtleBorder,
                    ),
                    labelStyle: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: _selectedRange == range
                          ? context.appColors.primary
                          : context.appColors.onSurface,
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
                color: context.appColors.mutedText,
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
                      setState(() {
                        _selectedChunk = option;
                        _submitError = null;
                      });
                    },
                    selectedColor: context.appColors.primary.withValues(alpha: 0.18),
                    backgroundColor: context.appColors.surfaceContainer,
                    side: BorderSide(
                      color: _selectedChunk == option
                          ? context.appColors.primary
                          : context.appColors.subtleBorder,
                    ),
                    labelStyle: GoogleFonts.jetBrainsMono(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: _selectedChunk == option
                          ? context.appColors.primary
                          : context.appColors.onSurface,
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
                color: context.appColors.mutedText,
              ),
            ),
            SizedBox(height: 16.h),
            if (_submitError != null) ...[
              Container(
                width: double.infinity,
                margin: EdgeInsets.only(bottom: 12.h),
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: context.appColors.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8.w),
                  border: Border.all(
                    color: context.appColors.error.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  _submitError!,
                  style: TextStyle(fontSize: 12.sp, color: context.appColors.error),
                ),
              ),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: selectedCount == 0 || _isSubmitting
                    ? null
                    : () async {
                        setState(() {
                          _isSubmitting = true;
                          _submitError = null;
                        });
                        try {
                          await ref
                              .read(bulkSendStatusProvider.notifier)
                              .startBulk(selectedIds);
                          if (!context.mounted) return;
                          Navigator.of(context).pop();
                        } catch (e) {
                          if (!context.mounted) return;
                          setState(() {
                            _isSubmitting = false;
                            _submitError =
                                friendlyErrorMessage(e, tag: 'BulkSendSheet');
                          });
                        }
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: context.appColors.primary,
                  foregroundColor: context.appColors.onPrimary,
                  disabledBackgroundColor:
                      context.appColors.primary.withValues(alpha: 0.25),
                  minimumSize: Size(double.infinity, 48.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.w),
                  ),
                ),
                child: _isSubmitting
                    ? SizedBox(
                        width: 18.w,
                        height: 18.w,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.appColors.onPrimary,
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
