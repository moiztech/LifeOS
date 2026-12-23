import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/features/calendar/agenda.dart';
import 'package:lifeos/features/calendar/calendar_screens.dart';
import 'package:lifeos/features/education/education_screens.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/finance/finance_screens.dart';
import 'package:lifeos/features/finance/reports_screen.dart';
import 'package:lifeos/features/focus/focus_screen.dart';
import 'package:lifeos/features/habits/habits_screens.dart';
import 'package:lifeos/features/more/record_lists.dart';
import 'package:lifeos/features/notes/notes_screens.dart';
import 'package:lifeos/features/search/search_screen.dart';
import 'package:lifeos/features/settings/export_logic.dart';
import 'package:lifeos/features/subscriptions/subscription_detail.dart';
import 'package:material_ui/material_ui.dart';

import 'support/seed.dart';

void main() {
  testWidgets('every new module screen renders seeded data without errors', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final state = await seededState();
    final subjectId = state.docs(Collections.subjects).single.id;
    final subscriptionId = state.subscriptions.single.id;

    final screens = <String, (Widget, String)>{
      'budgets': (BudgetsScreen(appState: state), 'Food'),
      'debts': (DebtsScreen(appState: state), 'Ali owes me'),
      'reports': (ReportsScreen(appState: state), 'Food and Drinks'),
      'subscription': (
        SubscriptionDetailScreen(
          appState: state,
          subscriptionId: subscriptionId,
        ),
        'Record payment',
      ),
      'education': (EducationScreen(appState: state), 'Physics'),
      'subject': (
        SubjectDetailScreen(appState: state, subjectId: subjectId),
        'Attendance',
      ),
      'habits': (HabitsScreen(appState: state), 'Read'),
      'notes': (NotesScreen(appState: state), 'Ideas'),
      'focus': (FocusScreen(appState: state), 'Revision'),
      'calendar': (CalendarScreen(appState: state), 'Calendar'),
      'reminders': (ReminderCenterScreen(appState: state), 'Discord'),
    };
    for (final entry in screens.entries) {
      await tester.pumpWidget(MaterialApp(home: entry.value.$1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: entry.key);
      expect(
        find.textContaining(entry.value.$2),
        findsWidgets,
        reason: entry.key,
      );
    }
    // Dispose the focus timer screen cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('recording a subscription payment from the detail screen', (
    tester,
  ) async {
    final state = await seededState();
    final sub = state.subscriptions.single;
    await tester.pumpWidget(
      MaterialApp(
        home: SubscriptionDetailScreen(appState: state, subscriptionId: sub.id),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Record payment'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Payment recorded.'), findsOneWidget);
    expect(
      state.financeEntries.where((e) => e.category == 'Subscriptions'),
      hasLength(1),
    );
    expect(
      state.subscriptions.single.nextRenewal.isAfter(sub.nextRenewal),
      isTrue,
    );
  });

  testWidgets('repayment and goal dialogs save and close cleanly', (
    tester,
  ) async {
    final state = await seededState();
    await tester.pumpWidget(MaterialApp(home: DebtsScreen(appState: state)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ali owes me'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '200');
    await tester.tap(find.widgetWithText(FilledButton, 'Record'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(Debt(state.docs(Collections.debts).single).outstandingMinor, 30000);

    await tester.pumpWidget(
      MaterialApp(home: GoalsListScreen(appState: state)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emergency fund'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '100',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(state.goals.single.status, GoalStatus.achieved);
  });

  test('export, CSV, agenda, and search use real records', () async {
    final state = await seededState();
    final export = jsonDecode(
      encodeFullExport(state, now: DateTime(2026, 12, 23)),
    ) as Map<String, dynamic>;
    final manifest = export['manifest'] as Map<String, dynamic>;
    expect(manifest['schemaVersion'], exportSchemaVersion);
    expect(
      (manifest['modules'] as Map)['financeEntries'],
      2,
    ); // expense + transfer fee
    expect((manifest['modules'] as Map)['habits'], 1);
    expect(manifest['attachments'], isEmpty);

    final csv = transactionsCsv(state);
    expect(
      csv.split('\r\n').first,
      startsWith('transaction_id,date_time,currency,amount'),
    );
    expect(csv, contains('"Groceries, ""weekly"""'));
    expect(csv, contains('transfer'));
    expect(
      toCsv([
        ['=SUM(A1)'],
      ]),
      "'=SUM(A1)",
    );
    expect(attendanceCsv(state), contains('Physics,PHY-101,absent'));

    final now = DateTime.now();
    final agenda = agendaBetween(
      state,
      dateOnly(now),
      dateOnly(now).add(const Duration(days: 40)),
    );
    expect(
      agenda.map((i) => i.kind),
      containsAll([
        AgendaKind.academic,
        AgendaKind.renewal,
        AgendaKind.birthday,
        AgendaKind.goal,
        AgendaKind.debt,
      ]),
    );
    final attention = attentionItems(state, now);
    expect(
      attention.map((a) => a.title),
      containsAll(['Discord', 'Physics', 'Food budget', 'Habits']),
    );

    expect(
      searchAll(state, 'phy').map((r) => r.module),
      containsAll(['Tasks', 'Subjects']),
    );
    expect(searchAll(state, 'trip').single.module, 'Notes');
    expect(searchAll(state, 'a'), isEmpty);
  });
}
