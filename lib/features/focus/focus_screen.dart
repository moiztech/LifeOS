import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/focus/focus_logic.dart';

String _clock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

class FocusScreen extends StatefulWidget {
  const FocusScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  Timer? _tick;
  final _label = TextEditingController();
  int? _planned = 25;
  String? _subjectId;
  bool _finishing = false;

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    // Only refreshes the display; elapsed time comes from stored timestamps.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _label.dispose();
    super.dispose();
  }

  List<FocusSession> get _sessions =>
      appState.docs(Collections.focusSessions).map(FocusSession.new).toList();

  FocusSession? get _active => _sessions.where((s) => s.isActive).firstOrNull;

  Future<void> _onTick() async {
    if (!mounted) return;
    final active = _active;
    if (active != null && active.state == FocusState.running && !_finishing) {
      final remaining = active.remaining(DateTime.now());
      if (remaining == Duration.zero) {
        // Credit exactly the planned time, even if the app was closed.
        final end = active.startedAt.add(
          Duration(
            minutes: active.plannedMinutes!,
            milliseconds: active.pausedMs,
          ),
        );
        _finishing = true;
        await appState.putDoc(
          Collections.focusSessions,
          active.finish(end),
          id: active.id,
        );
        _finishing = false;
        if (mounted) {
          showSnack(
            context,
            'Session complete: ${active.plannedMinutes} minutes.',
          );
        }
        return;
      }
    }
    setState(() {});
  }

  Future<void> _start() async {
    if (_active != null) return;
    await appState.putDoc(
      Collections.focusSessions,
      FocusSession.start(
        label: _label.text,
        now: DateTime.now(),
        plannedMinutes: _planned,
        subjectId: _subjectId,
      ),
    );
  }

  Future<void> _manualEntry() async {
    var start = DateTime.now().subtract(const Duration(hours: 1));
    final entry = await showDialog<(String, int)>(
      context: context,
      builder: (context) => ControllerScope(
        initialTexts: const ['', '30'],
        builder: (context, controllers) {
          final label = controllers[0];
          final minutes = controllers[1];
          return StatefulBuilder(
            builder: (context, setState) => AlertDialog(
              title: const Text('Record a past session'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: label,
                    decoration: const InputDecoration(
                      labelText: 'What did you work on?',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: minutes,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Minutes'),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Started'),
                    subtitle: Text(DateFormat('d MMM, HH:mm').format(start)),
                    trailing: const Icon(Icons.schedule_rounded),
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: start,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (date == null || !context.mounted) return;
                      final time = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.fromDateTime(start),
                      );
                      if (time == null) return;
                      setState(
                        () => start = DateTime(
                          date.year,
                          date.month,
                          date.day,
                          time.hour,
                          time.minute,
                        ),
                      );
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, (
                    label.text,
                    int.tryParse(minutes.text.trim()) ?? 0,
                  )),
                  child: const Text('Save'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (entry == null || !mounted) return;
    final (text, mins) = entry;
    await runGuarded(
      context,
      () => appState.putDoc(
        Collections.focusSessions,
        FocusSession.manualEntry(
          label: text,
          start: start,
          duration: Duration(minutes: mins),
          existing: _sessions,
        ),
      ),
      success: 'Session recorded.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final now = DateTime.now();
        final sessions = _sessions;
        final active = sessions.where((s) => s.isActive).firstOrNull;
        final finished = sessions.where((s) => !s.isActive).toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        final today = DateTime(now.year, now.month, now.day);
        final weekStart = today.subtract(Duration(days: today.weekday - 1));
        final todayMinutes = focusMinutesBetween(
          sessions,
          today,
          today.add(const Duration(days: 1)),
        );
        final weekMinutes = focusMinutesBetween(
          sessions,
          weekStart,
          weekStart.add(const Duration(days: 7)),
        );
        final subjects = appState.docs(Collections.subjects);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Focus'),
            actions: [
              IconButton(
                tooltip: 'Record a past session',
                onPressed: _manualEntry,
                icon: const Icon(Icons.history_edu_rounded),
              ),
            ],
          ),
          body: LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: active == null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _label,
                              decoration: const InputDecoration(
                                labelText: 'What will you focus on?',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final option in const [15, 25, 50, 90])
                                  ChoiceChip(
                                    label: chipLabel(
                                      context,
                                      '$option min',
                                      _planned == option,
                                    ),
                                    selected: _planned == option,
                                    onSelected: (_) =>
                                        setState(() => _planned = option),
                                  ),
                                ChoiceChip(
                                  label: chipLabel(
                                    context,
                                    'Stopwatch',
                                    _planned == null,
                                  ),
                                  selected: _planned == null,
                                  onSelected: (_) =>
                                      setState(() => _planned = null),
                                ),
                              ],
                            ),
                            if (subjects.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              DropdownButtonFormField<String?>(
                                initialValue: _subjectId,
                                decoration: const InputDecoration(
                                  labelText: 'Subject (optional)',
                                ),
                                items: [
                                  const DropdownMenuItem(child: Text('None')),
                                  for (final s in subjects)
                                    DropdownMenuItem(
                                      value: s.id,
                                      child: Text(s.text('name')),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _subjectId = v),
                              ),
                            ],
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: _start,
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Start'),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            Text(
                              active.label,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Semantics(
                              liveRegion: false,
                              label: active.plannedMinutes == null
                                  ? 'Elapsed'
                                  : 'Remaining',
                              child: Text(
                                _clock(
                                  active.remaining(now) ?? active.elapsed(now),
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .displayMedium,
                              ),
                            ),
                            Text(
                              active.state == FocusState.paused
                                  ? 'Paused'
                                  : active.plannedMinutes == null
                                  ? 'Stopwatch'
                                  : 'of ${active.plannedMinutes} minutes',
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => appState.putDoc(
                                    Collections.focusSessions,
                                    active.state == FocusState.paused
                                        ? active.resume(DateTime.now())
                                        : active.pause(DateTime.now()),
                                    id: active.id,
                                  ),
                                  icon: Icon(
                                    active.state == FocusState.paused
                                        ? Icons.play_arrow_rounded
                                        : Icons.pause_rounded,
                                  ),
                                  label: Text(
                                    active.state == FocusState.paused
                                        ? 'Resume'
                                        : 'Pause',
                                  ),
                                ),
                                const SizedBox(width: 12),
                                FilledButton.icon(
                                  onPressed: () => appState.putDoc(
                                    Collections.focusSessions,
                                    active.finish(DateTime.now()),
                                    id: active.id,
                                  ),
                                  icon: const Icon(Icons.stop_rounded),
                                  label: const Text('Stop'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Stopping early records only the time actually spent.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      label: 'Today',
                      value: '$todayMinutes min',
                      icon: Icons.today_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MetricCard(
                      label: 'This week',
                      value: '$weekMinutes min',
                      icon: Icons.date_range_rounded,
                    ),
                  ),
                ],
              ),
              const SectionHeader('Recent sessions'),
              GlassCard(
                child: finished.isEmpty
                    ? const ListTile(title: Text('No sessions yet.'))
                    : Column(
                        children: [
                          for (final session in finished.take(30))
                            ListTile(
                              leading: Icon(
                                session.manual
                                    ? Icons.edit_note_rounded
                                    : Icons.timer_outlined,
                              ),
                              title: Text(session.label),
                              subtitle: Text(
                                '${DateFormat('d MMM, HH:mm').format(session.startedAt)}'
                                '${session.plannedMinutes == null ? '' : ' · planned ${session.plannedMinutes} min'}'
                                '${session.manual ? ' · recorded later' : ''}',
                              ),
                              trailing: Text(
                                '${session.completedSeconds ~/ 60} min',
                              ),
                              onLongPress: () async {
                                if (await confirmAction(
                                  context,
                                  title: 'Delete this session?',
                                  message: 'Its minutes are removed from your totals.',
                                )) {
                                  await appState.deleteDoc(session.id);
                                }
                              },
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
