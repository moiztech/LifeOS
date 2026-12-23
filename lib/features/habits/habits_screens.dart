import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/forms/quick_forms.dart';
import 'package:lifeos/features/habits/habit_logic.dart';

const _weekdayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

String _qty(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(1);

/// Adds [value] to today's log for a habit, or removes today's logs when
/// [undo] is set, so a mistaken check-in can be corrected.
Future<void> logHabit(
  AppState appState,
  Habit habit, {
  double value = 1,
  bool undo = false,
}) async {
  final today = dayKey(DateTime.now());
  final todays = appState
      .docs(Collections.habitLogs)
      .where((log) => log.str('habitId') == habit.id && log.str('day') == today)
      .toList();
  if (undo) {
    for (final log in todays) {
      await appState.repository.deleteDocument(log.id);
    }
    await appState.refresh(notifyLoading: false);
    return;
  }
  await appState.putDoc(Collections.habitLogs, {
    'habitId': habit.id,
    'day': today,
    'value': value,
  });
}

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({required this.appState, super.key});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Habits & routines'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Habits'),
              Tab(text: 'Routines'),
            ],
          ),
        ),
        floatingActionButton: Builder(
          builder: (context) => FloatingActionButton.extended(
            onPressed: () {
              final index = DefaultTabController.of(context).index;
              pushPage(
                context,
                index == 0
                    ? HabitForm(appState: appState)
                    : RoutineForm(appState: appState),
              );
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add'),
          ),
        ),
        body: ListenableBuilder(
          listenable: appState,
          builder: (context, _) => TabBarView(
            children: [
              _HabitList(appState: appState),
              _RoutineList(appState: appState),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitList extends StatelessWidget {
  const _HabitList({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final habits = appState.docs(Collections.habits).map(Habit.new).toList();
    final logs = appState.docs(Collections.habitLogs);
    if (habits.isEmpty) {
      return LifeOSPage(
        children: [
          EmptyCard(
            icon: Icons.loop_rounded,
            title: 'Start a small habit',
            message:
                'Yes/no or counted habits on the days you choose. Rest days '
                'never break a streak.',
            actionLabel: 'Add habit',
            onAction: () => pushPage(context, HabitForm(appState: appState)),
          ),
        ],
      );
    }
    final today = habits
        .where((h) => !h.paused && h.isScheduledOn(now))
        .toList();
    final other = habits.where((h) => !today.contains(h)).toList();
    Widget tile(Habit habit) {
      final stats = habitStats(habit, logs, now);
      final scheduled = !habit.paused && habit.isScheduledOn(now);
      return ListTile(
        minTileHeight: 72,
        leading: habit.kind == HabitKind.yesNo
            ? Checkbox(
                value: stats.doneToday,
                onChanged: scheduled
                    ? (v) => logHabit(appState, habit, undo: v == false)
                    : null,
              )
            : IconButton.filledTonal(
                tooltip: 'Add 1 ${habit.unit}',
                onPressed: scheduled ? () => logHabit(appState, habit) : null,
                icon: const Icon(Icons.add_rounded),
              ),
        title: Text(habit.name),
        subtitle: Text(
          [
            if (habit.kind == HabitKind.count)
              '${_qty(stats.todayValue)} / ${_qty(habit.target)} ${habit.unit} today',
            if (habit.paused) 'Paused' else if (!scheduled) 'Rest day',
            'streak ${stats.currentStreak}',
            'best ${stats.longestStreak}',
            if (stats.consistency != null)
              '${(stats.consistency! * 100).round()}% of 30 days',
          ].join(' · '),
        ),
        onTap: () => _habitActions(context, habit, stats),
      );
    }

    return LifeOSPage(
      children: [
        const SectionHeader('Today'),
        GlassCard(
          child: today.isEmpty
              ? const ListTile(
                  title: Text('Nothing scheduled today. Enjoy the rest.'),
                )
              : Column(children: today.map(tile).toList()),
        ),
        if (other.isNotEmpty) ...[
          const SectionHeader('Not scheduled today'),
          GlassCard(child: Column(children: other.map(tile).toList())),
        ],
      ],
    );
  }

  Future<void> _habitActions(
    BuildContext context,
    Habit habit,
    HabitStats stats,
  ) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (stats.todayValue > 0)
              ListTile(
                leading: const Icon(Icons.undo_rounded),
                title: const Text('Clear today\'s check-in'),
                onTap: () => Navigator.pop(context, 'undo'),
              ),
            ListTile(
              leading: Icon(
                habit.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              ),
              title: Text(habit.paused ? 'Resume' : 'Pause'),
              onTap: () => Navigator.pop(context, 'pause'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'undo':
        await logHabit(appState, habit, undo: true);
      case 'pause':
        await appState.putDoc(Collections.habits, {
          ...habit.doc.data,
          'paused': !habit.paused,
        }, id: habit.id);
      case 'edit':
        await pushPage(context, HabitForm(appState: appState, habit: habit));
      case 'delete':
        if (await confirmAction(
          context,
          title: 'Delete ${habit.name}?',
          message: 'Its check-in history is deleted too.',
        )) {
          for (final log
              in appState
                  .docs(Collections.habitLogs)
                  .where((l) => l.str('habitId') == habit.id)) {
            await appState.repository.deleteDocument(log.id);
          }
          await appState.deleteDoc(habit.id);
        }
    }
  }
}

class HabitForm extends StatefulWidget {
  const HabitForm({required this.appState, super.key, this.habit});

  final AppState appState;
  final Habit? habit;

  @override
  State<HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends State<HabitForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.habit?.name);
  late final _target = TextEditingController(
    text: _qty(widget.habit?.target ?? 8),
  );
  late final _unit = TextEditingController(
    text: widget.habit?.unit ?? 'glasses',
  );
  late HabitKind _kind = widget.habit?.kind ?? HabitKind.yesNo;
  late final Set<int> _days = {...?widget.habit?.weekdays};
  late String? _goalId = widget.habit?.goalId;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.appState.putDoc(
        Collections.habits,
        Habit.toData(
          name: _name.text,
          kind: _kind,
          target: _kind == HabitKind.count
              ? double.parse(_target.text.trim())
              : 1,
          unit: _kind == HabitKind.count ? _unit.text : '',
          weekdays: (_days.toList()..sort()),
          startDate: widget.habit?.startDate,
          paused: widget.habit?.paused ?? false,
          goalId: _goalId,
        ),
        id: widget.habit?.id,
      ),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: widget.habit == null ? 'New habit' : 'Edit habit',
      saveLabel: 'Save habit',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Habit',
                hintText: 'e.g. Read 20 pages',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Enter a name.' : null,
            ),
            const SizedBox(height: 12),
            SegmentedButton<HabitKind>(
              segments: const [
                ButtonSegment(value: HabitKind.yesNo, label: Text('Yes / no')),
                ButtonSegment(value: HabitKind.count, label: Text('Counted')),
              ],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() => _kind = v.first),
            ),
            if (_kind == HabitKind.count) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _target,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Daily target',
                      ),
                      validator: (v) {
                        final n = double.tryParse(v?.trim() ?? '');
                        return n == null || n <= 0 ? 'Enter a target.' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _unit,
                      decoration: const InputDecoration(labelText: 'Unit'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Days (none selected = every day)',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (var day = 1; day <= 7; day++)
                  FilterChip(
                    label: chipLabel(
                      context,
                      _weekdayLabels[day - 1],
                      _days.contains(day),
                    ),
                    tooltip: DateFormat('EEEE').format(DateTime(2024, 1, day)),
                    selected: _days.contains(day),
                    onSelected: (selected) => setState(
                      () => selected ? _days.add(day) : _days.remove(day),
                    ),
                  ),
              ],
            ),
            if (widget.appState.goals.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _goalId,
                decoration: const InputDecoration(
                  labelText: 'Supports goal (optional)',
                ),
                items: [
                  const DropdownMenuItem(child: Text('None')),
                  for (final goal in widget.appState.goals)
                    DropdownMenuItem(value: goal.id, child: Text(goal.title)),
                ],
                onChanged: (v) => setState(() => _goalId = v),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ routines

class _RoutineList extends StatelessWidget {
  const _RoutineList({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final routines = appState.docs(Collections.routines);
    final sessions = appState.docs(Collections.routineSessions);
    if (routines.isEmpty) {
      return LifeOSPage(
        children: [
          EmptyCard(
            icon: Icons.checklist_rounded,
            title: 'Build a routine',
            message: 'An ordered list of steps for your morning, study block or evening wind-down.',
            actionLabel: 'Add routine',
            onAction: () => pushPage(context, RoutineForm(appState: appState)),
          ),
        ],
      );
    }
    return LifeOSPage(
      children: [
        GlassCard(
          child: Column(
            children: [
              for (final routine in routines)
                Builder(
                  builder: (context) {
                    final runs = sessions
                        .where((s) => s.str('routineId') == routine.id)
                        .toList();
                    final last = runs.isEmpty
                        ? null
                        : runs.first.date('endedAt');
                    return ListTile(
                      minTileHeight: 72,
                      leading: const CircleAvatar(
                        child: Icon(Icons.checklist_rounded),
                      ),
                      title: Text(routine.text('name')),
                      subtitle: Text(
                        '${routine.list('steps').length} steps'
                        '${last == null ? '' : ' · last done ${DateFormat('d MMM').format(last)}'}',
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () => pushPage(
                          context,
                          RoutineRunScreen(
                            appState: appState,
                            routine: routine,
                          ),
                        ),
                        child: const Text('Start'),
                      ),
                      onTap: () => pushPage(
                        context,
                        RoutineForm(appState: appState, routine: routine),
                      ),
                      onLongPress: () async {
                        if (await confirmAction(
                          context,
                          title: 'Delete ${routine.text('name')}?',
                          message: 'Past runs are kept in your history.',
                        )) {
                          await appState.deleteDoc(routine.id);
                        }
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class RoutineForm extends StatefulWidget {
  const RoutineForm({required this.appState, super.key, this.routine});

  final AppState appState;
  final LifeDoc? routine;

  @override
  State<RoutineForm> createState() => _RoutineFormState();
}

class _RoutineFormState extends State<RoutineForm> {
  late final _name = TextEditingController(text: widget.routine?.text('name'));
  late final List<TextEditingController> _steps = [
    for (final step in widget.routine?.list('steps') ?? const [])
      TextEditingController(text: '$step'),
    if (widget.routine == null) TextEditingController(),
  ];

  @override
  void dispose() {
    _name.dispose();
    for (final c in _steps) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final steps = _steps
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (_name.text.trim().isEmpty || steps.isEmpty) {
      showSnack(context, 'Give the routine a name and at least one step.');
      return;
    }
    await widget.appState.putDoc(Collections.routines, {
      'name': _name.text.trim(),
      'steps': steps,
    }, id: widget.routine?.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: widget.routine == null ? 'New routine' : 'Edit routine',
      saveLabel: 'Save routine',
      saving: false,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Morning',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Steps apply to future runs.',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _steps[i],
                      decoration: InputDecoration(labelText: 'Step ${i + 1}'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove step',
                    onPressed: () =>
                        setState(() => _steps.removeAt(i).dispose()),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: () =>
                setState(() => _steps.add(TextEditingController())),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add step'),
          ),
        ],
      ),
    );
  }
}

/// One run of a routine, recorded as its own session with completed and
/// skipped steps (spec 15.2).
class RoutineRunScreen extends StatefulWidget {
  const RoutineRunScreen({
    required this.appState,
    required this.routine,
    super.key,
  });

  final AppState appState;
  final LifeDoc routine;

  @override
  State<RoutineRunScreen> createState() => _RoutineRunScreenState();
}

class _RoutineRunScreenState extends State<RoutineRunScreen> {
  final DateTime _started = DateTime.now();
  final Set<int> _done = {};
  final Set<int> _skipped = {};

  List<String> get _steps =>
      widget.routine.list('steps').map((s) => '$s').toList();

  Future<void> _finish() async {
    await widget.appState.putDoc(Collections.routineSessions, {
      'routineId': widget.routine.id,
      'name': widget.routine.text('name'),
      'startedAt': _started.millisecondsSinceEpoch,
      'endedAt': DateTime.now().millisecondsSinceEpoch,
      'completedSteps': (_done.toList()..sort()),
      'skippedSteps': (_skipped.toList()..sort()),
      'totalSteps': _steps.length,
    });
    if (!mounted) return;
    showSnack(
      context,
      '${_done.length} of ${_steps.length} steps done. Saved.',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return Scaffold(
      appBar: AppBar(title: Text(widget.routine.text('name'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          LinearProgressIndicator(
            value: steps.isEmpty
                ? 0
                : (_done.length + _skipped.length) / steps.length,
            minHeight: 8,
            borderRadius: BorderRadius.circular(99),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              children: [
                for (var i = 0; i < steps.length; i++)
                  ListTile(
                    leading: Checkbox(
                      value: _done.contains(i),
                      onChanged: (v) => setState(() {
                        _skipped.remove(i);
                        v == true ? _done.add(i) : _done.remove(i);
                      }),
                    ),
                    title: Text(
                      steps[i],
                      style: TextStyle(
                        decoration: _skipped.contains(i)
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: () => setState(() {
                        _done.remove(i);
                        _skipped.contains(i)
                            ? _skipped.remove(i)
                            : _skipped.add(i);
                      }),
                      child: Text(_skipped.contains(i) ? 'Undo skip' : 'Skip'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _finish,
            child: const Text('Finish routine'),
          ),
        ),
      ),
    );
  }
}
