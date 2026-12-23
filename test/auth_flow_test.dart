import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/app/lifeos_app.dart';
import 'package:lifeos/core/auth/auth_service.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

Future<AuthController> _pumpApp(
  WidgetTester tester, {
  required FakeRepository repository,
  FakeAuthService? service,
}) async {
  final state = AppState(repository);
  await state.initialize();
  final auth = AuthController(
    repository: repository,
    service: service ?? FakeAuthService(),
  );
  await auth.initialize();
  await tester.pumpWidget(LifeOSApp(appState: state, auth: auth));
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String text) =>
    tester.enterText(find.widgetWithText(TextFormField, label), text);

Future<void> _openAccount(WidgetTester tester) async {
  await tester.tap(find.text('More'));
  await tester.pumpAndSettle();
  final tile = find.byKey(const ValueKey('account-tile'));
  await tester.ensureVisible(tile);
  // Center it so the bottom navigation bar does not cover the tap target.
  await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first launch offers accounts and remembers offline choice', (
    tester,
  ) async {
    final repository = FakeRepository();
    await _pumpApp(tester, repository: repository);

    expect(find.text('Continue without an account'), findsOneWidget);
    expect(find.textContaining('does not upload anything'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue without an account'));
    await _tap(tester, find.text('Continue without an account'));
    expect(find.text('Quick actions'), findsOneWidget);
    expect(repository.settings[AuthController.offlineModeKey], 'true');

    // A restart with the same device storage goes straight to the app.
    final restarted = AuthController(
      repository: repository,
      service: FakeAuthService(),
    );
    await restarted.initialize();
    expect(restarted.needsAuthChoice, isFalse);
  });

  testWidgets('registration sends verification and gates until verified', (
    tester,
  ) async {
    final service = FakeAuthService();
    await _pumpApp(tester, repository: FakeRepository(), service: service);

    await _tap(tester, find.text('Create account').first);
    await _enter(tester, 'Email', 'new@example.com');
    await _enter(tester, 'Password', 'short');
    await _enter(tester, 'Confirm password', 'short');
    await _tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    expect(find.text('Use at least 8 characters.'), findsOneWidget);

    await _enter(tester, 'Password', 'correct-horse');
    await _enter(tester, 'Confirm password', 'correct-horse');
    await _tap(tester, find.widgetWithText(FilledButton, 'Create account'));

    expect(find.text('Verify your email'), findsOneWidget);
    expect(service.verificationEmailsSentTo, ['new@example.com']);

    await _tap(tester, find.text('I have verified my email'));
    expect(find.textContaining('Not verified yet'), findsOneWidget);

    await _tap(tester, find.text('Send the link again'));
    expect(service.verificationEmailsSentTo, hasLength(2));

    service.markVerified('new@example.com');
    await _tap(tester, find.text('I have verified my email'));
    expect(find.text('Quick actions'), findsOneWidget);
  });

  testWidgets('sign-in reports bad credentials and accepts good ones', (
    tester,
  ) async {
    final service = FakeAuthService()
      ..addAccount('me@example.com', 'right-password', verified: true);
    await _pumpApp(tester, repository: FakeRepository(), service: service);

    await _enter(tester, 'Email', 'me@example.com');
    await _enter(tester, 'Password', 'wrong-password');
    await _tap(tester, find.widgetWithText(FilledButton, 'Sign in'));
    expect(find.text('The email or password is incorrect.'), findsOneWidget);

    await _enter(tester, 'Password', 'right-password');
    await _tap(tester, find.widgetWithText(FilledButton, 'Sign in'));
    expect(find.text('Quick actions'), findsOneWidget);
  });

  testWidgets('Google sign-in opens the app; cancelling stays quiet', (
    tester,
  ) async {
    final service = FakeAuthService();
    await _pumpApp(tester, repository: FakeRepository(), service: service);

    await _tap(tester, find.text('Continue with Google'));
    expect(find.text('Continue without an account'), findsOneWidget);
    expect(find.text('Sign-in was cancelled.'), findsNothing);

    service.googleEmail = 'me@gmail.com';
    await _tap(tester, find.text('Continue with Google'));
    // Google accounts are already verified, so no verification gate.
    expect(find.text('Quick actions'), findsOneWidget);
  });

  testWidgets('password reset sends a link without revealing accounts', (
    tester,
  ) async {
    final service = FakeAuthService();
    await _pumpApp(tester, repository: FakeRepository(), service: service);

    await _enter(tester, 'Email', 'someone@example.com');
    await _tap(tester, find.text('Forgot password?'));
    await _tap(tester, find.text('Send link'));

    expect(service.passwordResetsSentTo, ['someone@example.com']);
    expect(
      find.text(
        'If an account exists for someone@example.com, a reset link '
        'is on its way.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('restored session opens the app; sign-out keeps local records', (
    tester,
  ) async {
    final repository = FakeRepository(recordCount: 3);
    final service = FakeAuthService(
      restoredSession: const AuthUser(
        uid: 'uid-1',
        email: 'me@example.com',
        emailVerified: true,
      ),
    )..addAccount('me@example.com', 'pw', verified: true);
    await _pumpApp(tester, repository: repository, service: service);

    expect(find.text('Quick actions'), findsOneWidget);
    await _openAccount(tester);
    expect(find.text('me@example.com'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(
      find.text('3 records are stored only on this device'),
      findsOneWidget,
    );

    await _tap(tester, find.widgetWithText(OutlinedButton, 'Sign out'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Sign out'));

    expect(find.text('Continue without an account'), findsOneWidget);
    expect(service.currentUser, isNull);
    expect(await repository.unassignedRecordCount(), 3);
  });

  testWidgets('without Firebase the app opens directly on local data', (
    tester,
  ) async {
    final repository = FakeRepository();
    final state = AppState(repository);
    await state.initialize();
    final auth = AuthController(
      repository: repository,
      unavailableReason: 'Not configured',
    );
    await auth.initialize();
    await tester.pumpWidget(LifeOSApp(appState: state, auth: auth));
    await tester.pumpAndSettle();

    expect(find.text('Quick actions'), findsOneWidget);
    await _openAccount(tester);
    expect(find.text('Accounts are unavailable here'), findsOneWidget);
  });

  test('Firebase error codes map to user-facing messages', () {
    expect(
      describeAuthError('email-already-in-use'),
      contains('already exists'),
    );
    expect(describeAuthError('network-request-failed'), contains('on-device'));
    expect(
      describeAuthError('CONFIGURATION_NOT_FOUND'),
      contains('not enabled'),
    );
    expect(describeAuthError('mystery'), contains('mystery'));
  });
}
