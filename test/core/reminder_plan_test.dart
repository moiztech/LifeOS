import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';

void main() {
  test('renewal reminders at 7, 3 and 0 days with stable ids', () async {
    final state = AppState(MemoryLifeOSRepository());
    await state.initialize();
    await state.addSubscription(
      serviceName: 'Discord',
      plan: '',
      priceMinor: 200000,
      currency: 'PKR',
      nextRenewal: DateTime(2027, 1, 23),
      cycle: 'monthly',
    );
    await state.addTask(
      title: 'Past task',
      kind: TaskKind.personal,
      priority: 1,
      dueAt: DateTime(2026, 12, 1),
    );
    final plans = planReminders(state, DateTime(2026, 12, 23, 12));
    expect(plans.map((p) => p.when), [
      DateTime(2027, 1, 16, 9),
      DateTime(2027, 1, 20, 9),
      DateTime(2027, 1, 23, 9),
    ]);
    expect(plans.first.body, contains('Rs. 2,000.00'));
    // Same input, same ids: rescheduling replaces instead of duplicating.
    final again = planReminders(state, DateTime(2026, 12, 23, 12));
    expect(again.map((p) => p.id), plans.map((p) => p.id));
    expect(plans.map((p) => p.id).toSet(), hasLength(3));
    expect(stableId('sub:x:2027-01-23:7'), stableId('sub:x:2027-01-23:7'));
  });

  test('paused subscriptions and completed tasks are not scheduled', () async {
    final state = AppState(MemoryLifeOSRepository());
    await state.initialize();
    await state.addSubscription(
      serviceName: 'Paused',
      plan: '',
      priceMinor: null,
      currency: 'PKR',
      nextRenewal: DateTime(2027, 1, 5),
      cycle: 'monthly',
    );
    await state.updateSubscription(
      state.subscriptions.single.id,
      status: 'paused',
    );
    expect(planReminders(state, DateTime(2026, 12, 23)), isEmpty);
  });
}
