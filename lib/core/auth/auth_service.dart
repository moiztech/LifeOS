import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// The signed-in identity as the rest of LifeOS sees it. Widgets never depend
/// on Firebase types directly, so the auth provider can be faked in tests.
class AuthUser {
  const AuthUser({
    required this.uid,
    required this.email,
    required this.emailVerified,
    this.displayName,
  });

  final String uid;
  final String? email;
  final bool emailVerified;
  final String? displayName;

  factory AuthUser.fromFirebase(User user) => AuthUser(
    uid: user.uid,
    email: user.email,
    emailVerified: user.emailVerified,
    displayName: user.displayName,
  );
}

/// A failure whose [message] is safe to show to the user as written.
class AuthFailure implements Exception {
  const AuthFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

abstract class AuthService {
  /// The restored session, if any, available synchronously after startup.
  AuthUser? get currentUser;

  /// Emits on sign-in, sign-out, and profile changes such as verification.
  Stream<AuthUser?> userChanges();

  Future<AuthUser> register({
    required String email,
    required String password,
    String? displayName,
  });

  Future<AuthUser> signIn({required String email, required String password});

  /// Signs in with a Google account. Google addresses are verified by Google.
  /// Throws an [AuthFailure] with code `cancelled` if the user backs out.
  Future<AuthUser> signInWithGoogle();

  Future<void> sendEmailVerification();

  /// Refreshes the current user from the server, for example after the user
  /// follows the verification link on another device.
  Future<AuthUser?> reloadUser();

  /// Requests a password reset email. Completes normally whether or not an
  /// account exists for [email], so the result does not reveal registrations.
  Future<void> sendPasswordReset(String email);

  Future<void> signOut();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService(this._auth);

  final FirebaseAuth _auth;

  @override
  AuthUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : AuthUser.fromFirebase(user);
  }

  @override
  Stream<AuthUser?> userChanges() => _auth.userChanges().map(
    (user) => user == null ? null : AuthUser.fromFirebase(user),
  );

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    String? displayName,
  }) => _guard(() async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user!;
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) {
      await user.updateDisplayName(name);
    }
    await user.sendEmailVerification();
    await user.reload();
    return AuthUser.fromFirebase(_auth.currentUser ?? user);
  });

  @override
  Future<AuthUser> signIn({required String email, required String password}) =>
      _guard(() async {
        final credential = await _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        return AuthUser.fromFirebase(credential.user!);
      });

  @override
  Future<AuthUser> signInWithGoogle() => _guard(() async {
    final provider = GoogleAuthProvider()
      ..setCustomParameters({'prompt': 'select_account'});
    final credential = kIsWeb
        ? await _auth.signInWithPopup(provider)
        : await _auth.signInWithProvider(provider);
    return AuthUser.fromFirebase(credential.user!);
  });

  @override
  Future<void> sendEmailVerification() => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('no-user', 'Sign in first.');
    }
    await user.sendEmailVerification();
  });

  @override
  Future<AuthUser?> reloadUser() => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    await user.reload();
    final refreshed = _auth.currentUser;
    return refreshed == null ? null : AuthUser.fromFirebase(refreshed);
  });

  @override
  Future<void> sendPasswordReset(String email) => _guard(() async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found') return;
      rethrow;
    }
  });

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (error) {
      final code = _cancelCodes.contains(error.code) ? 'cancelled' : error.code;
      throw AuthFailure(code, describeAuthError(code));
    }
  }
}

const _cancelCodes = {
  'web-context-canceled',
  'web-context-cancelled',
  'popup-closed-by-user',
  'cancelled-popup-request',
  'canceled',
};

/// Maps Firebase Authentication error codes to calm, actionable messages.
String describeAuthError(String code) {
  switch (code) {
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
    case 'INVALID_LOGIN_CREDENTIALS':
      return 'The email or password is incorrect.';
    case 'email-already-in-use':
      return 'An account already exists for this email. Sign in or reset '
          'your password instead.';
    case 'weak-password':
      return 'Choose a stronger password of at least 8 characters.';
    case 'password-does-not-meet-requirements':
      return 'The password does not meet this project\'s password policy.';
    case 'too-many-requests':
      return 'Too many attempts. Wait a few minutes and try again.';
    case 'network-request-failed':
      return 'No connection. Your on-device records are still available; '
          'try again when you are online.';
    case 'operation-not-allowed':
    case 'configuration-not-found':
    case 'CONFIGURATION_NOT_FOUND':
      return 'Email sign-in is not enabled for this LifeOS project yet.';
    case 'cancelled':
      return 'Sign-in was cancelled.';
    case 'account-exists-with-different-credential':
      return 'This email already has a LifeOS account. Sign in with your '
          'email and password instead.';
    case 'popup-blocked':
      return 'Allow pop-ups for LifeOS to sign in with Google.';
    case 'requires-recent-login':
      return 'Sign in again to continue.';
    default:
      return 'Something went wrong ($code). Please try again.';
  }
}
