import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:lifeos/core/auth/auth_service.dart';
import 'package:lifeos/core/database/app_database.dart';

/// Owns the account session. Local records never depend on it: signing in,
/// signing out, or running without Firebase leaves on-device data untouched.
class AuthController extends ChangeNotifier {
  AuthController({
    required this._repository,
    this._service,
    this.unavailableReason,
  });

  static const offlineModeKey = 'auth.offline_mode';

  final LifeOSRepository _repository;
  final AuthService? _service;

  /// Why accounts cannot be used in this build, when [isAvailable] is false.
  final String? unavailableReason;

  StreamSubscription<AuthUser?>? _subscription;
  AuthUser? _user;
  bool _offlineMode = false;
  bool _verificationDeferred = false;
  bool _busy = false;

  bool get isAvailable => _service != null;
  AuthUser? get user => _user;
  bool get isSignedIn => _user != null;
  bool get isBusy => _busy;

  /// True when the user chose to use LifeOS on this device without an account.
  bool get offlineMode => _offlineMode;

  /// Whether the welcome / sign-in screen should be shown instead of the app.
  bool get needsAuthChoice => isAvailable && _user == null && !_offlineMode;

  /// Whether a signed-in, unverified user should see the verification prompt.
  bool get needsVerification =>
      _user != null && !_user!.emailVerified && !_verificationDeferred;

  Future<void> initialize() async {
    try {
      _offlineMode = await _repository.readSetting(offlineModeKey) == 'true';
    } catch (_) {
      _offlineMode = false;
    }
    final service = _service;
    if (service == null) return;
    // Firebase persists the session on the device; currentUser is the restored
    // session and is available without a network connection.
    _user = service.currentUser;
    _subscription = service.userChanges().listen((user) {
      _user = user;
      notifyListeners();
    });
  }

  Future<void> continueOffline() async {
    _offlineMode = true;
    notifyListeners();
    await _repository.writeSetting(offlineModeKey, 'true');
  }

  Future<void> register({
    required String email,
    required String password,
    String? displayName,
  }) => _run(() async {
    _user = await _requireService().register(
      email: email,
      password: password,
      displayName: displayName,
    );
    _verificationDeferred = false;
    await _clearOfflineMode();
  });

  Future<void> signIn({required String email, required String password}) =>
      _run(() async {
        _user = await _requireService().signIn(
          email: email,
          password: password,
        );
        _verificationDeferred = false;
        await _clearOfflineMode();
      });

  Future<void> signInWithGoogle() => _run(() async {
    _user = await _requireService().signInWithGoogle();
    _verificationDeferred = false;
    await _clearOfflineMode();
  });

  Future<void> resendVerification() =>
      _run(() => _requireService().sendEmailVerification());

  /// Returns true when the refreshed account reports a verified email.
  Future<bool> refreshVerification() async {
    var verified = false;
    await _run(() async {
      _user = await _requireService().reloadUser();
      verified = _user?.emailVerified ?? false;
    });
    return verified;
  }

  /// Lets an unverified user use their on-device records for this session.
  void deferVerification() {
    _verificationDeferred = true;
    notifyListeners();
  }

  Future<void> sendPasswordReset(String email) =>
      _run(() => _requireService().sendPasswordReset(email));

  Future<void> signOut() => _run(() async {
    await _requireService().signOut();
    _user = null;
    _verificationDeferred = false;
    await _clearOfflineMode();
  });

  /// Records on this device not yet assigned to any account.
  Future<int> unassignedRecordCount() => _repository.unassignedRecordCount();

  Future<void> _clearOfflineMode() async {
    if (!_offlineMode) return;
    _offlineMode = false;
    await _repository.writeSetting(offlineModeKey, 'false');
  }

  AuthService _requireService() {
    final service = _service;
    if (service == null) {
      throw AuthFailure(
        'unavailable',
        unavailableReason ?? 'Accounts are not available in this build.',
      );
    }
    return service;
  }

  Future<void> _run(Future<void> Function() action) async {
    _busy = true;
    notifyListeners();
    try {
      await action();
    } on AuthFailure {
      rethrow;
    } catch (error) {
      throw AuthFailure('unknown', 'Something went wrong. $error');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
