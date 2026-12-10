import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../members/presentation/screens/main_shell.dart';
import '../auth_providers.dart';
import 'login_screen.dart';

/// Root authentication gate routing between [MainShell] and [LoginScreen].
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authChanges = ref.watch(authStateChangesProvider);
    final isAuthenticated = ref.watch(isAuthenticatedProvider);

    final Widget currentChild;
    if (isAuthenticated) {
      currentChild = const MainShell(key: ValueKey<String>('main_shell'));
    } else if (authChanges.isLoading) {
      currentChild = const Scaffold(
        key: ValueKey<String>('auth_loading'),
        backgroundColor: AppTheme.background,
        body: Center(
          child: ExpressiveLoader(),
        ),
      );
    } else {
      currentChild = const LoginScreen(key: ValueKey<String>('login_screen'));
    }

    return PageTransitionSwitcher(
      duration: AppMotion.duration(context, AppMotion.route),
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
        return FadeThroughTransition(
          animation: primaryAnimation,
          secondaryAnimation: secondaryAnimation,
          fillColor: AppTheme.background,
          child: child,
        );
      },
      child: currentChild,
    );
  }
}
