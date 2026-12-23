import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/calendar/agenda.dart';
import 'package:lifeos/features/calendar/calendar_screens.dart';
import 'package:lifeos/features/focus/focus_logic.dart';
import 'package:lifeos/features/focus/focus_screen.dart';
import 'package:lifeos/features/forms/quick_forms.dart';
import 'package:lifeos/features/habits/habit_logic.dart';
import 'package:lifeos/features/habits/habits_screens.dart';
import 'package:lifeos/features/more/record_lists.dart';
import 'package:lifeos/features/notes/notes_screens.dart';
import 'package:lifeos/features/search/search_screen.dart';
import 'package:lifeos/features/settings/settings_screen.dart';
import 'package:lifeos/features/subscriptions/subscription_detail.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.appState,
    required this.openFinance,
    required this.openTasks,
    super.key,
    this.auth,
    this.openMore,
  });

  final AppState appState;
  final AuthController? auth;
  final VoidCallback openFinance;
  final VoidCallback openTasks;
  final VoidCallback? openMore;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final now = DateTime.now();
        final greeting = switch (now.hour) {
          < 5 => 'Good night',
          < 12 => 'Good morning',
          < 17 => 'Good afternoon',
          _ => 'Good evening',
        };
        final name = auth?.user?.displayName?.trim().split(' ').first;
        final attention = attentionItems(appState, now);
        final upNext =
            appState.tasks.where((task) => !task.isCompleted).toList()
              ..sort((a, b) {
                final ad = a.dueAt, bd = b.dueAt;
                if (ad == null && bd == null) {
                  return b.createdAt.compareTo(a.createdAt);
                }
                if (ad == null) return 1;
                if (bd == null) return -1;
                return ad.compareTo(bd);
              });
        final renewals =
            appState.subscriptions.where((s) => s.isActive).toList()
              ..sort((a, b) => a.nextRenewal.compareTo(b.nextRenewal));
        final activeGoals = appState.goals
            .where((goal) => goal.status == GoalStatus.active)
            .toList();

        return LifeOSPage(
          eyebrow: DateFormat('EEEE, d MMMM').format(now),
          title: name == null || name.isEmpty ? greeting : '$greeting,\n$name',
          actions: [
            GlassIconButton(
              icon: Icons.search_rounded,
              tooltip: 'Search everything',
              onPressed: () =>
                  pushPage(context, SearchScreen(appState: appState)),
            ),
            if (auth != null)
              GlassIconButton(
                icon: Icons.settings_outlined,
                tooltip: 'Settings',
                onPressed: () => pushPage(
                  context,
                  SettingsScreen(appState: appState, auth: auth!),
                ),
              ),
          ],
          children: [
            const SizedBox(height: 14),
            _TodayHero(appState: appState, now: now, onTap: openTasks),
            if (attention.isNotEmpty) ...[
              const SizedBox(height: 12),
              GlassCard(
                onTap: () =>
                    pushPage(context, ReminderCenterScreen(appState: appState)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    const IconTile(
                      Icons.notifications_active_outlined,
                      color: LifeOSColors.amber,
                      size: 38,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${attention.length} '
                            '${attention.length == 1 ? 'thing needs' : 'things need'}'
                            ' attention',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            attention.take(2).map((a) => a.title).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ],
            const SectionHeader('Quick actions'),
            _QuickActions(appState: appState),
            _TodayHabits(appState: appState, now: now),
            SectionHeader(
              'Up next',
              action: upNext.isEmpty ? null : 'All tasks',
              onAction: openTasks,
            ),
            if (upNext.isEmpty)
              EmptyCard(
                icon: Icons.check_circle_outline_rounded,
                title: 'A clear day',
                message:
                    'Capture a task in seconds and LifeOS keeps it in order.',
                actionLabel: 'Add a task',
                onAction: () => pushPage(context, TaskForm(appState: appState)),
              )
            else
              GroupedCard(
                indent: 56,
                children: [
                  for (final task in upNext.take(4))
                    _TaskRow(task: task, appState: appState),
                ],
              ),
            SectionHeader(
              'This month',
              action: 'Details',
              onAction: openFinance,
            ),
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Spent',
                    value: Money.format(
                      appState.monthExpenseMinor,
                      currency: appState.defaultCurrency,
                    ),
                    icon: Icons.south_east_rounded,
                    accent: LifeOSColors.coral,
                    onTap: openFinance,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: MetricCard(
                    label: 'Income',
                    value: Money.format(
                      appState.monthIncomeMinor,
                      currency: appState.defaultCurrency,
                    ),
                    icon: Icons.north_east_rounded,
                    accent: LifeOSColors.mint,
                    onTap: openFinance,
                  ),
                ),
              ],
            ),
            if (activeGoals.isNotEmpty) ...[
              SectionHeader(
                'Goals',
                action: 'All goals',
                onAction: () =>
                    pushPage(context, GoalsListScreen(appState: appState)),
              ),
              GlassCard(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                child: Column(
                  children: [
                    for (final goal in activeGoals.take(3))
                      ProgressRow(
                        label: goal.title,
                        fraction: goal.progress,
                        trailing: '${(goal.progress * 100).round()}%',
                      ),
                  ],
                ),
              ),
            ],
            SectionHeader(
              'Renewals',
              action: renewals.isEmpty ? null : 'All',
              onAction: () => pushPage(
                context,
                SubscriptionsListScreen(appState: appState),
              ),
            ),
            if (renewals.isEmpty)
              EmptyCard(
                icon: Icons.autorenew_rounded,
                title: 'Never miss a renewal',
                message: 'Track every subscription and get reminded before it charges.',
                actionLabel: 'Add subscription',
                onAction: () =>
                    pushPage(context, SubscriptionForm(appState: appState)),
              )
            else
              GroupedCard(
                children: [
                  for (final subscription in renewals.take(3))
                    _RenewalRow(
                      subscription: subscription,
                      appState: appState,
                      now: now,
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _TodayHero extends StatelessWidget {
  const _TodayHero({
    required this.appState,
    required this.now,
    required this.onTap,
  });

  final AppState appState;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = dateOnly(now);
    final open = appState.tasks.where((t) => !t.isCompleted).toList();
    final dueToday = open
        .where((t) => t.dueAt != null && !dateOnly(t.dueAt!).isAfter(today))
        .length;
    final habits = appState
        .docs(Collections.habits)
        .map(Habit.new)
        .where((h) => !h.paused && h.isScheduledOn(now))
        .toList();
    final logs = appState.docs(Collections.habitLogs);
    final habitsDone = habits
        .where((h) => habitStats(h, logs, now).doneToday)
        .length;
    final focus = focusMinutesBetween(
      appState.docs(Collections.focusSessions).map(FocusSession.new).toList(),
      today,
      today.add(const Duration(days: 1)),
    );
    final spentToday = appState.financeEntries
        .where(
          (e) =>
              e.type == FinanceEntryType.expense &&
              dateOnly(e.occurredAt) == today,
        )
        .fold<int>(0, (sum, e) => sum + e.amountMinor);

    final headline = open.isEmpty
        ? 'Everything is done'
        : dueToday == 0
        ? '${open.length} open ${open.length == 1 ? 'task' : 'tasks'}'
        : '$dueToday due today';
    return GlassCard(
      color: theme.colorScheme.primary,
      radius: 28,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      child: Builder(
        builder: (context) {
          final t = Theme.of(context);
          final muted = t.colorScheme.onSurfaceVariant;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TODAY',
                          style: t.textTheme.labelSmall?.copyWith(
                            color: muted,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          headline,
                          style: t.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          habits.isEmpty
                              ? 'Build a habit to see your daily ring fill up.'
                              : '$habitsDone of ${habits.length} habits complete',
                          style: t.textTheme.bodySmall?.copyWith(color: muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ProgressRing(
                    fraction: habits.isEmpty ? 0 : habitsDone / habits.length,
                    size: 74,
                    stroke: 7,
                    color: t.colorScheme.onSurface,
                    child: Text(
                      habits.isEmpty
                          ? '–'
                          : '${(habitsDone * 100 / habits.length).round()}%',
                      style: t.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Divider(color: t.colorScheme.outlineVariant),
              const SizedBox(height: 14),
              Row(
                children: [
                  _HeroStat(label: 'Open', value: '${open.length}'),
                  _HeroStat(label: 'Focus', value: '${focus}m'),
                  _HeroStat(
                    label: 'Spent today',
                    value: Money.format(
                      spentToday,
                      currency: appState.defaultCurrency,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final actions = <(IconData, String, Widget Function())>[
      (
        Icons.receipt_long_outlined,
        'Expense',
        () => FinanceEntryForm(
          appState: appState,
          initialType: FinanceEntryType.expense,
        ),
      ),
      (
        Icons.check_circle_outline_rounded,
        'Task',
        () => TaskForm(appState: appState),
      ),
      (Icons.edit_note_rounded, 'Note', () => NoteEditor(appState: appState)),
      (Icons.timer_outlined, 'Focus', () => FocusScreen(appState: appState)),
    ];
    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Pressable(
              onTap: () => pushPage(context, actions[i].$3()),
              child: GlassCard(
                radius: 22,
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    Icon(actions[i].$1, size: 24),
                    const SizedBox(height: 8),
                    Text(
                      actions[i].$2,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TodayHabits extends StatelessWidget {
  const _TodayHabits({required this.appState, required this.now});

  final AppState appState;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final habits = appState
        .docs(Collections.habits)
        .map(Habit.new)
        .where((h) => !h.paused && h.isScheduledOn(now))
        .toList();
    if (habits.isEmpty) return const SizedBox.shrink();
    final logs = appState.docs(Collections.habitLogs);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Habits today',
          action: 'All',
          onAction: () => pushPage(context, HabitsScreen(appState: appState)),
        ),
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: habits.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final habit = habits[index];
              final stats = habitStats(habit, logs, now);
              final fraction = habit.target <= 0
                  ? 0.0
                  : stats.todayValue / habit.target;
              return SizedBox(
                width: 132,
                child: GlassCard(
                  color: stats.doneToday ? theme.colorScheme.primary : null,
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    if (stats.doneToday && habit.kind == HabitKind.yesNo) {
                      await logHabit(appState, habit, undo: true);
                    } else {
                      await logHabit(appState, habit);
                    }
                  },
                  onLongPress: stats.todayValue > 0
                      ? () => logHabit(appState, habit, undo: true)
                      : null,
                  padding: const EdgeInsets.all(14),
                  child: Builder(
                    builder: (context) {
                      final t = Theme.of(context);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ProgressRing(
                                fraction: fraction,
                                size: 30,
                                stroke: 3.5,
                                color: t.colorScheme.onSurface,
                                child: stats.doneToday
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: t.colorScheme.onSurface,
                                      )
                                    : null,
                              ),
                              const Spacer(),
                              if (stats.currentStreak > 0) ...[
                                Icon(
                                  Icons.local_fire_department_rounded,
                                  size: 15,
                                  color: t.colorScheme.onSurface,
                                ),
                                Text(
                                  '${stats.currentStreak}',
                                  style: t.textTheme.labelMedium,
                                ),
                              ],
                            ],
                          ),
                          const Spacer(),
                          Text(
                            habit.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.titleSmall,
                          ),
                          Text(
                            habit.kind == HabitKind.count
                                ? '${_qty(stats.todayValue)}/${_qty(habit.target)} ${habit.unit}'
                                : stats.doneToday
                                ? 'Done'
                                : 'Tap to check in',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.bodySmall?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _qty(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.appState});

  final LifeTask task;
  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final due = task.dueAt;
    final overdue =
        due != null && dateOnly(due).isBefore(dateOnly(DateTime.now()));
    return ListTile(
      minTileHeight: 60,
      leading: Checkbox(
        value: task.isCompleted,
        onChanged: (_) {
          HapticFeedback.lightImpact();
          appState.toggleTask(task);
        },
      ),
      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: task.kind == TaskKind.academic
          ? Text(task.subject?.isNotEmpty == true ? task.subject! : 'Academic')
          : null,
      trailing: due == null
          ? null
          : StatusPill(
              _relativeDay(due),
              color: overdue ? LifeOSColors.coral : null,
            ),
      textColor: theme.colorScheme.onSurface,
    );
  }
}

class _RenewalRow extends StatelessWidget {
  const _RenewalRow({
    required this.subscription,
    required this.appState,
    required this.now,
  });

  final SubscriptionRecord subscription;
  final AppState appState;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final days = dateOnly(subscription.nextRenewal)
        .difference(dateOnly(now))
        .inDays;
    return ListTile(
      minTileHeight: 64,
      onTap: () => pushPage(
        context,
        SubscriptionDetailScreen(
          appState: appState,
          subscriptionId: subscription.id,
        ),
      ),
      leading: _Monogram(subscription.serviceName),
      title: Text(subscription.serviceName),
      subtitle: Text(
        days < 0
            ? 'Overdue since ${DateFormat('d MMM').format(subscription.nextRenewal)}'
            : days == 0
            ? 'Renews today'
            : 'In $days ${days == 1 ? 'day' : 'days'} · '
                  '${DateFormat('d MMM').format(subscription.nextRenewal)}',
      ),
      trailing: Text(
        subscription.priceMinor == null
            ? '—'
            : Money.format(
                subscription.priceMinor!,
                currency: subscription.currency,
              ),
      ),
    );
  }
}

/// A letter tile for services and people without a logo.
class _Monogram extends StatelessWidget {
  const _Monogram(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Monogram(name);
}

String _relativeDay(DateTime date) {
  final days = dateOnly(date).difference(dateOnly(DateTime.now())).inDays;
  return switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    _ when days < 0 => '${-days}d late',
    _ when days < 7 => DateFormat('EEE').format(date),
    _ => DateFormat('d MMM').format(date),
  };
}
