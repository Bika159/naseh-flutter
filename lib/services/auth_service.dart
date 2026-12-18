import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Must match `isAdmin()` in firestore.rules.
const kAdminEmail = 'ahmmedbika@gmail.com';

class AuthService {
  static FirebaseAuth get _auth => FirebaseAuth.instance;

  static User? get currentUser => _auth.currentUser;
  static Stream<User?> authChanges() => _auth.authStateChanges();

  static String normalize(String email) => email.trim().toLowerCase();

  static Future<User> signIn(String email, String password, {required bool remember}) async {
    if (kIsWeb) {
      await _auth.setPersistence(remember ? Persistence.LOCAL : Persistence.SESSION);
    }
    final cred = await _auth.signInWithEmailAndPassword(email: normalize(email), password: password);
    return cred.user!;
  }

  /// Creates the Firebase Auth account and sends the verification email.
  static Future<User> createAccount(String email, String password) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: normalize(email), password: password);
    await sendVerification();
    return cred.user!;
  }

  static Future<void> sendVerification() async {
    await _auth.setLanguageCode('ar');
    await _auth.currentUser?.sendEmailVerification();
  }

  /// Reloads the user and refreshes the ID token so Firestore rules see `email_verified`.
  static Future<bool> refreshVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    await user.reload();
    final fresh = _auth.currentUser;
    if (fresh == null || !fresh.emailVerified) return false;
    await fresh.getIdToken(true);
    return true;
  }

  static Future<void> resetPassword(String email) async {
    await _auth.setLanguageCode('ar');
    await _auth.sendPasswordResetEmail(email: normalize(email));
  }

  static Future<void> signOut() => _auth.signOut();

  /// Maps Firebase error codes to translation keys.
  static String errorKey(Object e) {
    if (e is! FirebaseAuthException) return 'auth_error_generic';
    switch (e.code) {
      case 'invalid-email':
        return 'auth_error_invalid_email';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'auth_error_wrong_credentials';
      case 'email-already-in-use':
        return 'auth_error_email_in_use';
      case 'weak-password':
        return 'auth_error_weak_password';
      case 'too-many-requests':
        return 'auth_error_too_many';
      case 'network-request-failed':
        return 'auth_error_network';
      case 'user-disabled':
        return 'auth_error_disabled';
      case 'operation-not-allowed':
        return 'auth_error_not_enabled';
    }
    return 'auth_error_generic';
  }
}
