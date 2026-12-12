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
import '../../../whatsapp/presentation/whatsapp_sharing_service.dart';
import '../../../whatsapp/presentation/widgets/whatsapp_icon.dart';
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

class _InactiveMembersScreenState extends ConsumerState<InactiveMembersScreen>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<Set<String>> _expandedIds = ValueNotifier(<String>{});
  Timer? _debounceTimer;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _expandedIds.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await ref.read(memberListProvider.notifier).refresh();
  }

  void _clearSearch() {
    _debounceTimer?.cancel();
    _searchController.clear();
    ref.read(inactiveSearchQueryProvider.notifier).state = '';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final membersAsync = ref.watch(memberListProvider);
    final inactiveAsync = ref.watch(inactiveMembersProvider);
    final currentQuery = ref.watch(inactiveSearchQueryProvider);
    final plans = ref.watch(plansProvider).valueOrNull ?? GymPlans.all;

    final Widget bodyChild;
    if (membersAsync.isLoading && !membersAsync.hasValue) {
      bodyChild = const MemberShimmerList(key: ValueKey('inactive_loading'));
    } else if (membersAsync.hasError && !membersAsync.hasValue) {
      bodyChild = Center(
        key: const ValueKey('inactive_error'),
        child: Padding(
          padding: EdgeInsets.all(24.w),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64.w,
                color: context.appColors.error,
              ),
              SizedBox(height: 16.h),
              Text(
                'Error loading data',
                style: GoogleFonts.anton(
                  fontSize: 18.sp,
                  color: context.appColors.onSurface,
                  letterSpacing: 1,
                ),
              ),
              SizedBox(height: 8.h),
              Text(
                friendlyErrorMessage(membersAsync.error!, tag: 'InactiveMembers'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.sp,
                  color: context.appColors.mutedText,
                ),
              ),
              SizedBox(height: 24.h),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.appColors.primary,
                  foregroundColor: context.appColors.onPrimary,
                  minimumSize: Size(48.w, 48.h),
                  padding: EdgeInsets.symmetric(
                    horizontal: 20.w,
                    vertical: 10.h,
                  ),
                ),
                icon: Icon(Icons.refresh, size: 18.w),
                label: Text(
                  'Retry',
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: _refresh,
              ),
            ],
          ),
        ),
      );
    } else {
      final allMembers = membersAsync.valueOrNull ?? const <Member>[];
      if (allMembers.isEmpty) {
        bodyChild = Center(
          key: const ValueKey('inactive_no_members'),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.people_outline,
                size: 64.w,
                color: context.appColors.mutedText,
              ),
              SizedBox(height: 16.h),
              Text(
                'No members found',
                style: GoogleFonts.anton(
                  fontSize: 16.sp,
                  color: context.appColors.mutedText,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        );
      } else {
        final inactiveMembers = inactiveAsync.valueOrNull ?? const <Member>[];

        bodyChild = Column(
          key: const ValueKey('inactive_content'),
          children: [
            // Search Bar
            Container(
              color: context.appColors.background,
              padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 8.h),
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder: (context, searchValue, _) {
                  final showClear =
                      currentQuery.isNotEmpty || searchValue.text.isNotEmpty;
                  return SearchBar(
                    controller: _searchController,
                    hintText: 'SEARCH BY NAME OR PHONE...',
                    hintStyle: WidgetStateProperty.all(
                      GoogleFonts.jetBrainsMono(
                        fontSize: 12.sp,
                        color: context.appColors.mutedText,
                      ),
                    ),
                    textStyle: WidgetStateProperty.all(
                      GoogleFonts.jetBrainsMono(
                        fontSize: 12.sp,
                        color: context.appColors.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    leading: Icon(
                      Icons.search,
                      size: 20.w,
                      color: context.appColors.mutedText,
                    ),
                    trailing: showClear
                        ? [
                            IconButton(
                              icon: Icon(
                                Icons.clear,
                                size: 20.w,
                                color: context.appColors.mutedText,
                              ),
                              onPressed: _clearSearch,
                            ),
                          ]
                        : null,
                    elevation: WidgetStateProperty.all(0),
                    backgroundColor:
                        WidgetStateProperty.all(context.appColors.surfaceContainerLow),
                    shape: WidgetStateProperty.all(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.w),
                        side: BorderSide(
                          color: context.appColors.subtleBorder,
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
                      _debounceTimer?.cancel();
                      _debounceTimer = Timer(
                        const Duration(milliseconds: 300),
                        () {
                          if (mounted) {
                            ref
                                .read(inactiveSearchQueryProvider.notifier)
                                .state = value;
                          }
                        },
                      );
                    },
                  );
                },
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
                          color: context.appColors.error,
                          size: 20.w,
                        ),
                        SizedBox(width: 8.w),
                        Text(
                          'INACTIVE MEMBERS: ${inactiveMembers.length}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.bold,
                            color: context.appColors.error,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'Members whose memberships expired 90+ days ago.',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: context.appColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // List
            Expanded(
              child: ExpressiveRefreshIndicator(
                color: context.appColors.primary,
                backgroundColor: context.appColors.surfaceContainerLow,
                onRefresh: _refresh,
                child: AnimatedSwitcher(
                  duration: AppMotion.duration(context, AppMotion.medium),
                  child: inactiveMembers.isEmpty
                      ? ListView(
                          key: const ValueKey('inactive_empty_list'),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      currentQuery.isNotEmpty
                                          ? Icons.search_off
                                          : Icons.check_circle_outline,
                                      size: 56.w,
                                      color: context.appColors.mutedText,
                                    ),
                                    SizedBox(height: 16.h),
                                    Text(
                                      currentQuery.isNotEmpty
                                          ? 'No matching inactive members'
                                          : 'No members inactive for 90+ days',
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        color: context.appColors.mutedText,
                                      ),
                                    ),
                                    if (currentQuery.isNotEmpty) ...[
                                      SizedBox(height: 14.h),
                                      OutlinedButton.icon(
                                        onPressed: _clearSearch,
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: context.appColors.primary,
                                          side: BorderSide(
                                            color: context.appColors.primary
                                                .withValues(alpha: 0.4),
                                          ),
                                          minimumSize: Size(48.w, 48.h),
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 16.w,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(8.w),
                                          ),
                                        ),
                                        icon: Icon(
                                          Icons.filter_alt_off_rounded,
                                          size: 16.w,
                                        ),
                                        label: Text(
                                          'Clear filters',
                                          style: TextStyle(
                                            fontSize: 13.sp,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )
                      : ValueListenableBuilder<Set<String>>(
                          key: const ValueKey('inactive_list'),
                          valueListenable: _expandedIds,
                          builder: (context, expandedIds, _) {
                            return ListView.builder(
                              padding:
                                  EdgeInsets.fromLTRB(12.w, 0, 12.w, 80.h),
                              itemCount: inactiveMembers.length,
                              itemBuilder: (context, index) {
                                final member = inactiveMembers[index];
                                return RepaintBoundary(
                                  key: ValueKey(member.id),
                                  child: _buildMemberCard(
                                    member,
                                    expandedIds,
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
    }

    return Scaffold(
      backgroundColor: context.appColors.background,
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
            color: context.appColors.divider,
          ),
        ),
      ),
      body: AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.medium),
        child: bodyChild,
      ),
    );
  }

  Widget _buildMemberCard(
    Member member,
    Set<String> expandedIds,
    List<GymPlan> plans,
  ) {
    final daysInactive = member.daysExpired;
    final planName = member.activePlanNameFor(plans) ?? 'N/A';
    final imageUrl = member.imageUrl;
    final displayId = member.srNo.isNotEmpty ? member.srNo : member.id;
    final expiryText = member.membershipExpiryDate != null
        ? GymDateUtils.formatReadableDate(member.membershipExpiryDate!)
            .toUpperCase()
        : 'N/A';
    final isExpanded = expandedIds.contains(member.id);

    return Container(
          margin: EdgeInsets.only(bottom: 12.h),
          decoration: BoxDecoration(
            color: context.appColors.surfaceContainer,
            border: Border.all(
              color: context.appColors.subtleBorder,
              width: 1,
            ),
            borderRadius: BorderRadius.circular(8.w),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                InkWell(
                  onTap: () {
                    final next = Set<String>.from(expandedIds);
                    if (isExpanded) {
                      next.remove(member.id);
                    } else {
                      next.add(member.id);
                    }
                    _expandedIds.value = next;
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
                                    color: context.appColors.onSurface,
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
                                    color: context.appColors.mutedText,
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
                                    color: context.appColors.error,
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
                                    builder: (_) =>
                                        RenewalScreen(member: member),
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
                                          color: context.appColors.onPrimary,
                                          fontSize: 13.sp,
                                        ),
                                      ),
                                      backgroundColor: context.appColors.primary,
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: context.appColors.primary,
                                backgroundColor:
                                    context.appColors.primary.withValues(alpha: 0.1),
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
                                icon: WhatsAppIcon(
                                  size: 20.w,
                                  color: const Color(0xFF25D366),
                                ),
                                tooltip: 'Send WhatsApp',
                                onPressed: () => ref
                                    .read(whatsAppSharingServiceProvider)
                                    .sendWhatsApp(context, member),
                                style: IconButton.styleFrom(
                                  minimumSize: Size(48.w, 48.h),
                                  backgroundColor: const Color(0xFF25D366)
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
                                    'Plan type',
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
                                    expiryText,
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
            fontSize: 18.sp,
            color: context.appColors.error,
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
