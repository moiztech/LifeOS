import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/core/auth/auth_service.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';

const _localDataNote =
    'Signing in does not upload anything. Records you have already created '
    'stay on this device.';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? _validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email address.';
  if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address.';
  return null;
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

enum _AuthMode { signIn, register }

/// Sign-in and registration. Shown as the first screen when there is no
/// session ([asGate]) or pushed from the Account screen.
class AuthScreen extends StatefulWidget {
  const AuthScreen({required this.auth, this.asGate = false, super.key});

  final AuthController auth;
  final bool asGate;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  _AuthMode _mode = _AuthMode.signIn;
  bool _obscure = true;
  String? _error;

  bool get _registering => _mode == _AuthMode.register;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    try {
      if (_registering) {
        await widget.auth.register(
          email: _email.text,
          password: _password.text,
          displayName: _name.text,
        );
      } else {
        await widget.auth.signIn(email: _email.text, password: _password.text);
      }
      if (!mounted) return;
      if (!widget.asGate) Navigator.of(context).pop();
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    }
  }

  Future<void> _google() async {
    setState(() => _error = null);
    try {
      await widget.auth.signInWithGoogle();
      if (!mounted) return;
      if (!widget.asGate) Navigator.of(context).pop();
    } on AuthFailure catch (failure) {
      if (failure.code == 'cancelled') return;
      if (mounted) setState(() => _error = failure.message);
    }
  }

  Future<void> _forgotPassword() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _ResetPasswordDialog(initialEmail: _email.text.trim()),
    );
    if (email == null || !mounted) return;
    try {
      await widget.auth.sendPasswordReset(email);
      if (mounted) {
        _showMessage(
          context,
          'If an account exists for $email, a reset link is on its way.',
        );
      }
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) {
        final busy = widget.auth.isBusy;
        return Scaffold(
          appBar: widget.asGate ? null : AppBar(title: const Text('Account')),
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: AutofillGroup(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(child: LifeOSMark(size: 84)),
                          const SizedBox(height: 18),
                          if (!widget.asGate) ...[
                            Text(
                              _registering
                                  ? 'Create your account'
                                  : 'Welcome back',
                              style: theme.textTheme.headlineSmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),
                          ],
                          if (widget.asGate) ...[
                            Text(
                              'LifeOS',
                              style: theme.textTheme.headlineLarge,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Money, tasks, study, goals and the people '
                              'who matter, in one calm place.',
                              style: muted,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 28),
                          ],
                          SegmentedButton<_AuthMode>(
                            segments: const [
                              ButtonSegment(
                                value: _AuthMode.signIn,
                                label: Text('Sign in'),
                              ),
                              ButtonSegment(
                                value: _AuthMode.register,
                                label: Text('Create account'),
                              ),
                            ],
                            selected: {_mode},
                            onSelectionChanged: busy
                                ? null
                                : (value) => setState(() {
                                    _mode = value.first;
                                    _error = null;
                                  }),
                          ),
                          const SizedBox(height: 20),
                          if (_registering) ...[
                            TextFormField(
                              controller: _name,
                              enabled: !busy,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.name],
                              decoration: const InputDecoration(
                                labelText: 'Name (optional)',
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _email,
                            enabled: !busy,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email',
                            ),
                            validator: _validateEmail,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _password,
                            enabled: !busy,
                            obscureText: _obscure,
                            textInputAction: _registering
                                ? TextInputAction.next
                                : TextInputAction.done,
                            autofillHints: [
                              _registering
                                  ? AutofillHints.newPassword
                                  : AutofillHints.password,
                            ],
                            onFieldSubmitted: (_) {
                              if (!_registering) _submit();
                            },
                            decoration: InputDecoration(
                              labelText: 'Password',
                              helperText: _registering
                                  ? 'At least 8 characters'
                                  : null,
                              suffixIcon: IconButton(
                                tooltip: _obscure
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (value) {
                              final password = value ?? '';
                              if (password.isEmpty) {
                                return 'Enter your password.';
                              }
                              if (_registering && password.length < 8) {
                                return 'Use at least 8 characters.';
                              }
                              return null;
                            },
                          ),
                          if (_registering) ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _confirm,
                              enabled: !busy,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: const InputDecoration(
                                labelText: 'Confirm password',
                              ),
                              validator: (value) => value != _password.text
                                  ? 'Passwords do not match.'
                                  : null,
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              _error!,
                              style: TextStyle(color: theme.colorScheme.error),
                              semanticsLabel: 'Error: $_error',
                            ),
                          ],
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: busy ? null : _submit,
                            child: busy
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    _registering ? 'Create account' : 'Sign in',
                                  ),
                          ),
                          if (!_registering)
                            TextButton(
                              onPressed: busy ? null : _forgotPassword,
                              child: const Text('Forgot password?'),
                            ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text('or', style: muted),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: busy ? null : _google,
                            icon: const Icon(Icons.g_mobiledata_rounded),
                            label: const Text('Continue with Google'),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _localDataNote,
                            style: muted,
                            textAlign: TextAlign.center,
                          ),
                          if (widget.asGate) ...[
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : widget.auth.continueOffline,
                              child: const Text('Continue without an account'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(_email.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reset password'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _email,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email'),
          validator: _validateEmail,
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Send link')),
      ],
    );
  }
}

