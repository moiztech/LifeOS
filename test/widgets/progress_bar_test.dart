import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('progress bar fill is drawn at its share of the width', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(width: 200, child: GlassProgressBar(fraction: 0.2)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fill = tester.getSize(
      find.descendant(
        of: find.byType(FractionallySizedBox),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(fill.width, closeTo(40, 0.01));
    expect(fill.height, 7);
  });
}
