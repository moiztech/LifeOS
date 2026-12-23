import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';

void main() {
  // Wednesday 23 December 2026, 08:00.
  final now = DateTime(2026, 12, 23, 8);

  test('next alarm time is strictly in the future', () {
    expect(nextAlarmTime(9, 0, now, const []), DateTime(2026, 12, 23, 9));
    expect(nextAlarmTime(8, 0, now, const []), DateTime(2026, 12, 24, 8));
    expect(nextAlarmTime(7, 30, now, const []), DateTime(2026, 12, 24, 7, 30));
  });

  test('weekday alarms skip to the next chosen day', () {
    // Monday only: next Monday is 28 December.
    expect(nextAlarmTime(6, 0, now, const [1]), DateTime(2026, 12, 28, 6));
    // Wednesday later today still counts.
    expect(nextAlarmTime(20, 0, now, const [3]), DateTime(2026, 12, 23, 20));
    // Wednesday earlier today rolls a full week.
    expect(nextAlarmTime(6, 0, now, const [3]), DateTime(2026, 12, 30, 6));
  });

  test('repeat labels read naturally', () {
    expect(describeRepeat(const []), 'Once');
    expect(describeRepeat(const [1, 2, 3, 4, 5]), 'Weekdays');
    expect(describeRepeat(const [6, 7]), 'Weekends');
    expect(describeRepeat(const [1, 2, 3, 4, 5, 6, 7]), 'Every day');
    expect(describeRepeat(const [5, 1]), 'Mon, Fri');
  });

  test('one-time alarms turn off once they have rung', () {
    final data = Alarm.toData(hour: 9, minute: 0, now: now);
    final alarm = Alarm(
      LifeDoc(
        id: 'a',
        collection: Collections.alarms,
        data: data,
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(alarm.isActive(now), isTrue);
    expect(alarm.nextRing(now), DateTime(2026, 12, 23, 9));
    expect(alarm.isActive(DateTime(2026, 12, 23, 9, 1)), isFalse);
    expect(() => Alarm.toData(hour: 24, minute: 0), throwsArgumentError);
  });

  test('countdown text', () {
    expect(
      describeCountdown(DateTime(2026, 12, 23, 15, 30), now),
      'Rings in 7 h 30 min',
    );
    expect(
      describeCountdown(DateTime(2026, 12, 23, 8, 20), now),
      'Rings in 20 min',
    );
  });
}
