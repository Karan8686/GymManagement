import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/supabase/supabase_auth_service.dart';

/// Provider for [SupabaseAuthService].
final supabaseAuthServiceProvider = Provider<SupabaseAuthService>((ref) {
  return SupabaseAuthService();
});

/// Stream of Supabase [AuthState] changes.
final authStateChangesProvider = StreamProvider<AuthState>((ref) {
  final authService = ref.watch(supabaseAuthServiceProvider);
  return authService.authStateChanges;
});

/// Currently signed-in Supabase [User], reactively updated on auth changes.
final currentUserProvider = Provider<User?>((ref) {
  ref.watch(authStateChangesProvider);
  return ref.watch(supabaseAuthServiceProvider).currentUser;
});

/// Whether a valid Supabase session is currently active.
final isAuthenticatedProvider = Provider<bool>((ref) {
  ref.watch(authStateChangesProvider);
  return ref.watch(supabaseAuthServiceProvider).isAuthenticated;
});

/// Notifier handling Google sign-in and sign-out actions.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, void>(AuthController.new);

class AuthController extends AsyncNotifier<void> {
  SupabaseAuthService get _authService => ref.read(supabaseAuthServiceProvider);

  @override
  Future<void> build() async {}

  Future<bool> signInWithGoogle() async {
    state = const AsyncValue.loading();
    final nextState = await AsyncValue.guard(() async {
      final launched = await _authService.signInWithGoogle();
      if (!launched) {
        throw Exception('Could not launch Google sign-in');
      }
    });
    state = nextState;
    return !nextState.hasError;
  }

  Future<void> signOut() async {
    state = const AsyncValue.loading();
    final nextState = await AsyncValue.guard(() async {
      await _authService.signOut();
    });
    if (nextState.hasError) {
      state = const AsyncValue.data(null);
      Error.throwWithStackTrace(nextState.error!, nextState.stackTrace!);
    }
    state = nextState;
  }
}
