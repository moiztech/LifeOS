import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/finance/finance_forms.dart';
import 'package:lifeos/features/finance/finance_logic.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({required this.appState, super.key});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets'),
        actions: [
          IconButton(
            tooltip: 'Add budget',
            onPressed: () => pushPage(context, BudgetForm(appState: appState)),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final budgets = appState.docs(Collections.budgets).map(Budget.new);
          final now = DateTime.now();
          return LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              if (budgets.isEmpty)
                EmptyCard(
                  icon: Icons.pie_chart_outline_rounded,
                  title: 'No budgets yet',
                  message:
                      'Set a weekly or monthly limit for all spending or one '
                      'category. Category budgets are never added into a '
                      'false overall total.',
                  actionLabel: 'Add budget',
                  onAction: () =>
                      pushPage(context, BudgetForm(appState: appState)),
                )
              else
                for (final budget in budgets)
                  _BudgetCard(
                    budget: budget,
                    status: budgetStatus(budget, appState.financeEntries, now),
                    onDelete: () async {
                      if (await confirmAction(
                        context,
                        title: 'Delete budget?',
                        message:
                            'Your transactions are not affected. Only the limit '
                            'is removed.',
                      )) {
                        await appState.deleteDoc(budget.id);
                      }
                    },
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.budget,
    required this.status,
    required this.onDelete,
  });

  final Budget budget;
  final BudgetStatus status;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final color = status.isOver
        ? LifeOSColors.coral
        : (status.threshold ?? 0) >= 90
        ? LifeOSColors.amber
        : LifeOSColors.mint;
    String money(int value) => Money.format(value, currency: budget.currency);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    budget.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusPill(
                  budget.period == BudgetPeriod.weekly
                      ? 'This week'
                      : 'This month',
                ),
                IconButton(
                  tooltip: 'Delete budget',
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
            ProgressRow(
              label:
                  '${money(status.spentMinor)} of ${money(status.limitMinor)}',
              fraction: status.fraction,
              trailing: '${(status.fraction * 100).round()}%',
              color: color,
            ),
            Text(
              status.isOver
                  ? '${money(-status.remainingMinor)} over · '
                        '${status.daysRemaining} days left'
                  : '${money(status.remainingMinor)} left · '
                        '${status.daysRemaining} days left',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DebtsScreen extends StatelessWidget {
  const DebtsScreen({required this.appState, super.key});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lent and borrowed'),
        actions: [
          IconButton(
            tooltip: 'Add record',
            onPressed: () => pushPage(context, DebtForm(appState: appState)),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final debts = appState.docs(Collections.debts).map(Debt.new).toList();
          final open = debts.where((debt) => !debt.isSettled).toList();
          final settled = debts.where((debt) => debt.isSettled).toList();
          final receivable = <String, int>{};
          final payable = <String, int>{};
          for (final debt in open) {
            final target = debt.direction == DebtDirection.lent
                ? receivable
                : payable;
            target[debt.currency] =
                (target[debt.currency] ?? 0) + debt.outstandingMinor;
          }
          String totals(Map<String, int> values) => values.isEmpty
              ? Money.format(0, currency: appState.defaultCurrency)
              : values.entries
                    .map((e) => Money.format(e.value, currency: e.key))
                    .join(' + ');
          return LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      label: 'Owed to me',
                      value: totals(receivable),
                      icon: Icons.call_received_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MetricCard(
                      label: 'I owe',
                      value: totals(payable),
                      icon: Icons.call_made_rounded,
                    ),
                  ),
                ],
              ),
              const SectionHeader('Open'),
              if (open.isEmpty)
                EmptyCard(
                  icon: Icons.handshake_outlined,
                  title: 'Nothing outstanding',
                  message:
                      'Lending decreases the chosen account and creates a '
                      'receivable; repayments settle it. Neither counts as '
                      'income or spending.',
                  actionLabel: 'Add record',
                  onAction: () =>
                      pushPage(context, DebtForm(appState: appState)),
                )
              else
                GlassCard(
                  child: Column(
                    children: [
                      for (final debt in open)
                        _DebtTile(appState: appState, debt: debt),
                    ],
                  ),
                ),
              if (settled.isNotEmpty) ...[
                const SectionHeader('Settled'),
                GlassCard(
                  child: Column(
                    children: [
                      for (final debt in settled)
                        _DebtTile(appState: appState, debt: debt),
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

class _DebtTile extends StatelessWidget {
  const _DebtTile({required this.appState, required this.debt});

  final AppState appState;
  final Debt debt;

  @override
  Widget build(BuildContext context) {
    final lent = debt.direction == DebtDirection.lent;
    final due = debt.dueAt;
    return ListTile(
      leading: CircleAvatar(
        child: Icon(
          lent ? Icons.call_received_rounded : Icons.call_made_rounded,
        ),
      ),
      title: Text(
        lent ? '${debt.personName} owes me' : 'I owe ${debt.personName}',
      ),
      subtitle: Text(
        [
          'of ${Money.format(debt.principalMinor, currency: debt.currency)}',
          if (debt.payments.isNotEmpty) '${debt.payments.length} repayments',
          if (due != null && !debt.isSettled)
            'due ${DateFormat('d MMM').format(due)}',
        ].join(' · '),
      ),
      trailing: Text(
        debt.isSettled
            ? 'Settled'
            : Money.format(debt.outstandingMinor, currency: debt.currency),
        style: Theme.of(context).textTheme.labelLarge,
      ),
      onTap: debt.isSettled
          ? null
          : () => showRepaymentDialog(context, appState, debt),
      onLongPress: () async {
        if (await confirmAction(
          context,
          title: 'Delete this record?',
          message:
              'Its effect on account balances, including repayments, is '
              'removed too.',
        )) {
          await appState.deleteDoc(debt.id);
        }
      },
    );
  }
}
