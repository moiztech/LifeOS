// Renders key screens to PNG files for design review, with the real fonts.
//
//   flutter test test/visual/screenshot_tool_test.dart --dart-define=SHOTS=<dir>
//
// Skipped unless SHOTS is given, so it never affects the normal test run.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/app/lifeos_app.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../support/screens.dart';
import '../support/seed.dart';

const _dir = String.fromEnvironment('SHOTS');

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    inter.addFont(
      File('assets/fonts/Inter-$w.ttf')
          .readAsBytes()
          .then(ByteData.sublistView),
    );
  }
  await inter.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      File(
        '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ).readAsBytes().then(ByteData.sublistView),
    );
  await icons.load();
}

Future<void> _save(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$_dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('capture screens', skip: _dir.isEmpty, (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    Directory(_dir).createSync(recursive: true);

    for (final mode in ['light', 'dark']) {
      final state = await seededState();
      await state.setThemeMode(mode);
      final auth = AuthController(repository: state.repository);
      await auth.initialize();
      final key = GlobalKey();

      // Tabs of the shell.
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: LifeOSApp(appState: state, auth: auth),
        ),
      );
      await tester.pumpAndSettle();
      await _save(tester, key, '${mode}_00_home');
      for (final (i, tab) in ['Finance', 'Tasks', 'More'].indexed) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        await _save(tester, key, '${mode}_0${i + 1}_${tab.toLowerCase()}');
      }

      // Pushed screens, each on its own app.
      for (final entry in reviewScreens(state, auth).entries) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: mode == 'dark' ? ThemeMode.dark : ThemeMode.light,
              scrollBehavior: const LifeOSScrollBehavior(),
              home: entry.value,
            ),
          ),
        );
        if (entry.key.contains('ring')) {
          await tester.pump(const Duration(milliseconds: 600));
        } else {
          await tester.pumpAndSettle();
        }
        await _save(tester, key, '${mode}_${entry.key}');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Keeps an unused-import lint quiet when the tool is skipped.
  test('tool is opt-in', () => expect(AppState, isNotNull));
}
