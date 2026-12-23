import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/forms/quick_forms.dart';

enum _TaskFilter { open, today, upcoming, overdue, education, done }

enum _TaskSort { smart, priority, newest, alphabetical }

const _priorityLabels = ['None', 'Low', 'Medium', 'High', 'Urgent'];

class TasksScreen extends StatefulWidget {
  const TasksScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  _TaskFilter _filter = _TaskFilter.open;
  _TaskSort _sort = _TaskSort.smart;
  String _query = '';

  AppState get appState => widget.appState;

  bool _matches(LifeTask task, DateTime now) {
    final today = dateOnly(now);
    final due = task.dueAt == null ? null : dateOnly(task.dueAt!);
    return switch (_filter) {
      _TaskFilter.open => !task.isCompleted,
      _TaskFilter.today =>
        !task.isCompleted && due != null && !due.isAfter(today),
      _TaskFilter.upcoming =>
        !task.isCompleted && due != null && due.isAfter(today),
      _TaskFilter.overdue => task.isOverdue,
      _TaskFilter.education =>
        task.kind == TaskKind.academic && !task.isCompleted,
      _TaskFilter.done => task.isCompleted,
    };
  }

  List<LifeTask> _tasks(DateTime now) {
    final q = _query.trim().toLowerCase();
    final list = appState.tasks
        .where((t) => _matches(t, now))
        .where(
          (t) =>
              q.isEmpty ||
              t.title.toLowerCase().contains(q) ||
              (t.subject ?? '').toLowerCase().contains(q),
        )
        .toList();
    int byDue(LifeTask a, LifeTask b) {
      final ad = a.dueAt, bd = b.dueAt;
      if (ad == null && bd == null) return b.createdAt.compareTo(a.createdAt);
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    }

    list.sort(
      (a, b) => switch (_sort) {
        _TaskSort.smart =>
          byDue(a, b) != 0 ? byDue(a, b) : b.priority.compareTo(a.priority),
        _TaskSort.priority =>
          b.priority != a.priority
              ? b.priority.compareTo(a.priority)
              : byDue(a, b),
        _TaskSort.newest => b.createdAt.compareTo(a.createdAt),
        _TaskSort.alphabetical => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ),
      },
    );
    return list;
  }

  String _bucket(LifeTask task, DateTime now) {
    if (task.isCompleted) return 'Completed';
    final due = task.dueAt;
    if (due == null) return 'No date';
    final today = dateOnly(now);
    final day = dateOnly(due);
    if (day.isBefore(today)) return 'Overdue';
    if (day == today) return 'Today';
    if (day == today.add(const Duration(days: 1))) return 'Tomorrow';
    if (day.difference(today).inDays < 7) return 'This week';
    return 'Later';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final now = DateTime.now();
        final tasks = _tasks(now);
        final open = appState.tasks.where((t) => !t.isCompleted).length;
        final overdue = appState.tasks.where((t) => t.isOverdue).length;
        final today = dateOnly(now);
        final dueToday = appState.tasks
            .where(
              (t) =>
                  !t.isCompleted &&
                  t.dueAt != null &&
                  dateOnly(t.dueAt!) == today,
            )
            .length;
        final done = appState.tasks.where((t) => t.isCompleted).length;

        final sections = <String, List<LifeTask>>{};
        if (_sort == _TaskSort.smart) {
          for (final task in tasks) {
            sections.putIfAbsent(_bucket(task, now), () => []).add(task);
          }
        } else {
          sections[''] = tasks;
        }

        return LifeOSPage(
          title: 'Tasks',
          eyebrow: '$open open · $done done',
          actions: [
            GlassIconButton(
              icon: Icons.add_rounded,
              tooltip: 'Add a task',
              filled: true,
              onPressed: () => pushPage(context, TaskForm(appState: appState)),
            ),
          ],
          children: [
            const SizedBox(height: 14),
            Row(
              children: [
                _Counter(
                  label: 'Overdue',
                  value: overdue,
                  color: LifeOSColors.coral,
                  selected: _filter == _TaskFilter.overdue,
                  onTap: () => setState(() => _filter = _TaskFilter.overdue),
                ),
                const SizedBox(width: 10),
                _Counter(
                  label: 'Today',
                  value: dueToday,
                  selected: _filter == _TaskFilter.today,
                  onTap: () => setState(() => _filter = _TaskFilter.today),
                ),
                const SizedBox(width: 10),
                _Counter(
                  label: 'Open',
                  value: open,
                  selected: _filter == _TaskFilter.open,
                  onTap: () => setState(() => _filter = _TaskFilter.open),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ListToolbar<_TaskFilter, _TaskSort>(
              hint: 'Search tasks and subjects',
              onSearch: (q) => setState(() => _query = q),
              filters: const [
                Choice(_TaskFilter.open, 'All open'),
                Choice(_TaskFilter.today, 'Today'),
                Choice(_TaskFilter.upcoming, 'Upcoming'),
                Choice(_TaskFilter.overdue, 'Overdue'),
                Choice(
                  _TaskFilter.education,
                  'Education',
                  icon: Icons.school_outlined,
                ),
                Choice(_TaskFilter.done, 'Completed'),
              ],
              filter: _filter,
              onFilter: (f) => setState(() => _filter = f),
              sorts: const [
                Choice(_TaskSort.smart, 'Smart (by date)'),
                Choice(_TaskSort.priority, 'Priority'),
                Choice(_TaskSort.newest, 'Recently added'),
                Choice(_TaskSort.alphabetical, 'A to Z'),
              ],
              sort: _sort,
              onSort: (s) => setState(() => _sort = s),
            ),
            if (tasks.isEmpty)
              EmptyCard(
                icon: _filter == _TaskFilter.education
                    ? Icons.school_outlined
                    : Icons.task_alt_rounded,
                title: _query.isNotEmpty
                    ? 'No matching tasks'
                    : _filter == _TaskFilter.done
                    ? 'Nothing completed yet'
                    : 'All clear',
                message: _filter == _TaskFilter.education
                    ? 'Add a quiz, assignment or exam and it lands here.'
                    : 'Capture anything on your mind. A title is enough.',
                actionLabel: _filter == _TaskFilter.education
                    ? 'Add academic item'
                    : 'Add task',
                onAction: () => pushPage(
                  context,
                  TaskForm(
                    appState: appState,
                    initialKind: _filter == _TaskFilter.education
                        ? TaskKind.academic
                        : TaskKind.personal,
                  ),
                ),
              )
            else
              for (final MapEntry(key: title, value: items)
                  in sections.entries) ...[
                if (title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                    child: Row(
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: title == 'Overdue'
                                    ? LifeOSColors.coral
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${items.length}',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                GlassCard(
                  child: Column(
                    children: [
                      for (final (i, task) in items.indexed) ...[
                        if (i > 0) const Divider(indent: 56),
                        _TaskTile(task: task, appState: appState),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            if (tasks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Swipe right to complete · left to delete',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final String label;
  final int value;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: GlassCard(
          color: selected ? theme.colorScheme.primary : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Builder(
            builder: (context) {
              final t = Theme.of(context);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$value',
                    style: t.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: value > 0 && !selected ? color : null,
                    ),
                  ),
                  Text(
                    label,
                    style: t.textTheme.labelMedium?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.appState});

  final LifeTask task;
  final AppState appState;

  Future<void> _delete(BuildContext context) =>
      appState.deleteRecord(RecordTable.tasks, task.id);

  void _openDetails(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(task.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusPill(
                    task.kind == TaskKind.academic ? 'Education' : 'Personal',
                  ),
                  if (task.subject?.isNotEmpty == true)
                    StatusPill(task.subject!),
                  if (task.priority > 0)
                    StatusPill(
                      _priorityLabels[task.priority.clamp(0, 4)],
                      color: task.priority >= 3 ? LifeOSColors.amber : null,
                    ),
                  if (task.dueAt != null)
                    StatusPill(
                      DateFormat('EEE, d MMM yyyy').format(task.dueAt!),
                      color: task.isOverdue ? LifeOSColors.coral : null,
                    ),
                ],
              ),
              const SizedBox(height: 18),
              GroupedCard(
                indent: 56,
                children: [
                  ListTile(
                    leading: Icon(
                      task.isCompleted
                          ? Icons.undo_rounded
                          : Icons.check_circle_outline_rounded,
                    ),
                    title: Text(
                      task.isCompleted ? 'Mark as open' : 'Mark as done',
                    ),
                    onTap: () {
                      Navigator.pop(sheet);
                      appState.toggleTask(task);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.copy_rounded),
                    title: const Text('Copy title'),
                    onTap: () {
                      Navigator.pop(sheet);
                      copyToClipboard(context, task.title, label: 'Task');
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
                        title: 'Delete "${task.title}"?',
                        message: 'This task is removed from every view.',
                      )) {
                        if (context.mounted) await _delete(context);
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
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Dismissible(
      key: ValueKey('task-${task.id}'),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 24),
        color: LifeOSColors.mint,
        child: Icon(
          task.isCompleted ? Icons.undo_rounded : Icons.check_rounded,
          color: Colors.white,
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: LifeOSColors.coral,
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          HapticFeedback.lightImpact();
          await appState.toggleTask(task);
          return false;
        }
        return confirmAction(
          context,
          title: 'Delete "${task.title}"?',
          message: 'This task is removed from every view.',
        );
      },
      onDismissed: (_) => _delete(context),
      child: ListTile(
        minTileHeight: 62,
        onTap: () => _openDetails(context),
        leading: Checkbox(
          value: task.isCompleted,
          onChanged: (_) {
            HapticFeedback.lightImpact();
            appState.toggleTask(task);
          },
        ),
        title: Text(
          task.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
            color: task.isCompleted ? muted : null,
          ),
        ),
        subtitle: Row(
          children: [
            if (task.kind == TaskKind.academic) ...[
              Icon(Icons.school_outlined, size: 14, color: muted),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  task.subject?.isNotEmpty == true
                      ? task.subject!
                      : 'Education',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (task.dueAt != null)
              Flexible(
                child: Text(
                  task.isOverdue
                      ? 'Overdue · ${DateFormat('d MMM').format(task.dueAt!)}'
                      : DateFormat('EEE, d MMM').format(task.dueAt!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: task.isOverdue ? LifeOSColors.coral : null,
                  ),
                ),
              )
            else if (task.kind != TaskKind.academic)
              const Text('Anytime'),
          ],
        ),
        trailing: task.priority >= 3
            ? Icon(
                Icons.flag_rounded,
                size: 20,
                color: task.priority >= 4
                    ? LifeOSColors.coral
                    : LifeOSColors.amber,
              )
            : null,
      ),
    );
  }
}
