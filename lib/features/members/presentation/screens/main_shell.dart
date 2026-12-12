import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../core/config/app_motion.dart';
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

class _MainShellState extends State<MainShell>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;
  late final PageController _pageController;
  late final AnimationController _jumpFadeController;
  late final Animation<double> _jumpFadeAnimation;

  static const List<Widget> _pages = <Widget>[
    HomeScreen(key: ValueKey<int>(0)),
    ExpiredAnalyticsScreen(key: ValueKey<int>(1)),
    InactiveMembersScreen(key: ValueKey<int>(2)),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedIndex);
    _jumpFadeController = AnimationController(
      vsync: this,
      duration: AppMotion.fast,
      value: 1.0,
    );
    _jumpFadeAnimation = CurvedAnimation(
      parent: _jumpFadeController,
      curve: AppMotion.standardCurve,
    );
  }

  @override
  void dispose() {
    _jumpFadeController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onDestinationSelected(int index) {
    HapticFeedback.selectionClick();
    if (index == _selectedIndex) {
      return;
    }

    final isNonAdjacent = (index - _selectedIndex).abs() > 1;
    setState(() {
      _selectedIndex = index;
    });

    if (isNonAdjacent) {
      _pageController.jumpToPage(index);
      final fadeDuration = AppMotion.duration(context, AppMotion.fast);
      if (fadeDuration == Duration.zero) {
        _jumpFadeController.value = 1.0;
      } else {
        _jumpFadeController.duration = fadeDuration;
        _jumpFadeController.forward(from: 0.0);
      }
    } else {
      final routeDuration = AppMotion.duration(context, AppMotion.route);
      if (routeDuration == Duration.zero) {
        _pageController.jumpToPage(index);
      } else {
        _pageController.animateToPage(
          index,
          duration: routeDuration,
          curve: AppMotion.standardCurve,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: FadeTransition(
        opacity: _jumpFadeAnimation,
        child: PageView.custom(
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
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 8.h),
          decoration: BoxDecoration(
            color: context.appColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24.w),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
              color: context.appColors.subtleBorder,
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
              onDestinationSelected: _onDestinationSelected,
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
