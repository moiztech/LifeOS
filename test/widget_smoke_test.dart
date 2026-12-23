import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/app/lifeos_app.dart';

import 'support/fakes.dart';

Future<void> _pumpApp(WidgetTester tester) async {
  final repository = FakeRepository();
  final state = AppState(repository);
  await state.initialize();
  // No auth service: the app behaves as it does when Firebase is unavailable.
  final auth = AuthController(repository: repository);
  await auth.initialize();
  await tester.pumpWidget(LifeOSApp(appState: state, auth: auth));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('new user sees real empty-state actions and main navigation', (
    tester,
  ) async {
    await _pumpApp(tester);

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(find.text('Quick actions'), findsOneWidget);
    expect(find.text('Add a task'), findsOneWidget);
    expect(find.text('Add subscription'), findsOneWidget);
  });

  testWidgets('center Add destination opens the quick creation sheet', (
    tester,
  ) async {
    await _pumpApp(tester);

    await tester.tap(find.bySemanticsLabel('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Add to LifeOS'), findsOneWidget);
    expect(find.text('Expense'), findsAtLeast(1));
    expect(find.text('Academic'), findsAtLeast(1));
    expect(find.text('Subscription'), findsOneWidget);
  });
}
