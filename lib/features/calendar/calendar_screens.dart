import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/calendar/agenda.dart';

/// Unified LifeOS calendar. Works without any Google connection.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = dateOnly(DateTime.now());
  final Set<AgendaKind> _hidden = {};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: ListenableBuilder(
        listenable: widget.appState,
        builder: (context, _) {
          final start = _month;
          final end = DateTime(_month.year, _month.month + 1);
          final items = agendaBetween(
            widget.appState,
            start,
            end,
          ).where((i) => !_hidden.contains(i.kind)).toList();
          final byDay = <String, List<AgendaItem>>{};
          for (final item in items) {
            byDay.putIfAbsent(dayKey(item.date), () => []).add(item);
          }
          final selectedItems = byDay[dayKey(_selected)] ?? const [];
          final leading = start.weekday - 1;
          final days = DateTime(_month.year, _month.month + 1, 0).day;
          final theme = Theme.of(context);
          return LifeOSPage(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(
                      DateFormat('MMMM yyyy').format(_month),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    ),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              Row(
                children: [
                  for (final label in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                    Expanded(
                      child: Center(
                        child: Text(label, style: theme.textTheme.labelSmall),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              GridView.count(
                crossAxisCount: 7,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < leading; i++) const SizedBox.shrink(),
                  for (var d = 1; d <= days; d++)
                    Builder(
                      builder: (context) {
                        final date = DateTime(_month.year, _month.month, d);
                        final count = byDay[dayKey(date)]?.length ?? 0;
                        final selected = date == _selected;
                        final isToday = date == dateOnly(DateTime.now());
                        return Semantics(
                          button: true,
                          label:
                              '${DateFormat('d MMMM').format(date)}, $count items',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _selected = date),
                            child: Container(
                              margin: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: selected
                                    ? theme.colorScheme.primary
                                    : null,
                                borderRadius: BorderRadius.circular(12),
                                border: isToday && !selected
                                    ? Border.all(
                                        color: theme.colorScheme.primary,
                                      )
                                    : null,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$d',
                                    style: TextStyle(
                                      color: selected
                                          ? theme.colorScheme.onPrimary
                                          : null,
                                    ),
                                  ),
                                  if (count > 0)
                                    Text(
                                      count > 3 ? '•••+' : '•' * count,
                                      style: TextStyle(
                                        fontSize: 10,
                                        height: 1,
                                        color: selected
                                            ? theme.colorScheme.onPrimary
                                            : LifeOSColors.coral,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final kind in AgendaKind.values)
                    FilterChip(
                      label: chipLabel(
                        context,
                        AgendaItem(
                          date: DateTime(2000),
                          title: '',
                          kind: kind,
                        ).label,
                        !_hidden.contains(kind),
                      ),
                      selected: !_hidden.contains(kind),
                      onSelected: (on) => setState(
                        () => on ? _hidden.remove(kind) : _hidden.add(kind),
                      ),
                    ),
                ],
              ),
              SectionHeader(DateFormat('EEEE, d MMMM').format(_selected)),
              GlassCard(
                child: selectedItems.isEmpty
                    ? const ListTile(title: Text('Nothing scheduled.'))
                    : Column(
                        children: [
                          for (final item in selectedItems)
                            ListTile(
                              leading: CircleAvatar(child: Icon(item.icon)),
                              title: Text(item.title),
                              subtitle: Text(
                                [
                                  item.label,
                                  if (item.subtitle.isNotEmpty) item.subtitle,
                                ].join(' · '),
                              ),
                              trailing:
                                  item.date.hour == 0 && item.date.minute == 0
                                  ? null
                                  : Text(DateFormat('HH:mm').format(item.date)),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              Text(
                'Renewals show when they are due; they count as spending once you record the payment.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ReminderCenterScreen extends StatelessWidget {
  const ReminderCenterScreen({required this.appState, super.key});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final items = attentionItems(appState, DateTime.now());
          return LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              Text(
                'Everything that needs attention, from your records. Items stay '
                'here until resolved, even if a notification was missed.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              GlassCard(
                child: items.isEmpty
                    ? const ListTile(
                        leading: Icon(Icons.check_rounded),
                        title: Text('All clear'),
                      )
                    : Column(
                        children: [
                          for (final item in items)
                            ListTile(
                              leading: CircleAvatar(child: Icon(item.icon)),
                              title: Text(item.title),
                              subtitle: Text(item.detail),
                              trailing: StatusPill(
                                switch (item.level) {
                                  AttentionLevel.overdue => 'Overdue',
                                  AttentionLevel.today => 'Today',
                                  AttentionLevel.soon => 'Soon',
                                  AttentionLevel.info => 'Check',
                                },
                                color: item.level == AttentionLevel.overdue
                                    ? LifeOSColors.coral
                                    : null,
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
