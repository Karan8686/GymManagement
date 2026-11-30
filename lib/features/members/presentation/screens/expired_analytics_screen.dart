import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/utils/sharing_utils.dart';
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
    extends ConsumerState<ExpiredAnalyticsScreen> {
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
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    _expandedIds.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await ref.read(memberListProvider.notifier).refresh();
  }

  List<Member> _applyLocalSearch(List<Member> members) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return members;
    return members
        .where(
          (m) =>
              m.name.toLowerCase().contains(query) ||
              m.contactNumber.toLowerCase().contains(query),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(memberListProvider);
    final expiredAsync = ref.watch(expiredMembersProvider);
    final selectedRange =
        ref.watch(expiredRangeFilterProvider) ?? _expiryRanges.first;

    if (membersAsync.isLoading && !membersAsync.hasValue) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: _buildAppBar(),
        body: const MemberShimmerList(),
      );
    }

    final filteredMembers = _applyLocalSearch(
      expiredAsync.valueOrNull ?? const <Member>[],
    );

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _buildAppBar(),
      body: Column(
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
                      Text(
                        'EXPIRED: ${filteredMembers.length}',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.error,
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

          // List
          Expanded(
            child: ExpressiveRefreshIndicator(
              color: AppTheme.primary,
              backgroundColor: AppTheme.surfaceContainerLow,
              onRefresh: _refresh,
              child: filteredMembers.isEmpty
                  ? ListView(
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
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: _isSearching
          ? TextField(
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
                    setState(() => _searchQuery = value.trim());
                  }
                });
              },
            )
          : Text(
              'EXPIRED MEMBERS',
              style: GoogleFonts.anton(letterSpacing: 1.5),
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
          icon: Icon(
            _isSearching ? Icons.close : Icons.search,
            size: 20.w,
            color: AppTheme.primary,
          ),
          onPressed: () {
            setState(() {
              _isSearching = !_isSearching;
              if (!_isSearching) {
                _searchQuery = '';
                _searchController.clear();
              }
            });
          },
        ),
      ],
    );
  }

  Widget _buildFilterChip(ExpiryRange range, ExpiryRange selectedRange) {
    final isSelected = selectedRange == range;
    return ChoiceChip(
      label: Text(range.label.toUpperCase()),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          ref.read(expiredRangeFilterProvider.notifier).state = range;
        }
      },
      labelStyle: GoogleFonts.jetBrainsMono(
        fontSize: 10.sp,
        fontWeight: FontWeight.bold,
        color: isSelected ? AppTheme.onPrimary : AppTheme.onSurface,
      ),
      backgroundColor: AppTheme.surfaceContainerLow,
      selectedColor: AppTheme.primary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4.w),
        side: BorderSide(
          color: isSelected
              ? AppTheme.primary
              : Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      showCheckmark: false,
    );
  }

  Widget _buildMemberCard(Member member, Set<String> expandedIds) {
    final expiryDate = member.membershipExpiryDate;
    final daysExpired = member.daysExpired;
    final isExpanded = expandedIds.contains(member.id);
    final planName = member.activePlanName ?? 'N/A';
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
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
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
                    Container(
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
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                placeholder: (context, url) =>
                                    _buildInitialsAvatar(member.name),
                                errorWidget: (context, url, error) =>
                                    _buildInitialsAvatar(member.name),
                              )
                            : _buildInitialsAvatar(member.name),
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
                        IconButton(
                          icon: Icon(
                            Icons.sync,
                            size: 20.w,
                            color: AppTheme.primary,
                          ),
                          tooltip: 'Renew Membership',
                          onPressed: () async {
                            final result = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => RenewalScreen(member: member),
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
                          style: IconButton.styleFrom(
                            backgroundColor:
                                AppTheme.primary.withValues(alpha: 0.1),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4.w),
                            ),
                          ),
                        ),
                        if (member.contactNumber.isNotEmpty) ...[
                          SizedBox(width: 8.w),
                          IconButton(
                            icon: Icon(
                              Icons.chat_bubble_outline,
                              size: 20.w,
                              color: const Color(0xFF25D366),
                            ),
                            tooltip: 'Send WhatsApp',
                            onPressed: () =>
                                SharingUtils.sendWhatsApp(context, member),
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366)
                                  .withValues(alpha: 0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4.w),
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
            if (isExpanded) ...[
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
          ],
        ),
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
