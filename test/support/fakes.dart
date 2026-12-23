import 'dart:async';

import 'package:lifeos/core/auth/auth_service.dart';
import 'package:lifeos/core/database/app_database.dart';

/// Memory repository whose settings are inspectable. [recordCount], when set,
/// overrides the unassigned-record count, so a second controller on the same
/// instance behaves like an app restart.
class FakeRepository extends MemoryLifeOSRepository {
  FakeRepository({this.recordCount});

  final Map<String, String> settings = {};
  int? recordCount;

  @override
  Future<String?> readSetting(String key) async => settings[key];

  @override
  Future<void> writeSetting(String key, String value) async {
    settings[key] = value;
  }

  @override
  Future<int> unassignedRecordCount() async =>
      recordCount ?? await super.unassignedRecordCount();
}

class _Account {
  _Account(this.uid, this.password, this.displayName);

  final String uid;
  final String password;
  final String? displayName;
  bool verified = false;
}

/// In-memory stand-in for Firebase Authentication with the same contract.
class FakeAuthService implements AuthService {
  FakeAuthService({AuthUser? restoredSession}) : _current = restoredSession;

  final _accounts = <String, _Account>{};
  final _changes = StreamController<AuthUser?>.broadcast();
  final verificationEmailsSentTo = <String>[];
  final passwordResetsSentTo = <String>[];
  AuthUser? _current;
  String? _currentEmail;

  void addAccount(String email, String password, {bool verified = false}) {
    _accounts[email] = _Account('uid-${_accounts.length + 1}', password, null)
      ..verified = verified;
  }

  void markVerified(String email) => _accounts[email]!.verified = true;

  AuthUser _userFor(String email) {
    final account = _accounts[email]!;
    return AuthUser(
      uid: account.uid,
      email: email,
      emailVerified: account.verified,
      displayName: account.displayName,
    );
  }

  void _set(String? email) {
    _currentEmail = email;
    _current = email == null ? null : _userFor(email);
    _changes.add(_current);
  }

  @override
  AuthUser? get currentUser => _current;

  @override
  Stream<AuthUser?> userChanges() => _changes.stream;

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    email = email.trim();
    if (_accounts.containsKey(email)) {
      throw AuthFailure(
        'email-already-in-use',
        describeAuthError('email-already-in-use'),
      );
    }
    _accounts[email] = _Account(
      'uid-${_accounts.length + 1}',
      password,
      displayName,
    );
    verificationEmailsSentTo.add(email);
    _set(email);
    return _current!;
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    email = email.trim();
    if (_accounts[email]?.password != password) {
      throw AuthFailure(
        'invalid-credential',
        describeAuthError('invalid-credential'),
      );
    }
    _set(email);
    return _current!;
  }

  /// Set to simulate the account Google returns, or null for a cancel.
  String? googleEmail;

  @override
  Future<AuthUser> signInWithGoogle() async {
    final email = googleEmail;
    if (email == null) {
      throw AuthFailure('cancelled', describeAuthError('cancelled'));
    }
    _accounts
            .putIfAbsent(email, () => _Account('uid-g', '', 'Google User'))
            .verified =
        true;
    _set(email);
    return _current!;
  }

  @override
  Future<void> sendEmailVerification() async {
    verificationEmailsSentTo.add(_currentEmail!);
  }

  @override
  Future<AuthUser?> reloadUser() async {
    if (_currentEmail != null) _set(_currentEmail);
    return _current;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    passwordResetsSentTo.add(email.trim());
  }

  @override
  Future<void> signOut() async => _set(null);
}
