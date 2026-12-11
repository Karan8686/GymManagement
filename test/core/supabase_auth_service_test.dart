import 'dart:async';
import 'dart:io';

import 'package:classes/core/supabase/supabase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeGoTrueClient extends Fake implements GoTrueClient {
  Object? signInError;
  Object? signOutError;

  @override
  Future<OAuthResponse> getOAuthSignInUrl({
    required OAuthProvider provider,
    String? redirectTo,
    String? scopes,
    Map<String, String>? queryParams,
  }) async {
    if (signInError != null) throw signInError!;
    return OAuthResponse(provider: provider, url: 'https://example.com/oauth');
  }

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    if (signOutError != null) throw signOutError!;
  }
}

class _FakeAuthSupabaseClient extends Fake implements SupabaseClient {
  final _FakeGoTrueClient fakeAuth;
  _FakeAuthSupabaseClient(this.fakeAuth);

  @override
  GoTrueClient get auth => fakeAuth;
}

void main() {
  group('SupabaseAuthService exception preservation', () {
    test('signInWithGoogle preserves AuthException, SocketException, TimeoutException, and StateError',
        () async {
      final fakeAuth = _FakeGoTrueClient();
      final service = SupabaseAuthService(_FakeAuthSupabaseClient(fakeAuth));

      fakeAuth.signInError = const AuthException('Invalid OAuth');
      await expectLater(
        service.signInWithGoogle(),
        throwsA(isA<AuthException>()),
      );

      fakeAuth.signInError = const SocketException('Offline');
      await expectLater(
        service.signInWithGoogle(),
        throwsA(isA<SocketException>()),
      );

      fakeAuth.signInError = TimeoutException('Timed out');
      await expectLater(
        service.signInWithGoogle(),
        throwsA(isA<TimeoutException>()),
      );

      fakeAuth.signInError = StateError('Unexpected');
      await expectLater(
        service.signInWithGoogle(),
        throwsA(isA<StateError>()),
      );
    });

    test('signOut preserves AuthException, SocketException, TimeoutException, and StateError',
        () async {
      final fakeAuth = _FakeGoTrueClient();
      final service = SupabaseAuthService(_FakeAuthSupabaseClient(fakeAuth));

      fakeAuth.signOutError = const AuthException('Session expired');
      await expectLater(
        service.signOut(),
        throwsA(isA<AuthException>()),
      );

      fakeAuth.signOutError = const SocketException('Offline');
      await expectLater(
        service.signOut(),
        throwsA(isA<SocketException>()),
      );

      fakeAuth.signOutError = TimeoutException('Timed out');
      await expectLater(
        service.signOut(),
        throwsA(isA<TimeoutException>()),
      );

      fakeAuth.signOutError = StateError('Unexpected');
      await expectLater(
        service.signOut(),
        throwsA(isA<StateError>()),
      );
    });
  });
}
