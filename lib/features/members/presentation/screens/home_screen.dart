import 'dart:async';
import 'package:animations/animations.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../../../core/config/app_theme.dart';
import '../../../../services/network_service.dart';
import '../../../auth/presentation/auth_providers.dart';
import '../../../auth/presentation/screens/no_network_screen.dart';
import '../../../import/presentation/screens/csv_import_screen.dart';
import '../../domain/member.dart';
import '../providers/member_providers.dart';
import '../widgets/member_card.dart';
import '../widgets/member_shimmer_list.dart';
import 'add_edit_member_screen.dart';
import 'member_detail_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with AutomaticKeepAliveClientMixin {
  final NetworkService _networkService = NetworkService();
  StreamSubscription<bool>? _networkSubscription;
  bool _isNetworkConnected = true;

  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _checkNetworkStatus();
    _networkSubscription = _networkService.connectionStatus.listen((connected) {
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
    final isConnected = await _networkService.checkConnection();
    if (mounted) {
      setState(() => _isNetworkConnected = isConnected);
    }
  }

  Future<void> _refreshMembers() async {
    await ref.read(memberListProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (!_isNetworkConnected) {
      return NoNetworkScreen(onRetry: _checkNetworkStatus);
    }

    final membersAsync = ref.watch(memberListProvider);
    final filteredAsync = ref.watch(filteredHomeMembersProvider);
    final currentUser = ref.watch(currentUserProvider);

    if (membersAsync.isLoading && !membersAsync.hasValue) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: _buildAppBar(currentUser),
        body: const MemberShimmerList(),
      );
    }

    if (membersAsync.hasError && !membersAsync.hasValue) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: _buildAppBar(currentUser),
        body: _buildErrorState(membersAsync.error.toString()),
      );
    }

    final allMembers = membersAsync.valueOrNull ?? const <Member>[];
    final filteredMembers = filteredAsync.valueOrNull ?? const <Member>[];

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _buildAppBar(currentUser),
      body: allMembers.isEmpty
          ? _buildEmptyState()
          : Column(
              children: [
                _buildHeader(allMembers.length, filteredMembers.length),
                _buildSearchFilter(),
                Expanded(
                  child: ExpressiveRefreshIndicator(
                    color: AppTheme.primary,
                    backgroundColor: AppTheme.surfaceContainerHighest,
                    onRefresh: _refreshMembers,
                    child: filteredMembers.isEmpty
                        ? ListView(
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.of(context).size.height * 0.45,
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
                            itemCount: filteredMembers.length,
                            itemBuilder: (context, index) {
                              final member = filteredMembers[index];
                              return RepaintBoundary(
                                child: Padding(
                                  padding: EdgeInsets.only(bottom: 10.h),
                                  child: OpenContainer(
                                    transitionType:
                                        ContainerTransitionType.fadeThrough,
                                    closedColor: AppTheme.surfaceContainer,
                                    closedElevation: 0.0,
                                    closedShape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8.w),
                                      side: BorderSide(
                                        color:
                                            Colors.white.withValues(alpha: 0.08),
                                        width: 1,
                                      ),
                                    ),
                                    openElevation: 0.0,
                                    openBuilder: (context, _) =>
                                        MemberDetailScreen(
                                      memberId: member.id,
                                    ),
                                    tappable: true,
                                    closedBuilder: (context, openContainer) {
                                      return MemberCard(
                                        key: ValueKey(member.id),
                                        member: member,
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
        OpenContainer(
          transitionType: ContainerTransitionType.fade,
          openBuilder: (context, _) => const AddEditMemberScreen(),
          closedElevation: 0,
          closedColor: Colors.transparent,
          closedBuilder: (context, openContainer) {
            return IconButton(
              icon: Icon(
                Icons.person_add_alt_1_outlined,
                size: 20.w,
                color: AppTheme.primary,
              ),
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                openContainer();
              },
            );
          },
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
                  MaterialPageRoute(
                    builder: (_) => const CsvImportScreen(),
                  ),
                );
                break;
              case 'clear':
                _searchController.clear();
                ref.read(memberSearchQueryProvider.notifier).state = '';
                Fluttertoast.showToast(
                  msg: 'Filters cleared',
                  backgroundColor: Colors.green,
                  toastLength: Toast.LENGTH_SHORT,
                );
                break;
              case 'clear_image_cache':
                PaintingBinding.instance.imageCache.clear();
                PaintingBinding.instance.imageCache.clearLiveImages();
                await _refreshMembers();
                Fluttertoast.showToast(
                  msg: 'Image cache cleared & members reloaded',
                  backgroundColor: Colors.green,
                  toastLength: Toast.LENGTH_SHORT,
                );
                break;
              case 'reload':
                await _refreshMembers();
                Fluttertoast.showToast(
                  msg: 'Members reloaded',
                  backgroundColor: Colors.green,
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

  Widget _buildHeader(int totalCount, int filteredCount) {
    return Container(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 6.h),
      color: AppTheme.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_done, size: 16.w, color: Colors.green),
              SizedBox(width: 6.w),
              Expanded(
                child: Text(
                  'Supabase Connected',
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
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

  Widget _buildSearchFilter() {
    final currentQuery = ref.watch(memberSearchQueryProvider);

    return Container(
      color: AppTheme.background,
      padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, 12.h),
      child: SearchBar(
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
        trailing: currentQuery.isNotEmpty || _searchController.text.isNotEmpty
            ? [
                IconButton(
                  icon: Icon(
                    Icons.clear,
                    size: 18.w,
                    color: AppTheme.mutedText,
                  ),
                  onPressed: () {
                    _searchController.clear();
                    ref.read(memberSearchQueryProvider.notifier).state = '';
                  },
                ),
              ]
            : null,
        elevation: WidgetStateProperty.all(0),
        backgroundColor: WidgetStateProperty.all(AppTheme.surfaceContainerLow),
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
              ref.read(memberSearchQueryProvider.notifier).state = value;
            }
          });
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.w),
                ),
                elevation: 0,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const CsvImportScreen(),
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
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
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
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: AppTheme.background,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }
}
