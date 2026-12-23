import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/features/education/education_logic.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/habits/habit_logic.dart';

enum AgendaKind { task, academic, renewal, birthday, goal, debt, assessment }

/// A dated projection of an authoritative record. The calendar, dashboard and
/// reminder center all read these; none of them stores a copy (spec 18.4).
class AgendaItem {
  const AgendaItem({
    required this.date,
    required this.title,
    required this.kind,
    this.subtitle = '',
    this.sourceId,
  });

  final DateTime date;
  final String title;
  final String subtitle;
  final AgendaKind kind;
  final String? sourceId;

  IconData get icon => switch (kind) {
    AgendaKind.task => Icons.check_circle_outline_rounded,
    AgendaKind.academic => Icons.school_outlined,
    AgendaKind.renewal => Icons.autorenew_rounded,
    AgendaKind.birthday => Icons.cake_outlined,
    AgendaKind.goal => Icons.flag_outlined,
    AgendaKind.debt => Icons.handshake_outlined,
    AgendaKind.assessment => Icons.grade_outlined,
  };

  String get label => switch (kind) {
    AgendaKind.task => 'Task',
    AgendaKind.academic => 'Academic',
    AgendaKind.renewal => 'Expected renewal',
    AgendaKind.birthday => 'Birthday',
    AgendaKind.goal => 'Goal target',
    AgendaKind.debt => 'Repayment due',
    AgendaKind.assessment => 'Assessment',
  };
}

/// Items dated within [start, end), sorted by date.
List<AgendaItem> agendaBetween(AppState s, DateTime start, DateTime end) {
  bool inRange(DateTime d) => !d.isBefore(start) && d.isBefore(end);
  final items = <AgendaItem>[];
  for (final task in s.tasks) {
    final due = task.dueAt;
    if (due == null || task.isCompleted || !inRange(due)) continue;
    items.add(
      AgendaItem(
        date: due,
        title: task.title,
        subtitle: task.subject ?? '',
        kind: task.kind == TaskKind.academic
            ? AgendaKind.academic
            : AgendaKind.task,
        sourceId: task.id,
      ),
    );
  }
  for (final sub in s.subscriptions) {
    if (!sub.isActive) continue;
    // Project future occurrences too, so the calendar shows the schedule.
    var date = sub.nextRenewal;
    for (var i = 0; i < 24 && date.isBefore(end); i++) {
      if (inRange(date)) {
        items.add(
          AgendaItem(
            date: date,
            title: sub.serviceName,
            subtitle: sub.priceMinor == null
                ? 'Price unknown'
                : Money.format(sub.priceMinor!, currency: sub.currency),
            kind: AgendaKind.renewal,
            sourceId: sub.id,
          ),
        );
      }
      final next = advanceRenewal(date, sub.cycle, sub.anchorDay);
      if (next == null) break;
      date = next;
    }
  }
  for (final person in s.people) {
    final birthday = person.birthday;
    if (birthday == null) continue;
    for (var year = start.year; year <= end.year; year++) {
      // 29 Feb birthdays fall on 28 Feb in common years.
      final day =
          birthday.month == 2 &&
              birthday.day == 29 &&
              DateTime(year, 3, 0).day == 28
          ? 28
          : birthday.day;
      final date = DateTime(year, birthday.month, day);
      if (inRange(date)) {
        items.add(
          AgendaItem(
            date: date,
            title: person.name,
            subtitle: person.relationship,
            kind: AgendaKind.birthday,
            sourceId: person.id,
          ),
        );
      }
    }
  }
  for (final goal in s.goals) {
    final target = goal.targetDate;
    if (target == null ||
        goal.status == GoalStatus.achieved ||
        !inRange(target)) {
      continue;
    }
    items.add(
      AgendaItem(
        date: target,
        title: goal.title,
        subtitle: '${(goal.progress * 100).round()}% done',
        kind: AgendaKind.goal,
        sourceId: goal.id,
      ),
    );
  }
  for (final doc in s.docs(Collections.debts)) {
    final debt = Debt(doc);
    final due = debt.dueAt;
    if (due == null || debt.isSettled || !inRange(due)) continue;
    items.add(
      AgendaItem(
        date: due,
        title: debt.direction == DebtDirection.lent
            ? '${debt.personName} repays you'
            : 'Repay ${debt.personName}',
        subtitle: Money.format(debt.outstandingMinor, currency: debt.currency),
        kind: AgendaKind.debt,
        sourceId: debt.id,
      ),
    );
  }
  final subjectNames = {
    for (final d in s.docs(Collections.subjects)) d.id: d.text('name'),
  };
  for (final doc in s.docs(Collections.assessments)) {
    final a = Assessment(doc);
    final date = a.date;
    if (date == null || a.isGraded || !inRange(date)) continue;
    items.add(
      AgendaItem(
        date: date,
        title: a.title,
        subtitle: subjectNames[a.subjectId] ?? '',
        kind: AgendaKind.assessment,
        sourceId: a.subjectId,
      ),
    );
  }
  items.sort((a, b) => a.date.compareTo(b.date));
  return items;
}

