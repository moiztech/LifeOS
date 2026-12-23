import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/app/lifeos_app.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('home screen fits a compact phone viewport', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    final repository = MemoryLifeOSRepository();
    final state = AppState(repository);
    await state.initialize();
    final auth = AuthController(repository: repository);
    await auth.initialize();
    await tester.pumpWidget(LifeOSApp(appState: state, auth: auth));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/home_compact.png'),
    );
  });
}
