import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/finance/finance_forms.dart';
import 'package:lifeos/features/forms/quick_forms.dart';
import 'package:lifeos/features/subscriptions/subscription_detail.dart';

String _number(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(1);

Widget _noMatches(BuildContext context) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 28),
  child: Text(
    'Nothing matches',
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  ),
);

// ---------------------------------------------------------------- Goals

enum _GoalFilter { all, active, achieved, paused }

enum _GoalSort { progress, deadline, name }

class GoalsListScreen extends StatefulWidget {
  const GoalsListScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<GoalsListScreen> createState() => _GoalsListScreenState();
}

class _GoalsListScreenState extends State<GoalsListScreen> {
  String _query = '';
  _GoalFilter _filter = _GoalFilter.active;
  _GoalSort _sort = _GoalSort.progress;

  AppState get appState => widget.appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Goals')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => pushPage(context, GoalForm(appState: appState)),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New goal'),
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final q = _query.trim().toLowerCase();
          final goals =
              appState.goals
                  .where(
                    (g) => switch (_filter) {
                      _GoalFilter.all => true,
                      _GoalFilter.active => g.status == GoalStatus.active,
                      _GoalFilter.achieved =>
                        g.status == GoalStatus.achieved || g.progress >= 1,
                      _GoalFilter.paused => g.status == GoalStatus.paused,
                    },
                  )
                  .where(
                    (g) =>
                        q.isEmpty ||
                        g.title.toLowerCase().contains(q) ||
                        g.category.toLowerCase().contains(q),
                  )
                  .toList()
                ..sort(
                  (a, b) => switch (_sort) {
                    _GoalSort.progress => b.progress.compareTo(a.progress),
                    _GoalSort.deadline =>
                      (a.targetDate ?? DateTime(9999)).compareTo(
                        b.targetDate ?? DateTime(9999),
                      ),
                    _GoalSort.name => a.title.toLowerCase().compareTo(
                      b.title.toLowerCase(),
                    ),
                  },
                );
          final avg = appState.goals.isEmpty
              ? 0.0
              : appState.goals.fold<double>(0, (s, g) => s + g.progress) /
                    appState.goals.length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
            children: [
              if (appState.goals.isEmpty)
                EmptyCard(
                  icon: Icons.flag_outlined,
                  title: 'Turn intentions into results',
                  message: 'Set a measurable target, log progress, and watch the ring close.',
                  actionLabel: 'Create goal',
                  onAction: () =>
                      pushPage(context, GoalForm(appState: appState)),
                )
              else ...[
                GlassCard(
                  color: Theme.of(context).colorScheme.primary,
                  radius: 28,
                  padding: const EdgeInsets.all(20),
                  child: Builder(
                    builder: (context) {
                      final t = Theme.of(context);
                      return Row(
                        children: [
                          ProgressRing(
                            fraction: avg,
                            size: 70,
                            stroke: 7,
                            color: t.colorScheme.onSurface,
                            child: Text(
                              '${(avg * 100).round()}%',
                              style: t.textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Overall progress',
                                  style: t.textTheme.titleMedium,
                                ),
                                Text(
                                  '${appState.goals.where((g) => g.progress >= 1).length} of '
                                  '${appState.goals.length} goals reached',
                                  style: t.textTheme.bodySmall?.copyWith(
                                    color: t.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                ListToolbar<_GoalFilter, _GoalSort>(
                  hint: 'Search goals',
                  onSearch: (v) => setState(() => _query = v),
                  filters: const [
                    Choice(_GoalFilter.active, 'Active'),
                    Choice(_GoalFilter.achieved, 'Achieved'),
                    Choice(_GoalFilter.paused, 'Paused'),
                    Choice(_GoalFilter.all, 'All'),
                  ],
                  filter: _filter,
                  onFilter: (v) => setState(() => _filter = v),
                  sorts: const [
                    Choice(_GoalSort.progress, 'Progress'),
                    Choice(_GoalSort.deadline, 'Target date'),
                    Choice(_GoalSort.name, 'Name'),
                  ],
                  sort: _sort,
                  onSort: (v) => setState(() => _sort = v),
                ),
                if (goals.isEmpty) _noMatches(context),
                for (final goal in goals) ...[
                  SwipeToDelete(
                    itemKey: goal.id,
                    confirmTitle: 'Delete "${goal.title}"?',
                    confirmMessage: 'Its progress history is removed.',
                    onDelete: () =>
                        appState.deleteRecord(RecordTable.goals, goal.id),
                    child: _GoalCard(
                      goal: goal,
                      onTap: () => _logProgress(context, goal),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _logProgress(BuildContext context, LifeGoal goal) async {
    final value = await showDialog<double>(
      context: context,
      builder: (context) => ControllerScope(
        initialTexts: [_number(goal.currentValue)],
        builder: (context, controllers) {
          final controller = controllers[0];
          return AlertDialog(
            title: Text('Update ${goal.title}'),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Current value (${goal.unit})',
                helperText: 'Target ${_number(goal.targetValue)}',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final parsed = double.tryParse(controller.text.trim());
                  if (parsed != null && parsed >= 0) {
                    Navigator.pop(context, parsed);
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (value == null) return;
    await appState.updateGoalProgress(goal.id, value);
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal, required this.onTap});

  final LifeGoal goal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final target = goal.targetDate;
    final daysLeft = target == null
        ? null
        : dateOnly(target).difference(dateOnly(DateTime.now())).inDays;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          ProgressRing(
            fraction: goal.progress,
            size: 58,
            stroke: 6,
            color: goal.progress >= 1 ? LifeOSColors.mint : null,
            child: Text(
              '${(goal.progress * 100).round()}%',
              style: t.textTheme.labelLarge,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(goal.title, style: t.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  '${_number(goal.currentValue)} of '
                  '${_number(goal.targetValue)} ${goal.unit}'
                  '${goal.category.isEmpty ? '' : ' · ${goal.category}'}',
                  style: t.textTheme.bodySmall,
                ),
                if (daysLeft != null) ...[
                  const SizedBox(height: 8),
                  StatusPill(
                    daysLeft < 0
                        ? 'Target passed'
                        : daysLeft == 0
                        ? 'Due today'
                        : '$daysLeft days left',
                    icon: Icons.event_rounded,
                    color: daysLeft < 0 && goal.progress < 1
                        ? LifeOSColors.coral
                        : null,
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- People

enum _PeopleSort { name, birthday }

int? _daysToBirthday(DateTime? birthday, DateTime now) {
  if (birthday == null) return null;
  final today = dateOnly(now);
  var next = DateTime(today.year, birthday.month, birthday.day);
  if (next.isBefore(today)) {
    next = DateTime(today.year + 1, birthday.month, birthday.day);
  }
  return next.difference(today).inDays;
}

class PeopleListScreen extends StatefulWidget {
  const PeopleListScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<PeopleListScreen> createState() => _PeopleListScreenState();
}

class _PeopleListScreenState extends State<PeopleListScreen> {
  String _query = '';
  String _relation = 'All';
  _PeopleSort _sort = _PeopleSort.name;

  AppState get appState => widget.appState;

  void _openPerson(BuildContext context, PersonProfile person) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Monogram(person.name, size: 64, round: true)),
              const SizedBox(height: 10),
              Text(
                person.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                [
                  if (person.relationship.isNotEmpty) person.relationship,
                  if (person.birthday != null)
                    'Birthday ${DateFormat('d MMMM').format(person.birthday!)}',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              GroupedCard(
                indent: 56,
                children: [
                  ListTile(
                    leading: const Icon(Icons.handshake_outlined),
                    title: const Text('Record money lent or borrowed'),
                    onTap: () {
                      Navigator.pop(sheet);
                      pushPage(
                        context,
                        DebtForm(appState: appState, person: person),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.copy_rounded),
                    title: const Text('Copy name'),
                    onTap: () {
                      Navigator.pop(sheet);
                      copyToClipboard(context, person.name, label: 'Name');
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: LifeOSColors.coral,
                    ),
                    title: const Text(
                      'Delete',
                      style: TextStyle(color: LifeOSColors.coral),
                    ),
                    onTap: () async {
                      Navigator.pop(sheet);
                      if (await confirmAction(
                        context,
                        title: 'Delete ${person.name}?',
                        message: 'Lent and borrowed records keep their name and balances.',
                      )) {
                        await appState.deleteRecord(
                          RecordTable.people,
                          person.id,
                        );
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('People')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => pushPage(context, PersonForm(appState: appState)),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add person'),
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final now = DateTime.now();
          final relations = {
            for (final p in appState.people)
              if (p.relationship.isNotEmpty) p.relationship,
          }.toList()..sort();
          final q = _query.trim().toLowerCase();
          final people =
              appState.people
                  .where(
                    (p) => _relation == 'All' || p.relationship == _relation,
                  )
                  .where(
                    (p) =>
                        q.isEmpty ||
                        p.name.toLowerCase().contains(q) ||
                        p.relationship.toLowerCase().contains(q),
                  )
                  .toList()
                ..sort(
                  (a, b) => switch (_sort) {
                    _PeopleSort.name => a.name.toLowerCase().compareTo(
                      b.name.toLowerCase(),
                    ),
                    _PeopleSort.birthday =>
                      (_daysToBirthday(a.birthday, now) ?? 999).compareTo(
                        _daysToBirthday(b.birthday, now) ?? 999,
                      ),
                  },
                );
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
            children: [
              if (appState.people.isEmpty)
                EmptyCard(
                  icon: Icons.people_outline_rounded,
                  title: 'Keep your people close',
                  message: 'Save birthdays and track money lent or borrowed with each person.',
                  actionLabel: 'Add a person',
                  onAction: () =>
                      pushPage(context, PersonForm(appState: appState)),
                )
              else ...[
                ListToolbar<String, _PeopleSort>(
                  hint: 'Search people',
                  onSearch: (v) => setState(() => _query = v),
                  filters: [
                    const Choice('All', 'All'),
                    for (final r in relations) Choice(r, r),
                  ],
                  filter: relations.contains(_relation) ? _relation : 'All',
                  onFilter: (v) => setState(() => _relation = v),
                  sorts: const [
                    Choice(_PeopleSort.name, 'Name'),
                    Choice(_PeopleSort.birthday, 'Next birthday'),
                  ],
                  sort: _sort,
                  onSort: (v) => setState(() => _sort = v),
                ),
                if (people.isEmpty)
                  _noMatches(context)
                else
                  GlassCard(
                    child: Column(
                      children: [
                        for (final (i, person) in people.indexed) ...[
                          if (i > 0) const Divider(indent: 72),
                          Builder(
                            builder: (context) {
                              final days = _daysToBirthday(
                                person.birthday,
                                now,
                              );
                              return ListTile(
                                minTileHeight: 68,
                                onTap: () => _openPerson(context, person),
                                leading: Monogram(
                                  person.name,
                                  size: 42,
                                  round: true,
                                ),
                                title: Text(person.name),
                                subtitle: Text(
                                  person.relationship.isEmpty
                                      ? 'Contact'
                                      : person.relationship,
                                ),
                                trailing: days == null
                                    ? const Icon(Icons.chevron_right_rounded)
                                    : StatusPill(
                                        days == 0
                                            ? 'Birthday today'
                                            : days == 1
                                            ? 'Tomorrow'
                                            : days <= 30
                                            ? 'in $days days'
                                            : DateFormat('d MMM')
                                                  .format(person.birthday!),
                                        icon: Icons.cake_outlined,
                                        color: days <= 7
                                            ? LifeOSColors.amber
                                            : null,
                                      ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------- Subscriptions

enum _SubFilter { active, paused, cancelled, all }

enum _SubSort { renewal, price, name }

class SubscriptionsListScreen extends StatefulWidget {
  const SubscriptionsListScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<SubscriptionsListScreen> createState() =>
      _SubscriptionsListScreenState();
}

class _SubscriptionsListScreenState extends State<SubscriptionsListScreen> {
  String _query = '';
  _SubFilter _filter = _SubFilter.active;
  _SubSort _sort = _SubSort.renewal;

  AppState get appState => widget.appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Subscriptions')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            pushPage(context, SubscriptionForm(appState: appState)),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final now = DateTime.now();
          final currency = appState.defaultCurrency;
          final active = appState.subscriptions.where(
            (s) => s.isActive && s.priceMinor != null && s.currency == currency,
          );
          final monthly = active
              .fold<double>(
                0,
                (sum, s) =>
                    sum + (monthlyEquivalent(s.priceMinor!, s.cycle) ?? 0),
              )
              .round();
          final q = _query.trim().toLowerCase();
          final subs =
              appState.subscriptions
                  .where(
                    (s) => switch (_filter) {
                      _SubFilter.all => true,
                      _SubFilter.active => s.isActive || s.status == 'renewed',
                      _SubFilter.paused => s.status == 'paused',
                      _SubFilter.cancelled => s.status == 'cancelled',
                    },
                  )
                  .where(
                    (s) =>
                        q.isEmpty ||
                        s.serviceName.toLowerCase().contains(q) ||
                        s.plan.toLowerCase().contains(q),
                  )
                  .toList()
                ..sort(
                  (a, b) => switch (_sort) {
                    _SubSort.renewal => a.nextRenewal.compareTo(b.nextRenewal),
                    _SubSort.price => (b.priceMinor ?? 0).compareTo(
                      a.priceMinor ?? 0,
                    ),
                    _SubSort.name => a.serviceName.toLowerCase().compareTo(
                      b.serviceName.toLowerCase(),
                    ),
                  },
                );
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
            children: [
              GlassCard(
                color: Theme.of(context).colorScheme.primary,
                radius: 28,
                padding: const EdgeInsets.all(22),
                child: Builder(
                  builder: (context) {
                    final t = Theme.of(context);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MONTHLY COMMITMENT',
                          style: t.textTheme.labelSmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                            letterSpacing: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          Money.format(monthly, currency: currency),
                          style: t.textTheme.displaySmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${Money.format(monthly * 12, currency: currency)} a year · '
                          '${active.length} active',
                          style: t.textTheme.bodySmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              if (appState.subscriptions.isEmpty)
                EmptyCard(
                  icon: Icons.autorenew_rounded,
                  title: 'Never miss a renewal',
                  message: 'Add a service once. LifeOS reminds you before each charge and tracks what you pay.',
                  actionLabel: 'Add subscription',
                  onAction: () =>
                      pushPage(context, SubscriptionForm(appState: appState)),
                )
              else ...[
                ListToolbar<_SubFilter, _SubSort>(
                  hint: 'Search subscriptions',
                  onSearch: (v) => setState(() => _query = v),
                  filters: const [
                    Choice(_SubFilter.active, 'Active'),
                    Choice(_SubFilter.paused, 'Paused'),
                    Choice(_SubFilter.cancelled, 'Cancelled'),
                    Choice(_SubFilter.all, 'All'),
                  ],
                  filter: _filter,
                  onFilter: (v) => setState(() => _filter = v),
                  sorts: const [
                    Choice(_SubSort.renewal, 'Next renewal'),
                    Choice(_SubSort.price, 'Price'),
                    Choice(_SubSort.name, 'Name'),
                  ],
                  sort: _sort,
                  onSort: (v) => setState(() => _sort = v),
                ),
                if (subs.isEmpty)
                  _noMatches(context)
                else
                  GlassCard(
                    child: Column(
                      children: [
                        for (final (i, s) in subs.indexed) ...[
                          if (i > 0) const Divider(indent: 72),
                          ListTile(
                            minTileHeight: 72,
                            onTap: () => pushPage(
                              context,
                              SubscriptionDetailScreen(
                                appState: appState,
                                subscriptionId: s.id,
                              ),
                            ),
                            leading: Monogram(s.serviceName, size: 42),
                            title: Text(s.serviceName),
                            subtitle: Text(
                              '${s.plan.isEmpty ? s.cycle : s.plan} · '
                              '${DateFormat('d MMM yyyy').format(s.nextRenewal)}',
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  s.priceMinor == null
                                      ? '—'
                                      : Money.format(
                                          s.priceMinor!,
                                          currency: s.currency,
                                        ),
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                                const SizedBox(height: 4),
                                Builder(
                                  builder: (context) {
                                    final label = subscriptionStatusLabel(
                                      s,
                                      now,
                                    );
                                    return StatusPill(
                                      label,
                                      color: switch (label) {
                                        'Overdue' => LifeOSColors.coral,
                                        'Due today' ||
                                        'Upcoming' => LifeOSColors.amber,
                                        'Paid' => LifeOSColors.mint,
                                        _ => null,
                                      },
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
