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
    if (authChanges.hasError) {
      currentChild = Scaffold(
        key: const ValueKey<String>('auth_error'),
        backgroundColor: context.appColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  color: context.appColors.error,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  'Authentication check failed',
                  style: TextStyle(
                    color: context.appColors.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => ref.invalidate(authStateChangesProvider),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.appColors.primary,
                    foregroundColor: context.appColors.onPrimary,
                  ),
                  child: const Text('RETRY'),
                ),
              ],
            ),
          ),
        ),
      );
    } else if (isAuthenticated) {
      currentChild = const MainShell(key: ValueKey<String>('main_shell'));
    } else if (authChanges.isLoading) {
      currentChild = Scaffold(
        key: const ValueKey<String>('auth_loading'),
        backgroundColor: context.appColors.background,
        body: const Center(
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
          fillColor: context.appColors.background,
          child: child,
        );
      },
      child: currentChild,
    );
  }
}
