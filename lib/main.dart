import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/app/lifeos_app.dart';
import 'package:lifeos/app/splash.dart';
import 'package:lifeos/core/auth/auth_service.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';
import 'package:lifeos/features/alarms/alarm_ring_screen.dart';
import 'package:lifeos/features/demo/demo_data.dart';
import 'package:lifeos/firebase_options.dart';

/// Started by the Android lock-screen alarm activity instead of [main].
@pragma('vm:entry-point')
Future<void> alarmMain() => runAlarmRing();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The animated splash plays while storage and accounts start up.
  runApp(const BootSplashApp());
  final splashFloor = Future<void>.delayed(const Duration(milliseconds: 1300));
  final repository = kIsWeb
      ? MemoryLifeOSRepository()
      : SqliteLifeOSRepository();
  final appState = AppState(repository);

  AuthService? authService;
  String? authUnavailable;
  try {
    // Initialization reads bundled configuration and the persisted session; it
    // does not need the network, so a restored session also works offline.
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ).timeout(const Duration(seconds: 10));
    authService = FirebaseAuthService(FirebaseAuth.instance);
  } catch (error) {
    // Local records never depend on Firebase: keep the app usable without it.
    authUnavailable = 'Accounts could not be started on this device. $error';
  }

  final auth = AuthController(
    repository: repository,
    service: authService,
    unavailableReason: authUnavailable,
  );
  await appState.initialize();
  await auth.initialize();
  await autoLoadDemoData(appState);
  final reminders = DeviceReminders(appState);
  appState.deviceReminders = reminders;
  // Not awaited: timezone and plugin setup must not delay the first frame.
  unawaited(reminders.initialize());
  await splashFloor;
  runApp(LifeOSApp(appState: appState, auth: auth, animateIn: true));
}