enum AttentionLevel { overdue, today, soon, info }

class AttentionItem {
  const AttentionItem(this.title, this.detail, this.level, this.icon);

  final String title;
  final String detail;
  final AttentionLevel level;
  final IconData icon;
}

/// The in-app reminder center: everything that needs attention, derived from
/// records. Items stay until resolved, even if a notification was missed or
/// notifications are disabled (spec 5.5 step 7, 11.2).
List<AttentionItem> attentionItems(AppState s, DateTime now) {
  final today = dateOnly(now);
  final tomorrow = today.add(const Duration(days: 1));
  final week = today.add(const Duration(days: 8));
  final items = <AttentionItem>[];
  AttentionLevel level(DateTime d) => d.isBefore(today)
      ? AttentionLevel.overdue
      : d.isBefore(tomorrow)
      ? AttentionLevel.today
      : AttentionLevel.soon;

  for (final task in s.tasks) {
    final due = task.dueAt;
    if (task.isCompleted ||
        due == null ||
        !due.isBefore(tomorrow.add(const Duration(days: 1)))) {
      continue;
    }
    items.add(
      AttentionItem(
        task.title,
        task.isOverdue ? 'Overdue task' : 'Task due',
        level(due),
        Icons.check_circle_outline_rounded,
      ),
    );
  }
  for (final sub in s.subscriptions) {
    if (!sub.isActive || !sub.nextRenewal.isBefore(week)) continue;
    final days = dateOnly(sub.nextRenewal).difference(today).inDays;
    items.add(
      AttentionItem(
        sub.serviceName,
        days < 0
            ? 'Renewal was due ${-days} day(s) ago. Record payment, skip or change the date.'
            : days == 0
            ? 'Renews today'
            : 'Renews in $days day(s)',
        level(sub.nextRenewal),
        Icons.autorenew_rounded,
      ),
    );
  }
  for (final item in agendaBetween(s, today, week)) {
    if (item.kind == AgendaKind.birthday) {
      final days = dateOnly(item.date).difference(today).inDays;
      items.add(
        AttentionItem(
          "${item.title}'s birthday",
          days == 0 ? 'Today' : 'In $days day(s)',
          level(item.date),
          Icons.cake_outlined,
        ),
      );
    }
    if (item.kind == AgendaKind.assessment) {
      items.add(
        AttentionItem(
          item.title,
          '${item.subtitle} assessment',
          level(item.date),
          Icons.grade_outlined,
        ),
      );
    }
  }
  for (final doc in s.docs(Collections.debts)) {
    final debt = Debt(doc);
    final due = debt.dueAt;
    if (debt.isSettled || due == null || !due.isBefore(week)) continue;
    items.add(
      AttentionItem(
        debt.direction == DebtDirection.lent
            ? '${debt.personName} owes you'
            : 'You owe ${debt.personName}',
        Money.format(debt.outstandingMinor, currency: debt.currency),
        level(due),
        Icons.handshake_outlined,
      ),
    );
  }
  for (final doc in s.docs(Collections.budgets)) {
    final budget = Budget(doc);
    final status = budgetStatus(budget, s.financeEntries, now);
    if ((status.threshold ?? 0) < 90) continue;
    items.add(
      AttentionItem(
        '${budget.name} budget',
        status.isOver ? 'Over the limit' : '${status.threshold}% used',
        AttentionLevel.info,
        Icons.pie_chart_outline_rounded,
      ),
    );
  }
  final attendance = s.docs(Collections.attendance);
  for (final doc in s.docs(Collections.subjects)) {
    final subject = Subject(doc);
    final summary = summarizeAttendance(subject, attendance);
    if (!summary.belowRequirement) continue;
    items.add(
      AttentionItem(
        subject.name,
        'Attendance ${summary.percent!.toStringAsFixed(0)}%, below ${subject.attendanceRequired}%',
        AttentionLevel.info,
        Icons.school_outlined,
      ),
    );
  }
  final logs = s.docs(Collections.habitLogs);
  final pending = s
      .docs(Collections.habits)
      .map(Habit.new)
      .where(
        (h) =>
            !h.paused &&
            h.isScheduledOn(now) &&
            !habitStats(h, logs, now).doneToday,
      )
      .length;
  if (pending > 0) {
    items.add(
      AttentionItem(
        'Habits',
        '$pending still open today',
        AttentionLevel.today,
        Icons.loop_rounded,
      ),
    );
  }
  items.sort((a, b) => a.level.index.compareTo(b.level.index));
  return items;
}
