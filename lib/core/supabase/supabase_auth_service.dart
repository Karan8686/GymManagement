import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/env.dart';

class SupabaseAuthService {
  static const String oauthRedirectUrl = Env.oauthRedirectUrl;

  final SupabaseClient _client = Supabase.instance.client;

  /// Sign in using Google Web OAuth via Supabase Auth (no Android SHA-1 required).
  Future<bool> signInWithGoogle() async {
    try {
      return await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : oauthRedirectUrl,
      );
    } on AuthException catch (e) {
      throw Exception('Supabase Auth Error: ${e.message}');
    } catch (e) {
      throw Exception('Google sign-in failed: $e');
    }
  }

  User? get currentUser => _client.auth.currentUser;

  bool get isAuthenticated => _client.auth.currentSession != null;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } on AuthException catch (e) {
      throw Exception('Supabase Sign-Out Error: ${e.message}');
    } catch (e) {
      throw Exception('Sign-out failed: $e');
    }
  }
}
