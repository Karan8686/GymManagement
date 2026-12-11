import 'dart:async';

import 'package:classes/core/supabase/supabase_auth_service.dart';
import 'package:classes/features/auth/presentation/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeSupabaseAuthService extends Fake implements SupabaseAuthService {
  bool signInResult = true;
  Object? signInError;
  Object? signOutError;
  bool signOutCalled = false;

  @override
  bool get isAuthenticated => false;

  @override
  User? get currentUser => null;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<bool> signInWithGoogle() async {
    if (signInError != null) throw signInError!;
    return signInResult;
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    if (signOutError != null) throw signOutError!;
  }
}

void main() {
  group('AuthController', () {
    late _FakeSupabaseAuthService fakeAuth;
    late ProviderContainer container;

    setUp(() {
      fakeAuth = _FakeSupabaseAuthService();
      container = ProviderContainer(
        overrides: [
          supabaseAuthServiceProvider.overrideWithValue(fakeAuth),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('signInWithGoogle returns true when OAuth launch succeeds', () async {
      fakeAuth.signInResult = true;

      final ok =
          await container.read(authControllerProvider.notifier).signInWithGoogle();

      expect(ok, isTrue);
      expect(container.read(authControllerProvider).hasError, isFalse);
    });

    test('signInWithGoogle returns false and sets AsyncError when OAuth returns false',
        () async {
      fakeAuth.signInResult = false;

      final ok =
          await container.read(authControllerProvider.notifier).signInWithGoogle();

      expect(ok, isFalse);
      expect(container.read(authControllerProvider).hasError, isTrue);
    });

    test('signInWithGoogle returns false and sets AsyncError on exception',
        () async {
      fakeAuth.signInError = Exception('Network error');

      final ok =
          await container.read(authControllerProvider.notifier).signInWithGoogle();

      expect(ok, isFalse);
      expect(container.read(authControllerProvider).hasError, isTrue);
    });

    test('signOut delegates to auth service and rethrows errors without leaving stale AsyncError',
        () async {
      await container.read(authControllerProvider.notifier).signOut();
      expect(fakeAuth.signOutCalled, isTrue);
      expect(container.read(authControllerProvider).hasError, isFalse);

      fakeAuth.signOutError = Exception('Sign out failed');
      await expectLater(
        container.read(authControllerProvider.notifier).signOut(),
        throwsA(isA<Exception>()),
      );
      expect(container.read(authControllerProvider).hasError, isFalse);
    });
  });
}
