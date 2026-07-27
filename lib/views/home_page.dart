import 'member_widget.dart';
import 'package:flutter/material.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as legacy_provider;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:shimmer/shimmer.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:animations/animations.dart';
import '../viewmodels/member_viewmodel.dart';
import '../views/member_detail_page.dart';
import '../views/add_edit_member_page.dart';
import '../services/firebase_service.dart';
import '../services/network_service.dart';
import 'dart:async';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../views/login_page.dart';
import 'csv_import_page.dart';
import 'no_network_screen.dart';
import '../models/member.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with AutomaticKeepAliveClientMixin {
  final FirebaseService firebaseService = FirebaseService();
  final NetworkService networkService = NetworkService();

  bool _isNetworkConnected = true;
  bool _isInitializing = true;
  String? _initializationError;
  late TextEditingController _searchController;
  late FocusNode _searchFocusNode;
  Timer? _debounceTimer;
  StreamSubscription<bool>? _networkSubscription;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _checkNetworkStatus();
    _listenToNetworkChanges();
    // Defer init to after the first frame to prevent
    // "setState() called during build" from notifyListeners()
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeApp();
    });
  }

  // ✅ FIXED: Only initialize ViewModel — NO direct Sheets access
  Future<void> _initializeApp() async {
    setState(() {
      _isInitializing = true;
      _initializationError = null;
    });

    try {
      // ✅ ONLY this line — ViewModel handles Sheets init
      await context.read<MemberViewModel>().initialize();

      if (mounted) {
        setState(() {
          _isInitializing = false;
        });

        Fluttertoast.showToast(
          msg: 'Database connected successfully',
          backgroundColor: Colors.green,
          toastLength: Toast.LENGTH_SHORT,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _initializationError = e.toString();
        });

        Fluttertoast.showToast(
          msg: 'Failed to connect to database: $e',
          backgroundColor: Colors.red,
          toastLength: Toast.LENGTH_LONG,
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _debounceTimer?.cancel();
    _networkSubscription?.cancel();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  void _checkNetworkStatus() async {
    final isConnected = await networkService.checkConnection();
    if (mounted) {
      setState(() => _isNetworkConnected = isConnected);
    }
  }

  void _listenToNetworkChanges() {
    _networkSubscription = networkService.connectionStatus.listen((isConnected) {
      if (mounted) setState(() => _isNetworkConnected = isConnected);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (!_isNetworkConnected) {
      return NoNetworkScreen(onRetry: _checkNetworkStatus);
    }

    if (_isInitializing) {
      return Scaffold(
        backgroundColor: const Color(0xFF0A0A0A),
        body: _buildShimmerLoading(),
      );
    }

    if (_initializationError != null) {
      return Scaffold(
        backgroundColor: const Color(0xFF0A0A0A),
        appBar: AppBar(
          title: Text(
            'Lions Gyms',
            style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF0A0A0A),
          foregroundColor: const Color(0xFFC3F400),
          elevation: 0,
        ),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(20.w),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 56.w, color: Colors.red[400]),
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
                  _initializationError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.sp, color: const Color(0xFF8E9379)),
                ),
                SizedBox(height: 28.h),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC3F400),
                    foregroundColor: const Color(0xFF161E00),
                    padding: EdgeInsets.symmetric(
                      horizontal: 20.w,
                      vertical: 10.h,
                    ),
                  ),
                  icon: Icon(Icons.refresh, size: 16.w),
                  label: Text(
                    'Retry Connection',
                    style: TextStyle(fontSize: 13.sp),
                  ),
                  onPressed: _initializeApp,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        title: const Text('Lions Gyms'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1.h),
          child: Divider(height: 1.h, thickness: 1.h, color: Colors.white.withOpacity(0.05)),
        ),
        actions: [
          OpenContainer(
            transitionType: ContainerTransitionType.fade,
            openBuilder: (context, _) => const AddEditMemberPage(),
            closedElevation: 0,
            closedColor: Colors.transparent,
            closedBuilder: (context, openContainer) {
              return IconButton(
                icon: Icon(Icons.person_add_alt_1_outlined, size: 20.w, color: const Color(0xFFC3F400)),
                onPressed: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  openContainer();
                },
              );
            },
          ),
          legacy_provider.Consumer<MemberViewModel>(
            builder: (context, viewModel, child) {
              final sbUser = sb.Supabase.instance.client.auth.currentUser;
              return PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, size: 20.w),
                onSelected: (value) async {
                  switch (value) {
                    case 'profile':
                      _showUserProfile(context, sbUser);
                      break;
                    case 'clear':
                      viewModel.clearFilters();
                      Fluttertoast.showToast(
                        msg: 'Filters cleared',
                        backgroundColor: Colors.green,
                        toastLength: Toast.LENGTH_SHORT,
                      );
                      break;
                    case 'clear_image_cache':
                      await DefaultCacheManager().emptyCache();
                      imageCache.clear();
                      await viewModel.reloadMembers();
                      Fluttertoast.showToast(
                        msg: 'Image cache cleared & members reloaded',
                        backgroundColor: Colors.green,
                        toastLength: Toast.LENGTH_SHORT,
                      );
                      break;
                    case 'signout':
                      await _signOut(context);
                      break;
                    case 'reload_sheets':
                      await _handleReloadFromSheets(viewModel);
                      break;
                  }
                },
                itemBuilder: (context) =>
                    _buildPopupMenuItems(context, sbUser, viewModel),
              );
            },
          ),
        ],
      ),
      body:
          legacy_provider.Selector<
            MemberViewModel,
            ({String? error, bool hasData, List<Member> filteredMembers})
          >(
            selector: (_, viewModel) => (
              error: viewModel.error,
              hasData: viewModel.hasData,
              filteredMembers: viewModel.filteredMembers,
            ),
            builder: (context, data, child) {
              // Show offline screen if no network
              if (!_isNetworkConnected) {
                return const NoNetworkScreen();
              }

              if (!data.hasData) {
                return _buildEmptyState();
              }

              // Get viewModel and paginated data
              final viewModel = context.watch<MemberViewModel>();
              final sortedMembers = viewModel.sortedMembers;
              final displayedMembers = viewModel.displayedHomeMembers;

              return Column(
                children: [
                  _buildHeader(
                    context,
                    viewModel.members.length,
                    sortedMembers.length,
                  ),
                  _buildFilters(context),
                  Expanded(
                    child: ExpressiveRefreshIndicator(
                      color: Theme.of(context).colorScheme.primary,
                      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, // fallback compatibility
                      onRefresh: () async {
                        final viewModel = context.read<MemberViewModel>();
                        await viewModel.reloadMembers();
                      },
                      child: ListView.builder(
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: true,
                        cacheExtent: 1000.0,
                        padding: EdgeInsets.fromLTRB(12.w, 12.w, 12.w, 80.h),
                        itemCount:
                            displayedMembers.length +
                            (viewModel.hasMoreHomeMembers ? 1 : 0),
                        itemBuilder: (context, index) {
                          // Load more when reaching near end
                          if (index == displayedMembers.length) {
                            if (viewModel.hasMoreHomeMembers) {
                              // Trigger load on next frame
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                context
                                    .read<MemberViewModel>()
                                    .loadNextHomePage();
                              });
                              return Padding(
                                padding: EdgeInsets.all(16.w),
                                child: Center(
                                  child: RefreshProgressIndicator(
                                    backgroundColor: const Color(0xFF131313),
                                    color: const Color(0xFFC3F400),
                                  ),
                                ),
                              );
                            }
                            return const SizedBox.shrink();
                          }

                          final student = displayedMembers[index];
                          return RepaintBoundary(
                            child: Padding(
                              padding: EdgeInsets.only(bottom: 10.h),
                              child: OpenContainer(
                                transitionType: ContainerTransitionType.fadeThrough,
                                closedColor: const Color(0xFF1A1A1A),
                                closedElevation: 0.0,
                                closedShape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8.w),
                                  side: BorderSide(color: Colors.white.withOpacity(0.08), width: 1),
                                ),
                                openElevation: 0.0,
                                openBuilder: (context, _) => MemberDetailPage(
                                  studentId: student.id,
                                ),
                                tappable: true,
                                closedBuilder: (context, openContainer) {
                                  return MemberCardWidget(
                                    key: ValueKey(student.id),
                                    student: student,
                                    onViewDetails: openContainer,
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
            },
          ),

    );
  }

  // --- Rest of UI helpers unchanged ---
  // (Shimmer, header, filters, dialogs, etc. — kept for completeness)

  Widget _buildShimmerLoading() {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(12.w),
          color: Colors.white,
          child: Column(
            children: [
              _buildShimmerBox(height: 18.h, width: 180.w),
              SizedBox(height: 14.h),
              Row(
                children: [
                  Expanded(child: _buildShimmerBox(height: 50.h)),
                  SizedBox(width: 10.w),
                  Expanded(child: _buildShimmerBox(height: 50.h)),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: 6.h),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
          color: Colors.white,
          child: _buildShimmerBox(height: 40.h),
        ),
        SizedBox(height: 12.h),
        Expanded(child: _buildShimmerList()),
      ],
    );
  }

  Widget _buildShimmerList() {
    return ListView.builder(
      padding: EdgeInsets.all(12.w),
      itemCount: 5,
      itemBuilder: (context, index) => _buildShimmerCard(),
    );
  }

  Widget _buildShimmerCard() {
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Padding(
        padding: EdgeInsets.all(12.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildShimmerCircle(36.w),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildShimmerBox(height: 14.h, width: 120.w),
                      SizedBox(height: 6.h),
                      _buildShimmerBox(height: 12.h, width: 80.w),
                    ],
                  ),
                ),
                _buildShimmerBox(height: 16.h, width: 16.w),
                SizedBox(width: 6.w),
                _buildShimmerBox(height: 16.h, width: 16.w),
              ],
            ),
            SizedBox(height: 10.h),
            Divider(color: Colors.grey[300], height: 1.h),
            SizedBox(height: 10.h),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildShimmerBox(height: 10.h, width: 50.w),
                      SizedBox(height: 3.h),
                      _buildShimmerBox(height: 12.h, width: 60.w),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildShimmerBox(height: 10.h, width: 50.w),
                      SizedBox(height: 3.h),
                      _buildShimmerBox(height: 12.h, width: 60.w),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmerBox({required double height, double? width}) {
    return Shimmer.fromColors(
      baseColor: Colors.grey[300]!,
      highlightColor: Colors.grey[100]!,
      child: Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(3.w),
        ),
      ),
    );
  }

  Widget _buildShimmerCircle(double size) {
    return Shimmer.fromColors(
      baseColor: Colors.grey[300]!,
      highlightColor: Colors.grey[100]!,
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  List<PopupMenuEntry<String>> _buildPopupMenuItems(
    BuildContext context,
    sb.User? user,
    MemberViewModel viewModel,
  ) {
    return [
      PopupMenuItem(
        enabled: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Signed in as',
              style: TextStyle(fontSize: 11.sp, color: Colors.grey[600]),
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
        value: 'reload_sheets',
        child: Row(
          children: [
            Icon(Icons.cloud_sync, size: 18.w),
            SizedBox(width: 10.w),
            Text(
              'Reload Data',
              style: TextStyle(fontSize: 13.sp),
            ),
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

  Widget _buildHeader(BuildContext context, int totalCount, int filteredCount) {
    return Container(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 6.h),
      color: const Color(0xFF0A0A0A),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_done, size: 16.w, color: Colors.green),
              SizedBox(width: 6.w),
              Expanded(
                child: Text(
                  'Database Connected',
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
          color: const Color(0xFF131313),
          borderRadius: BorderRadius.circular(6.w),
          border: Border.all(color: Colors.white.withOpacity(0.04), width: 1),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16.w, color: const Color(0xFF8E9379)),
            SizedBox(width: 6.w),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 10.sp, color: const Color(0xFF8E9379)),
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

  Widget _buildFilters(BuildContext context) {
    return Container(
      color: const Color(0xFF0A0A0A),
      padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, 12.h),
      child: SearchBar(
        controller: _searchController,
        focusNode: _searchFocusNode,
        hintText: 'Search members...',
        hintStyle: WidgetStateProperty.all(
          TextStyle(color: const Color(0xFF8E9379), fontSize: 13.sp),
        ),
        textStyle: WidgetStateProperty.all(
          TextStyle(fontSize: 13.sp, color: Colors.white),
        ),
        leading: Icon(Icons.search, color: const Color(0xFF8E9379), size: 18.w),
        trailing: _searchController.text.isNotEmpty
            ? [
                IconButton(
                  icon: Icon(Icons.clear, size: 18.w, color: const Color(0xFF8E9379)),
                  onPressed: () {
                    _searchController.clear();
                    final vm = context.read<MemberViewModel>();
                    vm.setSearchQuery('');
                  },
                )
              ]
            : null,
        elevation: WidgetStateProperty.all(0),
        backgroundColor: WidgetStateProperty.all(const Color(0xFF131313)),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28.w),
            side: BorderSide(color: Colors.white.withOpacity(0.04), width: 1),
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
              final vm = context.read<MemberViewModel>();
              vm.setSearchQuery(value);
            }
          });
        },
      ),
    );
  }

  Future<void> _handleReloadFromSheets(MemberViewModel viewModel) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            Center(child: CircularProgressIndicator(strokeWidth: 2.w)),
      );

      await viewModel
          .initialize(); // Re-initialize (bypasses _isInitialized guard if needed)

      if (mounted) Navigator.pop(context);

      Fluttertoast.showToast(
        msg: 'Data Reloaded Successfully',
        backgroundColor: Colors.green,
        fontSize: 13.sp,
        toastLength: Toast.LENGTH_SHORT,
      );
    } catch (e) {
      if (mounted) Navigator.pop(context);
      Fluttertoast.showToast(
        msg: 'Reload failed: $e',
        backgroundColor: Colors.red,
      );
    }
  }

  void _showUserProfile(BuildContext context, sb.User? user) {
    showDialog(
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
              style: TextStyle(fontSize: 11.sp, color: Colors.grey[600]),
            ),
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.all(10.w),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(6.w),
                border: Border.all(color: Colors.green[200]!),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    color: Colors.green[700],
                    size: 18.w,
                  ),
                  SizedBox(width: 6.w),
                  Expanded(
                    child: Text(
                      'Connected to Database',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: Colors.green[900],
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
            child: Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Sign Out'),
        content: Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.black87,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await firebaseService.signOut();
      await sb.Supabase.instance.client.auth.signOut();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      }
    }
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_alt_rounded, size: 64.w, color: Colors.grey[400]),
            SizedBox(height: 14.h),
            Text(
              'No members found',
              style: TextStyle(
                fontSize: 16.sp,
                color: Colors.grey[700],
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              'Add your first member or import CSV data to populate database.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.sp, color: Colors.grey[600]),
            ),
            SizedBox(height: 20.h),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.w),
                ),
                elevation: 2,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const CsvImportPage()),
                );
              },
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(
                'Import CSV Data',
                style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
