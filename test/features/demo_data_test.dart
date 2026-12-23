import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';
import 'package:lifeos/features/demo/demo_data.dart';

void main() {
  test('sample data fills every module and removes cleanly', () async {
    final state = AppState(MemoryLifeOSRepository());
    await state.initialize();
    await state.addTask(
      title: 'My own task',
      kind: TaskKind.personal,
      priority: 1,
    );
    final ownAccounts = state.accounts.length;

    await loadDemoData(state);
    expect(await hasDemoData(state), isTrue);
    expect(state.accounts.length, ownAccounts + 3);
    expect(state.financeEntries.length, greaterThan(100));
    expect(state.transfers, isNotEmpty);
    expect(state.goals.length, 5);
    expect(state.people.length, 6);
    expect(state.subscriptions.length, 6);
    for (final collection in [
      Collections.budgets,
      Collections.debts,
      Collections.habits,
      Collections.habitLogs,
      Collections.notes,
      Collections.journal,
      Collections.subjects,
      Collections.attendance,
      Collections.assessments,
      Collections.focusSessions,
      Collections.alarms,
    ]) {
      expect(state.docs(collection), isNotEmpty, reason: collection);
    }
    // Sample alarms never ring on their own.
    expect(
      state.docs(Collections.alarms).map(Alarm.new).any((a) => a.enabled),
      isFalse,
    );
    // Loading twice does not duplicate.
    final count = state.financeEntries.length;
    await loadDemoData(state);
    expect(state.financeEntries.length, count);

    await removeDemoData(state);
    expect(await hasDemoData(state), isFalse);
    expect(state.accounts.length, ownAccounts);
    expect(state.financeEntries, isEmpty);
    expect(state.documents, isEmpty);
    expect(state.tasks.map((t) => t.title), ['My own task']);
  });

  test('native alarm schedule has one entry per ring', () {
    final now = DateTime(2026, 12, 23, 8);
    LifeDoc doc(String id, Map<String, Object?> data) => LifeDoc(
      id: id,
      collection: Collections.alarms,
      data: data,
      createdAt: now,
      updatedAt: now,
    );
    final entries = nativeAlarmEntries([
      doc('a', Alarm.toData(hour: 6, minute: 0, weekdays: const [1, 3])),
      doc('b', Alarm.toData(hour: 9, minute: 0, now: now)),
      doc('c', Alarm.toData(hour: 7, minute: 0, enabled: false)),
      doc(
        'd',
        Alarm.toData(hour: 5, minute: 0, weekdays: const [1, 2, 3, 4, 5, 6, 7]),
      ),
    ], now);
    expect(entries.map((e) => (e['alarmId'], e['weekday'])), [
      ('a', 1),
      ('a', 3),
      ('b', 0),
      ('d', 0),
    ]);
    expect(
      entries[2]['onceAt'],
      DateTime(2026, 12, 23, 9).millisecondsSinceEpoch,
    );
    expect(entries.every((e) => e['plain'] == true), isTrue);
    expect((entries.first['data']! as Map)['hour'], 6);
  });
}
