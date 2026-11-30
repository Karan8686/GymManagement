import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../core/config/app_theme.dart';
import 'expired_analytics_screen.dart';
import 'home_screen.dart';
import 'inactive_members_screen.dart';

/// Main 3-tab navigation shell for Home, Expired, and Inactive members.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  late final PageController _pageController;

  static const List<Widget> _pages = <Widget>[
    HomeScreen(key: ValueKey<int>(0)),
    ExpiredAnalyticsScreen(key: ValueKey<int>(1)),
    InactiveMembersScreen(key: ValueKey<int>(2)),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: PageView.custom(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        childrenDelegate: SliverChildBuilderDelegate(
          (context, index) => _pages[index],
          childCount: _pages.length,
          findChildIndexCallback: (Key key) {
            if (key is ValueKey<int>) {
              return key.value;
            }
            return null;
          },
        ),
        physics: const BouncingScrollPhysics(),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 8.h),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24.w),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.05),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24.w),
            child: NavigationBar(
              selectedIndex: _selectedIndex,
              height: 65.h,
              elevation: 0,
              backgroundColor: Colors.transparent,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (index) {
                setState(() {
                  _selectedIndex = index;
                });
                _pageController.animateToPage(
                  index,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.ease,
                );
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.warning_amber_outlined),
                  selectedIcon: Icon(Icons.warning_amber),
                  label: 'Expired',
                  tooltip: '',
                ),
                NavigationDestination(
                  icon: Icon(Icons.block_outlined),
                  selectedIcon: Icon(Icons.block),
                  label: 'Inactive',
                  tooltip: '',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
