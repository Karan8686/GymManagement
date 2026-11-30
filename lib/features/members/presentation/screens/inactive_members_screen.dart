import 'package:cached_network_image/cached_network_image.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/utils/sharing_utils.dart';
import '../../domain/member.dart';
import '../providers/member_providers.dart';
import '../widgets/member_shimmer_list.dart';
import 'renewal_screen.dart';

class InactiveMembersScreen extends ConsumerStatefulWidget {
  const InactiveMembersScreen({super.key});

  @override
  ConsumerState<InactiveMembersScreen> createState() =>
      _InactiveMembersScreenState();
}

class _InactiveMembersScreenState extends ConsumerState<InactiveMembersScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedMemberIds = {};
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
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
    final inactiveAsync = ref.watch(inactiveMembersProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(
          'INACTIVE MEMBERS',
          style: GoogleFonts.anton(letterSpacing: 1.5),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: Colors.white.withValues(alpha: 0.05),
          ),
        ),
      ),
      body: Builder(
        builder: (context) {
          if (membersAsync.isLoading && !membersAsync.hasValue) {
            return const MemberShimmerList();
          }

          if (membersAsync.hasError && !membersAsync.hasValue) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.w),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 64.w,
                      color: AppTheme.error,
                    ),
                    SizedBox(height: 16.h),
                    Text(
                      'Error loading data',
                      style: GoogleFonts.anton(
                        fontSize: 18.sp,
                        color: Colors.white,
                        letterSpacing: 1,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      membersAsync.error.toString(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final allMembers = membersAsync.valueOrNull ?? const <Member>[];
          if (allMembers.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.people_outline,
                    size: 64.w,
                    color: AppTheme.mutedText,
                  ),
                  SizedBox(height: 16.h),
                  Text(
                    'No members found',
                    style: GoogleFonts.anton(
                      fontSize: 16.sp,
                      color: AppTheme.mutedText,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
            );
          }

          final inactiveMembers = _applyLocalSearch(
            inactiveAsync.valueOrNull ?? const <Member>[],
          );

          return Column(
            children: [
              // Search Bar
              Container(
                color: AppTheme.background,
                padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 8.h),
                child: SearchBar(
                  controller: _searchController,
                  hintText: 'SEARCH BY NAME OR PHONE...',
                  hintStyle: WidgetStateProperty.all(
                    GoogleFonts.jetBrainsMono(
                      fontSize: 12.sp,
                      color: AppTheme.mutedText,
                    ),
                  ),
                  textStyle: WidgetStateProperty.all(
                    GoogleFonts.jetBrainsMono(
                      fontSize: 12.sp,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  leading: Icon(
                    Icons.search,
                    size: 20.w,
                    color: AppTheme.mutedText,
                  ),
                  trailing: _searchQuery.isNotEmpty
                      ? [
                          IconButton(
                            icon: Icon(
                              Icons.clear,
                              size: 20.w,
                              color: AppTheme.mutedText,
                            ),
                            onPressed: () {
                              setState(() {
                                _searchController.clear();
                                _searchQuery = '';
                              });
                            },
                          ),
                        ]
                      : null,
                  elevation: WidgetStateProperty.all(0),
                  backgroundColor:
                      WidgetStateProperty.all(AppTheme.surfaceContainerLow),
                  shape: WidgetStateProperty.all(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4.w),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  padding: WidgetStateProperty.all(
                    EdgeInsets.symmetric(horizontal: 12.w),
                  ),
                  constraints: BoxConstraints(
                    minHeight: 44.h,
                    maxHeight: 44.h,
                  ),
                  onChanged: (value) {
                    setState(() => _searchQuery = value);
                  },
                ),
              ),

              // Info Banner
              Container(
                color: AppTheme.background,
                padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 16.h),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(4.w),
                    border: Border.all(
                      color: Colors.orange.withValues(alpha: 0.2),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.block_outlined,
                            color: AppTheme.error,
                            size: 20.w,
                          ),
                          SizedBox(width: 8.w),
                          Text(
                            'INACTIVE MEMBERS: ${inactiveMembers.length}',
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
                        'Members whose memberships expired 90+ days ago.',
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
                  child: inactiveMembers.isEmpty
                      ? ListView(
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _searchQuery.isNotEmpty
                                          ? Icons.search_off
                                          : Icons.check_circle_outline,
                                      size: 56.w,
                                      color: AppTheme.mutedText,
                                    ),
                                    SizedBox(height: 16.h),
                                    Text(
                                      _searchQuery.isNotEmpty
                                          ? 'No matching inactive members'
                                          : 'No members inactive for 90+ days',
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
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 80.h),
                          itemCount: inactiveMembers.length,
                          itemBuilder: (context, index) {
                            return _buildMemberCard(
                              context,
                              inactiveMembers[index],
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMemberCard(BuildContext context, Member member) {
    final daysInactive = member.daysExpired;
    final planName = member.activePlanName ?? 'N/A';
    final isExpanded = _expandedMemberIds.contains(member.id);
    final imageUrl = member.imageUrl;
    final displayId = member.srNo.isNotEmpty ? member.srNo : member.id;
    final expiryText = member.membershipExpiryDate != null
        ? GymDateUtils.formatReadableDate(member.membershipExpiryDate!)
            .toUpperCase()
        : 'N/A';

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
                setState(() {
                  if (isExpanded) {
                    _expandedMemberIds.remove(member.id);
                  } else {
                    _expandedMemberIds.add(member.id);
                  }
                });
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
                            'INACTIVE: $daysInactive DAYS',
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
                            if (result == true && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Membership renewed successfully',
                                    style: TextStyle(
                                      color: AppTheme.onPrimary,
                                      fontSize: 13.sp,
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
                            'Plan type',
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
                            expiryText,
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
            fontSize: 18.sp,
            color: AppTheme.error,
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
