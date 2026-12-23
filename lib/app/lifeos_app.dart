import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/app/splash.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';
import 'package:lifeos/core/widgets/glass.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/features/alarms/alarm_ring_screen.dart';
import 'package:lifeos/features/auth/auth_screens.dart';
import 'package:lifeos/features/shell/lifeos_shell.dart';

class LifeOSApp extends StatelessWidget {
  const LifeOSApp({
    required this.appState,
    required this.auth,
    super.key,
    this.animateIn = false,
  });

  final AppState appState;
  final AuthController auth;

  /// Fades the first screen in after the boot splash.
  final bool animateIn;

  /// Lets a ringing alarm open its screen from anywhere in the app.
  static final navigatorKey = GlobalKey<NavigatorState>();

  Widget _wrap(BuildContext context, Widget? child) {
    Widget result = child ?? const SizedBox();
    final device = appState.deviceReminders;
    if (device is DeviceReminders) {
      result = AlarmRingHost(
        appState: appState,
        device: device,
        navigatorKey: navigatorKey,
        child: result,
      );
    }
    return animateIn ? _FadeIn(child: result) : result;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appState, auth]),
      builder: (context, _) {
        return MaterialApp(
          title: 'LifeOS',
          debugShowCheckedModeBanner: false,
          navigatorKey: navigatorKey,
          scrollBehavior: const LifeOSScrollBehavior(),
          builder: _wrap,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: switch (appState.themeMode) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          },
          home: appState.isLoading
              ? const _AppLoadingScreen()
              : appState.errorMessage != null
              ? _AppErrorScreen(appState: appState)
              : auth.needsAuthChoice
              ? AuthScreen(auth: auth, asGate: true)
              : auth.needsVerification
              ? VerifyEmailScreen(auth: auth)
              : LifeOSShell(appState: appState, auth: auth),
        );
      },
    );
  }
}

class _AppLoadingScreen extends StatelessWidget {
  const _AppLoadingScreen();

  @override
  Widget build(BuildContext context) => const SplashView();
}

class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
      ),
    );
  }
}

class _AppErrorScreen extends StatelessWidget {
  const _AppErrorScreen({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const LifeOSMark(size: 72),
                  const SizedBox(height: 16),
                  Text(
                    'Your local space needs attention',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(appState.errorMessage!, textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: appState.initialize,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
