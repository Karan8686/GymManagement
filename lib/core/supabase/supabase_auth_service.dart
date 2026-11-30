import 'dart:io' show Platform;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env.dart';

class SupabaseAuthService {
  final SupabaseClient _client = Supabase.instance.client;

  late final GoogleSignIn _googleSignIn;

  SupabaseAuthService() {
    _googleSignIn = Platform.isIOS
        ? GoogleSignIn(
            clientId: Env.googleIosClientId,
            serverClientId: Env.googleServerClientId,
            scopes: ['email', 'profile'],
          )
        : GoogleSignIn(
            serverClientId: Env.googleServerClientId,
            scopes: ['email', 'profile'],
          );
  }

  /// Sign in using Google OAuth via Supabase Auth
  Future<AuthResponse> signInWithGoogle() async {
    try {
      // Clear previous cached session state to ensure fresh Google account picker
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        throw Exception('Google sign-in cancelled');
      }

      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      final accessToken = googleAuth.accessToken;

      if (idToken == null) {
        throw Exception('Failed to obtain Google ID Token');
      }

      return await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );
    } on AuthException catch (e) {
      throw Exception('Supabase Auth Error: ${e.message}');
    } catch (e) {
      final message = e.toString();
      if (message.contains('cancelled') || message.contains('sign_in_canceled')) {
        throw Exception('Sign-in cancelled');
      }
      throw Exception('Google sign-in failed: $message');
    }
  }

  User? get currentUser => _client.auth.currentUser;

  bool get isAuthenticated => _client.auth.currentSession != null;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<void> signOut() async {
    await _client.auth.signOut();
    await _googleSignIn.signOut();
  }
}
