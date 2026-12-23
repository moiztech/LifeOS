import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';

enum HabitKind { yesNo, count }

class Habit {
  const Habit(this.doc);

  final LifeDoc doc;

  String get id => doc.id;
  String get name => doc.text('name');
  HabitKind get kind =>
      doc.str('kind') == 'count' ? HabitKind.count : HabitKind.yesNo;

  /// Daily target: 1 for yes/no habits, a quantity for count habits.
  double get target =>
      kind == HabitKind.yesNo ? 1 : (doc.number('target') ?? 1);
  String get unit => doc.text('unit');

  /// ISO weekdays (1 = Monday). Empty means every day.
  List<int> get weekdays =>
      doc.list('weekdays').map((day) => (day! as num).toInt()).toList();
  DateTime get startDate => dateOnly(doc.date('startDate') ?? doc.createdAt);
  bool get paused => doc.flag('paused');
  String? get goalId => doc.str('goalId');

  bool isScheduledOn(DateTime day) {
    final date = dateOnly(day);
    if (date.isBefore(startDate)) return false;
    return weekdays.isEmpty || weekdays.contains(date.weekday);
  }

  static Map<String, Object?> toData({
    required String name,
    HabitKind kind = HabitKind.yesNo,
    double target = 1,
    String unit = '',
    List<int> weekdays = const [],
    DateTime? startDate,
    bool paused = false,
    String? goalId,
  }) => {
    'name': name.trim(),
    'kind': kind.name,
    'target': target,
    'unit': unit.trim(),
    'weekdays': weekdays,
    'startDate': dateOnly(startDate ?? DateTime.now()).millisecondsSinceEpoch,
    'paused': paused,
    'goalId': goalId,
  };
}

/// Logged quantity per day key for one habit.
Map<String, double> habitTotals(String habitId, List<LifeDoc> logs) {
  final totals = <String, double>{};
  for (final log in logs) {
    if (log.str('habitId') != habitId) continue;
    final day = log.text('day');
    totals[day] = (totals[day] ?? 0) + (log.number('value') ?? 0);
  }
  return totals;
}

class HabitStats {
  const HabitStats({
    required this.currentStreak,
    required this.longestStreak,
    required this.consistency,
    required this.doneToday,
    required this.todayValue,
  });

  final int currentStreak;
  final int longestStreak;

  /// Completed share of scheduled days in the last 30 days; null if none.
  final double? consistency;
  final bool doneToday;
  final double todayValue;
}

/// Streaks count scheduled opportunities only: rest days neither extend nor
/// break a streak, and today is not a miss until the day is over (spec 15.1).
HabitStats habitStats(Habit habit, List<LifeDoc> logs, DateTime now) {
  final totals = habitTotals(habit.id, logs);
  bool done(DateTime day) => (totals[dayKey(day)] ?? 0) >= habit.target;
  final today = dateOnly(now);

  var current = 0;
  var cursor = today;
  if (habit.isScheduledOn(today) && !done(today)) {
    cursor = today.subtract(const Duration(days: 1));
  }
  for (var i = 0; i < 3650 && !cursor.isBefore(habit.startDate); i++) {
    if (habit.isScheduledOn(cursor)) {
      if (!done(cursor)) break;
      current++;
    }
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }

  var longest = 0, run = 0;
  for (
    var day = habit.startDate;
    !day.isAfter(today);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    if (!habit.isScheduledOn(day)) continue;
    if (done(day)) {
      run++;
      if (run > longest) longest = run;
    } else if (day != today) {
      run = 0;
    }
  }

  var scheduled = 0, completed = 0;
  for (var offset = 0; offset < 30; offset++) {
    final day = DateTime(today.year, today.month, today.day - offset);
    if (!habit.isScheduledOn(day)) continue;
    if (day == today && !done(day)) continue;
    scheduled++;
    if (done(day)) completed++;
  }

  return HabitStats(
    currentStreak: current,
    longestStreak: longest,
    consistency: scheduled == 0 ? null : completed / scheduled,
    doneToday: done(today),
    todayValue: totals[dayKey(today)] ?? 0,
  );
}
