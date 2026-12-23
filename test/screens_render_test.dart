import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/app/lifeos_app.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'support/screens.dart';
import 'support/seed.dart';

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('every screen renders without errors (${mode.name})', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final state = await seededState();
      final auth = AuthController(repository: state.repository);
      await auth.initialize();
      for (final entry in reviewScreens(state, auth).entries) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: entry.value,
          ),
        );
        if (entry.key.contains('ring')) {
          // The ring screen pulses and ticks for as long as it is open.
          await tester.pump(const Duration(milliseconds: 600));
        } else {
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull, reason: entry.key);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('main tabs fit a small 360 px phone with seeded data', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    final state = await seededState();
    final auth = AuthController(repository: state.repository);
    await auth.initialize();
    await tester.pumpWidget(LifeOSApp(appState: state, auth: auth));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final tab in ['Finance', 'Tasks', 'More', 'Home']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
  });
}
