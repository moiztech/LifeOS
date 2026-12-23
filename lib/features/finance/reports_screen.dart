import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/focus/focus_logic.dart';

/// Reports built only from recorded data. Projections are labelled as such.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({required this.appState, super.key});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final now = DateTime.now();
          final currency = appState.defaultCurrency;
          String money(num value) =>
              Money.format(value.round(), currency: currency);
          final byCategory = spendingByCategory(
            appState.financeEntries,
            start: DateTime(now.year, now.month),
            end: DateTime(now.year, now.month + 1),
            currency: currency,
          );
          final largest = byCategory.values.fold(0, (a, b) => a > b ? a : b);
          final months = monthlyTotals(
            appState.financeEntries,
            now: now,
            currency: currency,
          );

          final fixed = appState.subscriptions.where(
            (s) => s.isActive && s.currency == currency && s.priceMinor != null,
          );
          final monthlyCommitment = fixed.fold<double>(
            0,
            (sum, s) => sum + (monthlyEquivalent(s.priceMinor!, s.cycle) ?? 0),
          );
          final next30 = fixed
              .where(
                (s) =>
                    s.nextRenewal.isBefore(now.add(const Duration(days: 30))),
              )
              .fold(0, (sum, s) => sum + s.priceMinor!);
          final unknownPrice = appState.subscriptions
              .where((s) => s.isActive && s.priceMinor == null)
              .length;

          final sessions = appState
              .docs(Collections.focusSessions)
              .map(FocusSession.new)
              .toList();
          final minutesByDay = focusMinutesByDay(sessions);
          final days = List.generate(
            7,
            (i) => DateTime(now.year, now.month, now.day - (6 - i)),
          );

          return LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              Text(
                'Totals use $currency records only. Other currencies are '
                'never converted without a rate you enter.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              SectionHeader(
                'Spending by category · ${DateFormat('MMMM').format(now)}',
              ),
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: byCategory.isEmpty
                      ? const Text('No spending recorded this month.')
                      : Column(
                          children: [
                            for (final entry in byCategory.entries)
                              ProgressRow(
                                label: entry.key,
                                fraction: largest == 0
                                    ? 0
                                    : entry.value / largest,
                                trailing: money(entry.value),
                              ),
                          ],
                        ),
                ),
              ),
              SectionHeader('Income and spending · 6 months · $currency'),
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Table(
                    columnWidths: const {0: FlexColumnWidth(1.1)},
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    children: [
                      _row(context, const [
                        'Month',
                        'Income',
                        'Spent',
                        'Net',
                      ], header: true),
                      for (final month in months.reversed)
                        _row(context, [
                          DateFormat('MMM yy').format(month.month),
                          _compact(month.incomeMinor),
                          _compact(month.expenseMinor),
                          _compact(month.netMinor),
                        ]),
                    ],
                  ),
                ),
              ),
              const SectionHeader('Subscription commitments'),
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      label: 'Monthly equivalent',
                      value: money(monthlyCommitment),
                      caption: 'Planning estimate',
                      icon: Icons.autorenew_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MetricCard(
                      label: 'Due in 30 days',
                      value: money(next30),
                      caption: 'Expected, not paid',
                      icon: Icons.event_outlined,
                    ),
                  ),
                ],
              ),
              if (unknownPrice > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '$unknownPrice active subscription(s) with an unknown price '
                    'are excluded from these totals.',
                  ),
                ),
              const SectionHeader('Focus · last 7 days'),
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _FocusBars(days: days, minutesByDay: minutesByDay),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Whole units with grouping and a true minus sign, for table cells.
  static String _compact(int minor) {
    final units = (minor / 100).round();
    final text = NumberFormat.decimalPattern().format(units.abs());
    return units < 0 ? '−$text' : text;
  }

  TableRow _row(
    BuildContext context,
    List<String> cells, {
    bool header = false,
  }) {
    final style = header
        ? Theme.of(context).textTheme.labelLarge
        : Theme.of(context).textTheme.bodyMedium;
    return TableRow(
      children: [
        for (var i = 0; i < cells.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Text(
              cells[i],
              maxLines: 1,
              style: style?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              textAlign: i == 0 ? TextAlign.start : TextAlign.end,
            ),
          ),
      ],
    );
  }
}

/// One-series bar chart: one hue, values written as text above each bar.
class _FocusBars extends StatelessWidget {
  const _FocusBars({required this.days, required this.minutesByDay});

  final List<DateTime> days;
  final Map<String, int> minutesByDay;

  @override
  Widget build(BuildContext context) {
    final values = [for (final day in days) minutesByDay[dayKey(day)] ?? 0];
    final total = values.fold(0, (a, b) => a + b);
    if (total == 0) return const Text('No focus sessions in the last 7 days.');
    final peak = values.reduce((a, b) => a > b ? a : b);
    final theme = Theme.of(context);
    return Semantics(
      label: 'Focus minutes per day, total $total minutes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$total minutes in total', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (values[i] > 0)
                            Text(
                              '${values[i]}',
                              style: theme.textTheme.labelSmall,
                            ),
                          const SizedBox(height: 4),
                          Container(
                            height: peak == 0 ? 0 : 90 * values[i] / peak,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            DateFormat('E').format(days[i]),
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
