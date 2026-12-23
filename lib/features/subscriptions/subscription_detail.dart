import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';

String subscriptionStatusLabel(SubscriptionRecord s, DateTime now) {
  switch (s.status) {
    case 'paused':
      return 'Paused';
    case 'cancelled':
      return 'Cancelled';
    case 'renewed':
      return 'Paid';
  }
  final today = dateOnly(now);
  final due = dateOnly(s.nextRenewal);
  if (due.isBefore(today)) return 'Overdue';
  if (due == today) return 'Due today';
  if (due.difference(today).inDays <= 7) return 'Upcoming';
  return 'Active';
}

/// Subscription detail with the due-date actions from spec 5.5.
class SubscriptionDetailScreen extends StatelessWidget {
  const SubscriptionDetailScreen({
    required this.appState,
    required this.subscriptionId,
    super.key,
  });

  final AppState appState;
  final String subscriptionId;

  Future<void> _log(String action, {String? detail}) =>
      appState.putDoc(Collections.subscriptionEvents, {
        'subscriptionId': subscriptionId,
        'action': action,
        'detail': detail,
        'at': DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> _recordPayment(
    BuildContext context,
    SubscriptionRecord s,
  ) async {
    final initialAmount = s.priceMinor == null
        ? ''
        : (s.priceMinor! / 100).toStringAsFixed(2);
    String? accountId = appState.accounts
        .where((a) => a.currency == s.currency)
        .map((a) => a.id)
        .firstOrNull;
    final formKey = GlobalKey<FormState>();
    final amountText = await showDialog<String>(
      context: context,
      builder: (context) => ControllerScope(
        initialTexts: [initialAmount],
        builder: (context, controllers) => StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: Text('Pay ${s.serviceName}'),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'For the renewal due '
                    '${DateFormat('d MMM yyyy').format(s.nextRenewal)}. Enter the '
                    'amount actually charged.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: controllers[0],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Amount (${s.currency})',
                    ),
                    validator: (value) {
                      final number = num.tryParse(value?.trim() ?? '');
                      return number == null || number <= 0
                          ? 'Enter the amount charged.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: accountId,
                    decoration: const InputDecoration(labelText: 'Paid from'),
                    items: [
                      for (final account in appState.accounts.where(
                        (a) => a.currency == s.currency,
                      ))
                        DropdownMenuItem(
                          value: account.id,
                          child: Text(account.name),
                        ),
                    ],
                    onChanged: (value) => setState(() => accountId = value),
                    validator: (value) => value == null
                        ? 'Add a ${s.currency} account first.'
                        : null,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    Navigator.pop(context, controllers[0].text.trim());
                  }
                },
                child: const Text('Record payment'),
              ),
            ],
          ),
        ),
      ),
    );
    if (amountText == null || !context.mounted) return;
    final minor = ((num.tryParse(amountText) ?? 0) * 100).round();
    await runGuarded(context, () async {
      final created = await appState.recordSubscriptionPayment(
        subscription: s,
        amountMinor: minor,
        accountId: accountId!,
        paidAt: DateTime.now(),
      );
      if (!created) {
        throw ArgumentError(
          'This renewal is already recorded. No duplicate was created.',
        );
      }
      if (context.mounted) showSnack(context, 'Payment recorded.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final s = appState.subscriptions
            .where((item) => item.id == subscriptionId)
            .firstOrNull;
        if (s == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('This subscription was deleted.')),
          );
        }
        final now = DateTime.now();
        final payments = appState.financeEntries
            .where((e) => e.operationId.startsWith('sub:${s.id}:'))
            .toList();
        final events = appState
            .docs(Collections.subscriptionEvents)
            .where((e) => e.str('subscriptionId') == s.id)
            .toList();
        final repeating = s.cycle != 'one-time';
        final monthly = s.priceMinor == null
            ? null
            : monthlyEquivalent(s.priceMinor!, s.cycle);
        final active = s.isActive;
        return Scaffold(
          appBar: AppBar(
            title: Text(s.serviceName),
            actions: [
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  if (await confirmAction(
                    context,
                    title: 'Delete ${s.serviceName}?',
                    message:
                        'Recorded payments stay in your ledger. Only the '
                        'schedule is removed.',
                  )) {
                    await appState.deleteRecord(
                      RecordTable.subscriptions,
                      s.id,
                    );
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
          body: LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              GlassCard(
                color: Theme.of(context).colorScheme.primary,
                radius: 28,
                padding: const EdgeInsets.all(22),
                child: Builder(
                  builder: (context) {
                    final t = Theme.of(context);
                    final muted = t.textTheme.bodySmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    );
                    final days = dateOnly(s.nextRenewal)
                        .difference(dateOnly(now))
                        .inDays;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Monogram(s.serviceName, size: 46),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.serviceName,
                                    style: t.textTheme.titleMedium,
                                  ),
                                  Text(
                                    [
                                      if (s.plan.isNotEmpty) s.plan,
                                      s.cycle,
                                    ].join(' · '),
                                    style: muted,
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(subscriptionStatusLabel(s, now)),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          s.priceMinor == null
                              ? 'Price unknown'
                              : Money.format(
                                  s.priceMinor!,
                                  currency: s.currency,
                                ),
                          style: t.textTheme.displaySmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${repeating ? 'Renews' : 'Access ends'} '
                          '${days == 0
                              ? 'today'
                              : days == 1
                              ? 'tomorrow'
                              : days > 1
                              ? 'in $days days'
                              : '${-days} days ago'}'
                          ' · ${DateFormat('EEE, d MMM yyyy').format(s.nextRenewal)}',
                          style: muted,
                        ),
                        if (s.cycle == 'monthly' || s.cycle == 'quarterly')
                          Text('Bills on day ${s.anchorDay}', style: muted),
                        if (monthly != null && s.cycle != 'monthly')
                          Text(
                            '≈ ${Money.format(monthly.round(), currency: s.currency)}'
                            ' per month',
                            style: muted,
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SectionHeader('Actions'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (active)
                    FilledButton.icon(
                      onPressed: () => _recordPayment(context, s),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Record payment'),
                    ),
                  if (active && repeating)
                    OutlinedButton(
                      onPressed: () async {
                        final next = advanceRenewal(
                          s.nextRenewal,
                          s.cycle,
                          s.anchorDay,
                        )!;
                        // Keep the original anchor rather than the clamped day.
                        await appState.updateSubscription(
                          s.id,
                          nextRenewal: next,
                          anchorDay: s.anchorDay,
                        );
                        await _log(
                          'skipped',
                          detail: DateFormat('d MMM yyyy')
                              .format(s.nextRenewal),
                        );
                      },
                      child: const Text('Skip this period'),
                    ),
                  OutlinedButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: s.nextRenewal,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(now.year + 10),
                      );
                      if (picked == null) return;
                      await appState.updateSubscription(
                        s.id,
                        nextRenewal: picked,
                      );
                      await _log(
                        'date changed',
                        detail: DateFormat('d MMM yyyy').format(picked),
                      );
                    },
                    child: const Text('Change date'),
                  ),
                  if (active)
                    OutlinedButton(
                      onPressed: () async {
                        await appState.updateSubscription(
                          s.id,
                          status: 'paused',
                        );
                        await _log('paused');
                      },
                      child: const Text('Pause'),
                    ),
                  if (!active)
                    OutlinedButton(
                      onPressed: () async {
                        await appState.updateSubscription(
                          s.id,
                          status: 'active',
                        );
                        await _log('reactivated');
                      },
                      child: const Text('Reactivate'),
                    ),
                  if (s.status != 'cancelled')
                    OutlinedButton(
                      onPressed: () async {
                        if (await confirmAction(
                          context,
                          title: 'Mark as cancelled?',
                          message:
                              'This records that you cancelled with the '
                              'provider. LifeOS cannot cancel it for you.',
                          confirmLabel: 'Mark cancelled',
                        )) {
                          await appState.updateSubscription(
                            s.id,
                            status: 'cancelled',
                          );
                          await _log('cancelled');
                        }
                      },
                      child: const Text('Cancel'),
                    ),
                ],
              ),
              const SectionHeader('Payments'),
              GlassCard(
                child: payments.isEmpty
                    ? const ListTile(title: Text('No payments recorded yet.'))
                    : Column(
                        children: [
                          for (final payment in payments)
                            ListTile(
                              title: Text(
                                Money.format(
                                  payment.amountMinor,
                                  currency: payment.currency,
                                ),
                              ),
                              subtitle: Text(
                                'Paid ${DateFormat('d MMM yyyy').format(payment.occurredAt)}'
                                ' · ${appState.accountById(payment.accountId)?.name ?? ''}',
                              ),
                            ),
                        ],
                      ),
              ),
              if (events.isNotEmpty) ...[
                const SectionHeader('History'),
                GlassCard(
                  child: Column(
                    children: [
                      for (final event in events)
                        ListTile(
                          dense: true,
                          title: Text(
                            [event.text('action'), event.str('detail')]
                                .whereType<String>()
                                .where((t) => t.isNotEmpty)
                                .join(' · '),
                          ),
                          subtitle: Text(
                            DateFormat('d MMM yyyy, HH:mm')
                                .format(event.date('at') ?? event.createdAt),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
