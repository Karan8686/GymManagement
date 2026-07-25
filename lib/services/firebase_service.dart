import 'dart:io' show Platform;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class FirebaseService {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  late final GoogleSignIn _googleSignIn;

  FirebaseService() {
    _googleSignIn = Platform.isIOS
        ? GoogleSignIn(
            clientId:
                '869179861968-hvjrh9u6vvgkvg2hipi2mknofbqt4bo3.apps.googleusercontent.com',
            serverClientId:
                '869179861968-ooe584qgq2u2c0jkua1gjdmd53fpofea.apps.googleusercontent.com',
            scopes: ['email', 'profile'],
          )
        : GoogleSignIn(
            serverClientId:
                '869179861968-ooe584qgq2u2c0jkua1gjdmd53fpofea.apps.googleusercontent.com',
            scopes: ['email', 'profile'],
          );
  }

  Future<UserCredential> signInWithGoogle() async {
    try {
      // Clear previous cached session state to prevent PlatformException/stale token errors
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        throw Exception('Google sign-in cancelled');
      }

      final googleAuth = await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      return await _firebaseAuth.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw Exception('Firebase Auth Error: ${e.message}');
    } catch (e) {
      final message = e.toString();
      if (message.contains('cancelled') || message.contains('sign_in_canceled')) {
        throw Exception('Sign-in cancelled');
      }
      throw Exception('Google sign-in failed: $message');
    }
  }

  User? get currentUser => _firebaseAuth.currentUser;

  String? get uid => _firebaseAuth.currentUser?.uid;

  bool get isAuthenticated => currentUser != null;

  Stream<User?> get authStateChanges => _firebaseAuth.authStateChanges();

  Future<void> signOut() async {
    await _firebaseAuth.signOut();
    await _googleSignIn.signOut();
  }

  Future<String?> getIdToken({bool forceRefresh = false}) async {
    return _firebaseAuth.currentUser?.getIdToken(forceRefresh);
  }
}