/// Shown after sign-up or sign-in while the email address is unverified.
class VerifyEmailScreen extends StatelessWidget {
  const VerifyEmailScreen({required this.auth, super.key});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final busy = auth.isBusy;
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CircleAvatar(
                        radius: 32,
                        child: Icon(Icons.mark_email_unread_outlined, size: 30),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Verify your email',
                        style: theme.textTheme.headlineMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'We sent a verification link to '
                        '${auth.user?.email ?? 'your email'}. Open it, then '
                        'come back here. Check your spam folder if it has '
                        'not arrived.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: busy ? null : () => _check(context),
                        child: const Text('I have verified my email'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: busy ? null : () => _resend(context),
                        child: const Text('Send the link again'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: busy ? null : auth.deferVerification,
                        child: const Text('Use LifeOS on this device for now'),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => _signOut(context),
                        child: const Text('Use a different account'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _check(BuildContext context) async {
    try {
      final verified = await auth.refreshVerification();
      if (!verified && context.mounted) {
        _showMessage(context, 'Not verified yet. Open the link, then retry.');
      }
    } on AuthFailure catch (failure) {
      if (context.mounted) _showMessage(context, failure.message);
    }
  }

  Future<void> _resend(BuildContext context) async {
    try {
      await auth.resendVerification();
      if (context.mounted) _showMessage(context, 'Verification email sent.');
    } on AuthFailure catch (failure) {
      if (context.mounted) _showMessage(context, failure.message);
    }
  }

  Future<void> _signOut(BuildContext context) async {
    try {
      await auth.signOut();
    } on AuthFailure catch (failure) {
      if (context.mounted) _showMessage(context, failure.message);
    }
  }
}

/// Account status, verification, password reset, local-data ownership and
/// sign-out. Opened from More.
class AccountScreen extends StatefulWidget {
  const AccountScreen({required this.auth, super.key});

  final AuthController auth;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late Future<int> _localCount = widget.auth.unassignedRecordCount();

  AuthController get auth => widget.auth;

  Future<void> _guard(Future<void> Function() action, String? success) async {
    try {
      await action();
      if (success != null && mounted) _showMessage(context, success);
    } on AuthFailure catch (failure) {
      if (mounted) _showMessage(context, failure.message);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your records on this device stay here and remain available. '
          'You can sign in again at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    await _guard(auth.signOut, null);
    if (!auth.isSignedIn) navigator.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final user = auth.user;
        final busy = auth.isBusy;
        return Scaffold(
          appBar: AppBar(title: const Text('Account')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (!auth.isAvailable)
                  GlassCard(
                    child: ListTile(
                      leading: const Icon(Icons.cloud_off_rounded),
                      title: const Text('Accounts are unavailable here'),
                      subtitle: Text(
                        auth.unavailableReason ??
                            'This build is not connected to Firebase.',
                      ),
                    ),
                  )
                else if (user == null)
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'You are using LifeOS without an account',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          const Text(_localDataNote),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AuthScreen(auth: auth),
                              ),
                            ),
                            child: const Text('Sign in or create an account'),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  GlassCard(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.person_outline_rounded),
                          title: Text(user.displayName ?? user.email ?? ''),
                          subtitle: user.displayName == null
                              ? null
                              : Text(user.email ?? ''),
                        ),
                        const Divider(indent: 56),
                        ListTile(
                          leading: Icon(
                            user.emailVerified
                                ? Icons.verified_outlined
                                : Icons.mark_email_unread_outlined,
                          ),
                          title: const Text('Email'),
                          trailing: StatusPill(
                            user.emailVerified ? 'Verified' : 'Not verified',
                          ),
                        ),
                        if (!user.emailVerified)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton(
                                  onPressed: busy
                                      ? null
                                      : () => _guard(
                                          auth.resendVerification,
                                          'Verification email sent.',
                                        ),
                                  child: const Text('Resend link'),
                                ),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => _guard(() async {
                                          final ok = await auth
                                              .refreshVerification();
                                          if (!ok) {
                                            throw const AuthFailure(
                                              'unverified',
                                              'Not verified yet.',
                                            );
                                          }
                                        }, 'Email verified.'),
                                  child: const Text('Check again'),
                                ),
                              ],
                            ),
                          ),
                        const Divider(indent: 56),
                        ListTile(
                          leading: const Icon(Icons.lock_reset_rounded),
                          title: const Text('Reset password'),
                          subtitle: const Text('Email me a reset link'),
                          enabled: !busy && user.email != null,
                          onTap: () => _guard(
                            () => auth.sendPasswordReset(user.email!),
                            'Password reset email sent to ${user.email}.',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SectionHeader('Records on this device'),
                GlassCard(
                  child: FutureBuilder<int>(
                    future: _localCount,
                    builder: (context, snapshot) {
                      final count = snapshot.data;
                      final label = count == null
                          ? 'Counting records...'
                          : '$count ${count == 1 ? 'record is' : 'records are'}'
                                ' stored only on this device';
                      return ListTile(
                        leading: const Icon(Icons.phone_android_rounded),
                        title: Text(label),
                        subtitle: const Text(
                          'They are not linked to any account and nothing is '
                          'uploaded. When cloud sync arrives, you will be '
                          'asked before any of them move into your account.',
                        ),
                        isThreeLine: true,
                        onTap: () => setState(
                          () => _localCount = auth.unassignedRecordCount(),
                        ),
                      );
                    },
                  ),
                ),
                if (user != null) ...[
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: busy ? null : _confirmSignOut,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Sign out'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
