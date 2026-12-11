import 'dart:async';
import 'package:animations/animations.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/utils/error_message_utils.dart';
import '../../../../services/network_service.dart';
import '../../../auth/presentation/auth_providers.dart';
import '../../../auth/presentation/screens/no_network_screen.dart';
import '../../../import/presentation/screens/csv_import_screen.dart';
import '../../../plans/presentation/providers/plan_providers.dart';
import '../../../plans/presentation/screens/manage_plans_screen.dart';
import '../../../whatsapp/presentation/screens/whatsapp_admin_screen.dart';
import '../../../whatsapp/presentation/widgets/whatsapp_icon.dart';
import '../../domain/member.dart';
import '../providers/member_providers.dart';
import '../widgets/member_card.dart';
import '../widgets/member_shimmer_list.dart';
import 'add_edit_member_screen.dart';
import 'member_detail_screen.dart';

enum _HomeStatusFilter { all, active, expiring }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with AutomaticKeepAliveClientMixin {
  StreamSubscription<bool>? _networkSubscription;
  bool _isNetworkConnected = true;

  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  Timer? _debounceTimer;
  _HomeStatusFilter _statusFilter = _HomeStatusFilter.all;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _checkNetworkStatus();
    _networkSubscription =
        ref.read(networkServiceProvider).connectionStatus.listen((connected) {
      if (mounted) {
        setState(() => _isNetworkConnected = connected);
      }
    });
  }

  @override
  void dispose() {
    _networkSubscription?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  Future<void> _checkNetworkStatus() async {
    final isConnected =
        await ref.read(networkServiceProvider).checkConnection();
    if (mounted) {
      setState(() => _isNetworkConnected = isConnected);
    }
  }

  Future<bool> _refreshMembers() async {
    await ref.read(memberListProvider.notifier).refresh();
    return !ref.read(memberListProvider).hasError;
  }

  List<Member> _applyStatusFilter(List<Member> members) {
    switch (_statusFilter) {
      case _HomeStatusFilter.all:
        return members;
      case _HomeStatusFilter.active:
        return members.where((m) => m.status == MemberStatus.active).toList();
      case _HomeStatusFilter.expiring:
        return members
            .where((m) => m.status == MemberStatus.expiringSoon)
            .toList();
    }
  }

  void _clearAllFilters() {
    _debounceTimer?.cancel();
    _searchController.clear();
    ref.read(homeSearchQueryProvider.notifier).state = '';
    setState(() => _statusFilter = _HomeStatusFilter.all);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final membersAsync = ref.watch(memberListProvider);
    final filteredAsync = ref.watch(filteredHomeMembersProvider);
    final currentUser = ref.watch(currentUserProvider);
    final plans = ref.watch(plansProvider).valueOrNull;
    final hasCachedData =
        membersAsync.hasValue && (membersAsync.value?.isNotEmpty ?? false);

    final Widget bodyChild;
    if (!_isNetworkConnected && !hasCachedData) {
      bodyChild = NoNetworkScreen(
        key: const ValueKey('home_no_network'),
        onRetry: _checkNetworkStatus,
      );
    } else if (membersAsync.isLoading && !membersAsync.hasValue) {
      bodyChild = const MemberShimmerList(key: ValueKey('home_loading'));
    } else if (membersAsync.hasError && !membersAsync.hasValue) {
      bodyChild = KeyedSubtree(
        key: const ValueKey('home_error'),
        child: _buildErrorState(
          friendlyErrorMessage(membersAsync.error!, tag: 'HomeScreen'),
        ),
      );
    } else {
      final allMembers = membersAsync.valueOrNull ?? const <Member>[];
      if (allMembers.isEmpty) {
        bodyChild = KeyedSubtree(
          key: const ValueKey('home_empty'),
          child: _buildEmptyState(),
        );
      } else {
        final searchFiltered = filteredAsync.valueOrNull ?? const <Member>[];
        final displayedMembers = _applyStatusFilter(searchFiltered);

        bodyChild = Column(
          key: const ValueKey('home_content'),
          children: [
            _buildOfflineBanner(),
            _buildHeader(allMembers, displayedMembers.length),
            _buildSearchFilter(),
            Expanded(
              child: ExpressiveRefreshIndicator(
                color: AppTheme.primary,
                backgroundColor: AppTheme.surfaceContainerHighest,
                onRefresh: _refreshMembers,
                child: displayedMembers.isEmpty
                    ? ListView(
                        children: [
                          SizedBox(
                            height: MediaQuery.of(context).size.height * 0.45,
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 48.w,
                                    color: AppTheme.mutedText,
                                  ),
                                  SizedBox(height: 12.h),
                                  Text(
                                    'No matching members',
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                  SizedBox(height: 14.h),
                                  OutlinedButton.icon(
                                    onPressed: _clearAllFilters,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.primary,
                                      side: BorderSide(
                                        color: AppTheme.primary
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
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: true,
                        padding: EdgeInsets.fromLTRB(
                          12.w,
                          12.w,
                          12.w,
                          80.h,
                        ),
                        itemCount: displayedMembers.length,
                        itemBuilder: (context, index) {
                          final member = displayedMembers[index];
                          return RepaintBoundary(
                            key: ValueKey(member.id),
                            child: Padding(
                              padding: EdgeInsets.only(bottom: 10.h),
                              child: OpenContainer(
                                transitionType:
                                    ContainerTransitionType.fadeThrough,
                                transitionDuration: AppMotion.duration(
                                  context,
                                  AppMotion.route,
                                ),
                                closedColor: AppTheme.surfaceContainer,
                                openColor: AppTheme.background,
                                middleColor: AppTheme.surfaceContainer,
                                closedElevation: 0.0,
                                closedShape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8.w),
                                ),
                                openElevation: 0.0,
                                openBuilder: (context, _) =>
                                    MemberDetailScreen(
                                  memberId: member.id,
                                ),
                                tappable: true,
                                closedBuilder: (context, openContainer) {
                                  return MemberCard(
                                    key: ValueKey('card-${member.id}'),
                                    member: member,
                                    plans: plans,
                                    onTap: openContainer,
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      }
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _buildAppBar(currentUser),
      body: AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.medium),
        child: bodyChild,
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(sb.User? user) {
    return AppBar(
      title: const Text('Lions Gyms'),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(1.h),
        child: Divider(
          height: 1.h,
          thickness: 1.h,
          color: Colors.white.withValues(alpha: 0.05),
        ),
      ),
      actions: [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 8.h),
          child: FilledButton.icon(
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              Navigator.push(
                context,
                SharedAxisPageRoute(
                  builder: (_) => const AddEditMemberScreen(),
                  transitionType: SharedAxisTransitionType.vertical,
                ),
              );
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
              padding: EdgeInsets.symmetric(horizontal: 12.w),
              minimumSize: Size(48.w, 36.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.w),
              ),
            ),
            icon: Icon(Icons.person_add_alt_1_rounded, size: 16.w),
            label: Text(
              'ADD',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11.sp,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert, size: 20.w),
          onSelected: (value) async {
            switch (value) {
              case 'profile':
                _showUserProfile(context, user);
                break;
              case 'import_csv':
                if (!mounted) return;
                await Navigator.push(
                  context,
                  SharedAxisPageRoute(
                    builder: (_) => const CsvImportScreen(),
                    transitionType: SharedAxisTransitionType.horizontal,
                  ),
                );
                break;
              case 'whatsapp_automation':
                if (!mounted) return;
                await Navigator.push(
                  context,
                  SharedAxisPageRoute(
                    builder: (_) => const WhatsAppAdminScreen(),
                    transitionType: SharedAxisTransitionType.horizontal,
                  ),
                );
                break;
              case 'manage_plans':
                if (!mounted) return;
                await Navigator.push(
                  context,
                  SharedAxisPageRoute(
                    builder: (_) => const ManagePlansScreen(),
                    transitionType: SharedAxisTransitionType.horizontal,
                  ),
                );
                break;
              case 'clear':
                _clearAllFilters();
                await Fluttertoast.showToast(
                  msg: 'Filters cleared',
                  backgroundColor: Colors.green,
                  toastLength: Toast.LENGTH_SHORT,
                );
                break;
              case 'clear_image_cache':
                PaintingBinding.instance.imageCache.clear();
                PaintingBinding.instance.imageCache.clearLiveImages();
                final cacheReloadOk = await _refreshMembers();
                if (!mounted) return;
                await Fluttertoast.showToast(
                  msg: cacheReloadOk
                      ? 'Image cache cleared & members reloaded'
                      : 'Image cache cleared, but failed to reload members',
                  backgroundColor: cacheReloadOk ? Colors.green : Colors.red,
                  toastLength: Toast.LENGTH_SHORT,
                );
                break;
              case 'reload':
                final reloadOk = await _refreshMembers();
                if (!mounted) return;
                await Fluttertoast.showToast(
                  msg: reloadOk
                      ? 'Members reloaded'
                      : 'Failed to reload members',
                  backgroundColor: reloadOk ? Colors.green : Colors.red,
                  toastLength: Toast.LENGTH_SHORT,
                );
                break;
              case 'signout':
                await _signOut(context);
                break;
            }
          },
          itemBuilder: (context) => _buildPopupMenuItems(user),
        ),
      ],
    );
  }

  List<PopupMenuEntry<String>> _buildPopupMenuItems(sb.User? user) {
    return [
      PopupMenuItem(
        value: 'profile',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Signed in as',
              style: TextStyle(fontSize: 11.sp, color: AppTheme.mutedText),
            ),
            SizedBox(height: 2.h),
            Text(
              user?.email ?? 'Unknown',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.sp),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'import_csv',
        child: Row(
          children: [
            Icon(Icons.cloud_upload_outlined, size: 18.w),
            SizedBox(width: 10.w),
            Text(
              'Import CSV / Google Sheet',
              style: TextStyle(fontSize: 13.sp),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'whatsapp_automation',
        child: Row(
          children: [
            WhatsAppIcon(size: 18.w, color: const Color(0xFF25D366)),
            SizedBox(width: 10.w),
            Text(
              'WhatsApp Automation',
              style: TextStyle(fontSize: 13.sp),
            ),
          ],
        ),
      ),
      PopupMenuItem(
        value: 'manage_plans',
        child: Row(
          children: [
            Icon(Icons.card_membership_outlined, size: 18.w),
            SizedBox(width: 10.w),
            Text(
              'Manage Plans',
              style: TextStyle(fontSize: 13.sp),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'reload',
        child: Row(
          children: [
            Icon(Icons.cloud_sync, size: 18.w),
            SizedBox(width: 10.w),
            Text('Reload Members', style: TextStyle(fontSize: 13.sp)),
          ],
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'clear',
        child: Row(
          children: [
            Icon(Icons.filter_alt_off, size: 18.w),
            SizedBox(width: 10.w),
            Text('Clear Filters', style: TextStyle(fontSize: 13.sp)),
          ],
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'clear_image_cache',
        child: Row(
          children: [
            Icon(Icons.image_not_supported_outlined, size: 18.w),
            SizedBox(width: 10.w),
            Text('Clear Image Cache', style: TextStyle(fontSize: 13.sp)),
          ],
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'signout',
        child: Row(
          children: [
            Icon(Icons.logout, size: 18.w),
            SizedBox(width: 10.w),
            Text('Sign Out', style: TextStyle(fontSize: 13.sp)),
          ],
        ),
      ),
    ];
  }

  Widget _buildHeader(List<Member> allMembers, int filteredCount) {
    final totalCount = allMembers.length;
    final activeCount =
        allMembers.where((m) => m.status == MemberStatus.active).length;
    final expiringCount =
        allMembers.where((m) => m.status == MemberStatus.expiringSoon).length;

    return Container(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 6.h),
      color: AppTheme.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildKpiFilterPill(
                  filter: _HomeStatusFilter.all,
                  label: 'All',
                  count: totalCount,
                  accentColor: AppTheme.primary,
                ),
                SizedBox(width: 8.w),
                _buildKpiFilterPill(
                  filter: _HomeStatusFilter.active,
                  label: 'Active',
                  count: activeCount,
                  accentColor: AppTheme.primary,
                ),
                SizedBox(width: 8.w),
                _buildKpiFilterPill(
                  filter: _HomeStatusFilter.expiring,
                  label: 'Expiring',
                  count: expiringCount,
                  accentColor: const Color(0xFFFFB74D),
                ),
              ],
            ),
          ),
          SizedBox(height: 10.h),
          Row(
            children: [
              _buildStatCard(
                'Total',
                totalCount.toString(),
                Icons.people_outline,
              ),
              SizedBox(width: 10.w),
              _buildStatCard(
                'Filtered',
                filteredCount.toString(),
                Icons.visibility_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKpiFilterPill({
    required _HomeStatusFilter filter,
    required String label,
    required int count,
    required Color accentColor,
  }) {
    final isSelected = _statusFilter == filter;
    return InkWell(
      onTap: () => setState(() => _statusFilter = filter),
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11.sp,
                fontWeight: FontWeight.bold,
                color: isSelected ? accentColor : AppTheme.onSurface,
              ),
            ),
            SizedBox(width: 6.w),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
              decoration: BoxDecoration(
                color: isSelected
                    ? accentColor.withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10.w),
              ),
              child: AnimatedSwitcher(
                duration: AppMotion.duration(context, AppMotion.fast),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Text(
                  '$count',
                  key: ValueKey('$label-$count'),
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10.sp,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? accentColor : AppTheme.mutedText,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(6.w),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.04),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16.w, color: AppTheme.mutedText),
            SizedBox(width: 6.w),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.sp,
                    color: AppTheme.mutedText,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineBanner() {
    return AnimatedSize(
      duration: AppMotion.duration(context, AppMotion.medium),
      curve: AppMotion.standardCurve,
      child: AnimatedOpacity(
        opacity: _isNetworkConnected ? 0.0 : 1.0,
        duration: AppMotion.duration(context, AppMotion.medium),
        child: _isNetworkConnected
            ? const SizedBox.shrink()
            : Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                color: AppTheme.error.withValues(alpha: 0.14),
                child: Row(
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 16.w,
                      color: AppTheme.error,
                    ),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Text(
                        'Offline mode — showing cached members',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _checkNetworkStatus,
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        padding: EdgeInsets.symmetric(horizontal: 10.w),
                        minimumSize: Size(48.w, 48.h),
                        tapTargetSize: MaterialTapTargetSize.padded,
                      ),
                      child: Text(
                        'RETRY',
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSearchFilter() {
    final currentQuery = ref.watch(homeSearchQueryProvider);

    return Container(
      color: AppTheme.background,
      padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, 12.h),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _searchController,
        builder: (context, searchValue, _) {
          final showClear =
              currentQuery.isNotEmpty || searchValue.text.isNotEmpty;
          return SearchBar(
            controller: _searchController,
            focusNode: _searchFocusNode,
            hintText: 'Search members...',
            hintStyle: WidgetStateProperty.all(
              TextStyle(color: AppTheme.mutedText, fontSize: 13.sp),
            ),
            textStyle: WidgetStateProperty.all(
              TextStyle(fontSize: 13.sp, color: Colors.white),
            ),
            leading: Icon(Icons.search, color: AppTheme.mutedText, size: 18.w),
            trailing: showClear
                ? [
                    IconButton(
                      icon: Icon(
                        Icons.clear,
                        size: 18.w,
                        color: AppTheme.mutedText,
                      ),
                      onPressed: () {
                        _debounceTimer?.cancel();
                        _searchController.clear();
                        ref.read(homeSearchQueryProvider.notifier).state = '';
                      },
                    ),
                  ]
                : null,
            elevation: WidgetStateProperty.all(0),
            backgroundColor:
                WidgetStateProperty.all(AppTheme.surfaceContainerLow),
            shape: WidgetStateProperty.all(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28.w),
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.04),
                  width: 1,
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
              _debounceTimer = Timer(const Duration(milliseconds: 300), () {
                if (mounted) {
                  ref.read(homeSearchQueryProvider.notifier).state = value;
                }
              });
            },
          );
        },
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(20.w),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 56.w, color: AppTheme.error),
            SizedBox(height: 20.h),
            Text(
              'Failed to Connect',
              style: TextStyle(
                fontSize: 18.sp,
                fontWeight: FontWeight.w600,
                color: Colors.white70,
              ),
            ),
            SizedBox(height: 10.h),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.sp, color: AppTheme.mutedText),
            ),
            SizedBox(height: 28.h),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
              ),
              icon: Icon(Icons.refresh, size: 16.w),
              label: Text('Retry Connection', style: TextStyle(fontSize: 13.sp)),
              onPressed: _refreshMembers,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.people_alt_rounded,
              size: 64.w,
              color: AppTheme.mutedText,
            ),
            SizedBox(height: 14.h),
            Text(
              'No members found',
              style: TextStyle(
                fontSize: 16.sp,
                color: AppTheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              'Add your first member or import your Google Sheet / CSV file to populate Supabase.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.sp, color: AppTheme.mutedText),
            ),
            SizedBox(height: 20.h),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                minimumSize: Size(48.w, 48.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.w),
                ),
                elevation: 0,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  SharedAxisPageRoute(
                    builder: (context) => const AddEditMemberScreen(),
                    transitionType: SharedAxisTransitionType.vertical,
                  ),
                );
              },
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(
                'Add Member',
                style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600),
              ),
            ),
            SizedBox(height: 12.h),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primary,
                side: BorderSide(
                  color: AppTheme.primary.withValues(alpha: 0.4),
                ),
                padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                minimumSize: Size(48.w, 48.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.w),
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  SharedAxisPageRoute(
                    builder: (context) => const CsvImportScreen(),
                    transitionType: SharedAxisTransitionType.horizontal,
                  ),
                );
              },
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(
                'Import Google Sheet / CSV Data',
                style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showUserProfile(BuildContext context, sb.User? user) {
    showModal<void>(
      context: context,
      configuration: const FadeScaleTransitionConfiguration(),
      builder: (dialogContext) => AlertDialog(
        title: Text('User Profile', style: TextStyle(fontSize: 16.sp)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Email: ${user?.email ?? "Unknown"}',
              style: TextStyle(fontSize: 13.sp),
            ),
            SizedBox(height: 6.h),
            Text(
              'UID: ${user?.id ?? ""}',
              style: TextStyle(fontSize: 11.sp, color: AppTheme.mutedText),
            ),
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.all(10.w),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6.w),
                border: Border.all(
                  color: AppTheme.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    color: AppTheme.primary,
                    size: 18.w,
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Text(
                      'Connected to Supabase',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: AppTheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final confirm = await showModal<bool>(
      context: context,
      configuration: const FadeScaleTransitionConfiguration(),
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: AppTheme.background,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).signOut();
    } catch (e) {
      if (!mounted) return;
      await Fluttertoast.showToast(
        msg: friendlyErrorMessage(e, tag: 'SignOut'),
        backgroundColor: Colors.red,
        toastLength: Toast.LENGTH_SHORT,
      );
    }
  }
}
