import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/finance/finance_forms.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/finance/finance_screens.dart';
import 'package:lifeos/features/finance/reports_screen.dart';
import 'package:lifeos/features/forms/quick_forms.dart';

IconData accountIcon(String type) => switch (type) {
  'bank' => Icons.account_balance_outlined,
  'wallet' => Icons.phone_iphone_rounded,
  'savings' => Icons.savings_outlined,
  'credit_card' => Icons.credit_card_rounded,
  _ => Icons.payments_outlined,
};

enum _LedgerFilter { all, expenses, income, transfers }

enum _LedgerSort { newest, oldest, largest, smallest }

/// One row of the combined ledger: an entry or a transfer.
class _LedgerItem {
  const _LedgerItem({
    required this.id,
    required this.date,
    required this.title,
    required this.subtitle,
    required this.amountMinor,
    required this.currency,
    required this.kind,
  });

  final String id;
  final DateTime date;
  final String title;
  final String subtitle;
  final int amountMinor;
  final String currency;

  /// 'expense', 'income' or 'transfer'.
  final String kind;
}

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  String _query = '';
  _LedgerFilter _filter = _LedgerFilter.all;
  _LedgerSort _sort = _LedgerSort.newest;
  int _limit = 40;

  AppState get appState => widget.appState;

  List<_LedgerItem> _ledger() {
    final items = <_LedgerItem>[
      if (_filter != _LedgerFilter.transfers)
        for (final entry in appState.financeEntries)
          if (_filter == _LedgerFilter.all ||
              (_filter == _LedgerFilter.expenses &&
                  entry.type == FinanceEntryType.expense) ||
              (_filter == _LedgerFilter.income &&
                  entry.type == FinanceEntryType.income))
            _LedgerItem(
              id: entry.id,
              date: entry.occurredAt,
              title: entry.description.isEmpty
                  ? entry.category
                  : entry.description,
              subtitle: [
                entry.category,
                appState.accountById(entry.accountId)?.name ?? '',
              ].where((s) => s.isNotEmpty).join(' · '),
              amountMinor: entry.amountMinor,
              currency: entry.currency,
              kind: entry.type == FinanceEntryType.expense
                  ? 'expense'
                  : 'income',
            ),
      if (_filter == _LedgerFilter.all || _filter == _LedgerFilter.transfers)
        for (final transfer in appState.transfers)
          _LedgerItem(
            id: transfer.id,
            date: transfer.occurredAt,
            title:
                '${appState.accountById(transfer.fromAccountId)?.name ?? 'Deleted'}'
                ' → ${appState.accountById(transfer.toAccountId)?.name ?? 'Deleted'}',
            subtitle: [
              'Transfer',
              if (transfer.feeMinor != null && transfer.feeMinor! > 0)
                'fee ${Money.format(transfer.feeMinor!, currency: transfer.currency)}',
              if (transfer.note?.isNotEmpty == true) transfer.note!,
            ].join(' · '),
            amountMinor: transfer.amountMinor,
            currency: transfer.currency,
            kind: 'transfer',
          ),
    ];
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? items
        : items
              .where(
                (i) =>
                    i.title.toLowerCase().contains(q) ||
                    i.subtitle.toLowerCase().contains(q) ||
                    (i.amountMinor / 100).toStringAsFixed(2).contains(q),
              )
              .toList();
    filtered.sort(
      (a, b) => switch (_sort) {
        _LedgerSort.newest => b.date.compareTo(a.date),
        _LedgerSort.oldest => a.date.compareTo(b.date),
        _LedgerSort.largest => b.amountMinor.compareTo(a.amountMinor),
        _LedgerSort.smallest => a.amountMinor.compareTo(b.amountMinor),
      },
    );
    return filtered;
  }

  Future<void> _delete(_LedgerItem item) async {
    if (item.kind == 'transfer') {
      await appState.deleteTransfer(item.id);
    } else {
      await appState.deleteRecord(RecordTable.financeEntries, item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final ledger = _ledger();
        final byDate =
            _sort == _LedgerSort.newest || _sort == _LedgerSort.oldest;
        return LifeOSPage(
          title: 'Finance',
          actions: [
            GlassIconButton(
              icon: Icons.add_rounded,
              tooltip: 'Add an expense',
              filled: true,
              onPressed: () => pushPage(
                context,
                FinanceEntryForm(
                  appState: appState,
                  initialType: FinanceEntryType.expense,
                ),
              ),
            ),
          ],
          children: [
            const SizedBox(height: 14),
            _BalanceHero(appState: appState),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (i, action) in [
                  (
                    Icons.swap_horiz_rounded,
                    'Transfer',
                    () => TransferForm(appState: appState),
                  ),
                  (
                    Icons.donut_large_rounded,
                    'Budgets',
                    () => BudgetsScreen(appState: appState),
                  ),
                  (
                    Icons.handshake_outlined,
                    'Lent',
                    () => DebtsScreen(appState: appState),
                  ),
                  (
                    Icons.insights_rounded,
                    'Reports',
                    () => ReportsScreen(appState: appState),
                  ),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: Pressable(
                      onTap: () => pushPage(context, action.$3()),
                      child: GlassCard(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Column(
                          children: [
                            Icon(action.$1, size: 23),
                            const SizedBox(height: 7),
                            Text(
                              action.$2,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            SectionHeader(
              'Accounts',
              action: 'Add',
              onAction: () =>
                  pushPage(context, AccountForm(appState: appState)),
            ),
            SizedBox(
              height: 128,
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  for (final account in appState.accounts) ...[
                    _AccountCard(appState: appState, account: account),
                    const SizedBox(width: 10),
                  ],
                  SizedBox(
                    width: 96,
                    child: GlassCard(
                      onTap: () =>
                          pushPage(context, AccountForm(appState: appState)),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.add_rounded),
                            const SizedBox(height: 4),
                            Text(
                              'New',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _BudgetPreview(appState: appState),
            const SectionHeader('Activity'),
            if (appState.financeEntries.isEmpty && appState.transfers.isEmpty)
              EmptyCard(
                icon: Icons.receipt_long_outlined,
                title: 'Your ledger is empty',
                message: 'Record what you spend and earn. Every account balance updates instantly.',
                actionLabel: 'Add an expense',
                onAction: () => pushPage(
                  context,
                  FinanceEntryForm(
                    appState: appState,
                    initialType: FinanceEntryType.expense,
                  ),
                ),
              )
            else ...[
              ListToolbar<_LedgerFilter, _LedgerSort>(
                hint: 'Search description, category or amount',
                onSearch: (q) => setState(() {
                  _query = q;
                  _limit = 40;
                }),
                filters: const [
                  Choice(_LedgerFilter.all, 'All'),
                  Choice(
                    _LedgerFilter.expenses,
                    'Expenses',
                    icon: Icons.south_east_rounded,
                  ),
                  Choice(
                    _LedgerFilter.income,
                    'Income',
                    icon: Icons.north_east_rounded,
                  ),
                  Choice(
                    _LedgerFilter.transfers,
                    'Transfers',
                    icon: Icons.swap_horiz_rounded,
                  ),
                ],
                filter: _filter,
                onFilter: (f) => setState(() => _filter = f),
                sorts: const [
                  Choice(_LedgerSort.newest, 'Newest first'),
                  Choice(_LedgerSort.oldest, 'Oldest first'),
                  Choice(_LedgerSort.largest, 'Largest amount'),
                  Choice(_LedgerSort.smallest, 'Smallest amount'),
                ],
                sort: _sort,
                onSort: (s) => setState(() => _sort = s),
              ),
              if (ledger.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'No matching activity',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ..._buildLedger(context, ledger.take(_limit).toList(), byDate),
              if (ledger.length > _limit)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton(
                    onPressed: () => setState(() => _limit += 40),
                    child: Text('Show more (${ledger.length - _limit})'),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _buildLedger(
    BuildContext context,
    List<_LedgerItem> items,
    bool groupByDay,
  ) {
    Widget row(_LedgerItem item) => SwipeToDelete(
      itemKey: item.id,
      confirmTitle: item.kind == 'transfer'
          ? 'Delete this transfer?'
          : 'Delete this transaction?',
      confirmMessage: item.kind == 'transfer'
          ? 'Both sides and any linked fee are removed together.'
          : '"${item.title}" will be removed from your ledger and balance.',
      onDelete: () => _delete(item),
      child: _LedgerRow(item: item, onDelete: () => _delete(item)),
    );

    if (!groupByDay) {
      return [
        GlassCard(
          child: Column(
            children: [
              for (final (i, item) in items.indexed) ...[
                if (i > 0) const Divider(indent: 68),
                row(item),
              ],
            ],
          ),
        ),
      ];
    }
    final groups = <DateTime, List<_LedgerItem>>{};
    for (final item in items) {
      groups.putIfAbsent(dateOnly(item.date), () => []).add(item);
    }
    final today = dateOnly(DateTime.now());
    final theme = Theme.of(context);
    return [
      for (final MapEntry(key: day, value: dayItems) in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  day == today
                      ? 'Today'
                      : day == today.subtract(const Duration(days: 1))
                      ? 'Yesterday'
                      : DateFormat(
                          day.year == today.year ? 'EEEE, d MMM' : 'd MMM yyyy',
                        ).format(day),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Builder(
                builder: (context) {
                  final spent = dayItems
                      .where((i) => i.kind == 'expense')
                      .fold<int>(0, (s, i) => s + i.amountMinor);
                  if (spent == 0) return const SizedBox.shrink();
                  return Text(
                    '−${Money.format(spent, currency: appState.defaultCurrency)}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        GlassCard(
          child: Column(
            children: [
              for (final (i, item) in dayItems.indexed) ...[
                if (i > 0) const Divider(indent: 68),
                row(item),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
      ],
    ];
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.item, required this.onDelete});

  final _LedgerItem item;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final (icon, color, sign) = switch (item.kind) {
      'expense' => (Icons.south_east_rounded, LifeOSColors.coral, '−'),
      'income' => (Icons.north_east_rounded, LifeOSColors.mint, '+'),
      _ => (Icons.swap_horiz_rounded, null, ''),
    };
    final amount = Money.format(item.amountMinor, currency: item.currency);
    return ListTile(
      minTileHeight: 64,
      leading: IconTile(icon, color: color, size: 38),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        item.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        '$sign$amount',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: item.kind == 'income' ? LifeOSColors.mint : null,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: IconTile(icon, color: color, size: 52)),
                const SizedBox(height: 12),
                Text(
                  '$sign$amount',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  item.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${item.subtitle}\n'
                  '${DateFormat('EEEE, d MMMM yyyy · HH:mm').format(item.date)}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 18),
                GroupedCard(
                  indent: 56,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.copy_rounded),
                      title: const Text('Copy amount'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        copyToClipboard(
                          context,
                          (item.amountMinor / 100).toStringAsFixed(2),
                          label: 'Amount',
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.notes_rounded),
                      title: const Text('Copy details'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        copyToClipboard(
                          context,
                          '${item.title} · $sign$amount · '
                          '${DateFormat('d MMM yyyy').format(item.date)}',
                          label: 'Details',
                        );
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
                        Navigator.pop(sheetContext);
                        if (await confirmAction(
                          context,
                          title: 'Delete this record?',
                          message:
                              'It is removed from your ledger and balance.',
                        )) {
                          await onDelete();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final currency = appState.defaultCurrency;
    final total = appState.accounts
        .where((a) => a.currency == currency && a.type != 'credit_card')
        .fold<int>(0, (sum, a) => sum + appState.accountBalance(a));
    final net = appState.monthIncomeMinor - appState.monthExpenseMinor;
    return GlassCard(
      color: Theme.of(context).colorScheme.primary,
      radius: 28,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
      child: Builder(
        builder: (context) {
          final t = Theme.of(context);
          final muted = t.colorScheme.onSurfaceVariant;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TOTAL BALANCE · $currency',
                style: t.textTheme.labelSmall?.copyWith(
                  color: muted,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  Money.format(total, currency: currency),
                  style: t.textTheme.displaySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _Mini(
                    label: 'Income',
                    value: Money.format(
                      appState.monthIncomeMinor,
                      currency: currency,
                    ),
                    icon: Icons.north_east_rounded,
                  ),
                  const SizedBox(width: 8),
                  _Mini(
                    label: 'Spent',
                    value: Money.format(
                      appState.monthExpenseMinor,
                      currency: currency,
                    ),
                    icon: Icons.south_east_rounded,
                  ),
                  const SizedBox(width: 8),
                  _Mini(
                    label: DateFormat('MMM').format(DateTime.now()),
                    value:
                        '${net < 0 ? '−' : '+'}${Money.format(net.abs(), currency: currency)}',
                    icon: Icons.equalizer_rounded,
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

class _Mini extends StatelessWidget {
  const _Mini({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final fg = t.colorScheme.onSurface;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: fg.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: fg.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 13, color: t.colorScheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.labelSmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: t.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.appState, required this.account});

  final AppState appState;
  final FinanceAccount account;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final balance = appState.accountBalance(account);
    return SizedBox(
      width: 176,
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        onTap: () => copyToClipboard(
          context,
          (balance / 100).toStringAsFixed(2),
          label: '${account.name} balance',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconTile(accountIcon(account.type), size: 34),
                const Spacer(),
                Text(account.currency, style: t.textTheme.labelSmall),
              ],
            ),
            const Spacer(),
            Text(
              account.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodySmall,
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Money.format(balance, currency: account.currency),
                style: t.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: balance < 0 ? LifeOSColors.coral : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetPreview extends StatelessWidget {
  const _BudgetPreview({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final budgets = appState.docs(Collections.budgets).map(Budget.new).toList();
    if (budgets.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Budgets',
          action: 'Manage',
          onAction: () => pushPage(context, BudgetsScreen(appState: appState)),
        ),
        GlassCard(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
          child: Column(
            children: [
              for (final budget in budgets.take(3))
                Builder(
                  builder: (context) {
                    final status = budgetStatus(
                      budget,
                      appState.financeEntries,
                      now,
                    );
                    return ProgressRow(
                      label: budget.name,
                      fraction: status.fraction,
                      trailing: '${(status.fraction * 100).round()}%',
                      color: status.isOver
                          ? LifeOSColors.coral
                          : (status.threshold ?? 0) >= 90
                          ? LifeOSColors.amber
                          : null,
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
