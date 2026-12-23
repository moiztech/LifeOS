import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/forms/quick_forms.dart';

const spendingCategories = [
  'Food and Drinks',
  'Transport',
  'Housing',
  'Utilities',
  'Education',
  'Shopping',
  'Entertainment',
  'Health',
  'Family',
  'Business',
  'Travel',
  'Gifts',
  'Charity',
  'Subscriptions',
  'Fees',
  'Other',
];

String? _requiredAmount(String? value, {bool allowZero = false}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return 'Enter an amount.';
  final number = num.tryParse(text.replaceAll(',', ''));
  if (number == null || !number.isFinite) return 'Enter a valid amount.';
  if (allowZero ? number < 0 : number <= 0) {
    return allowZero ? 'Cannot be negative.' : 'Enter a positive amount.';
  }
  return null;
}

int _minor(String text) {
  final number = num.parse(text.replaceAll(',', '').trim());
  return (number * 100).round();
}

class AccountForm extends StatefulWidget {
  const AccountForm({required this.appState, super.key});

  final AppState appState;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _opening = TextEditingController(text: '0');
  String _type = 'bank';
  late String _currency = widget.appState.defaultCurrency;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.appState.addAccount(
        name: _name.text,
        type: _type,
        currency: _currency,
        openingMinor: _minor(_opening.text),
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
      title: 'New account',
      saveLabel: 'Save account',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Meezan current, JazzCash, Visa card',
              ),
              validator: (value) =>
                  (value?.trim().isEmpty ?? true) ? 'Enter a name.' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final entry in accountTypes.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _type = value!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              decoration: const InputDecoration(labelText: 'Currency'),
              items: [
                for (final code in supportedCurrencies)
                  DropdownMenuItem(value: code, child: Text(code)),
              ],
              onChanged: (value) => setState(() => _currency = value!),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _opening,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: _type == 'credit_card'
                    ? 'Amount currently owed'
                    : 'Opening balance',
                helperText: 'Use 0 if unknown; you can reconcile later.',
              ),
              validator: (value) => _requiredAmount(value, allowZero: true),
            ),
            const SizedBox(height: 16),
            Text(
              'LifeOS never asks for banking credentials. Balances come only '
              'from records you enter.',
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

class TransferForm extends StatefulWidget {
  const TransferForm({required this.appState, super.key});

  final AppState appState;

  @override
  State<TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<TransferForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _fee = TextEditingController();
  final _note = TextEditingController();
  String? _from;
  String? _to;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final accounts = widget.appState.accounts;
    if (accounts.length >= 2) {
      _from = accounts[1].id;
      _to = accounts[0].id;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _fee.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final from = widget.appState.accountById(_from!)!;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.appState.addTransfer(
        fromAccountId: _from!,
        toAccountId: _to!,
        amountMinor: _minor(_amount.text),
        currency: from.currency,
        occurredAt: _date,
        feeMinor: _fee.text.trim().isEmpty ? null : _minor(_fee.text),
        note: _note.text,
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
    final accounts = widget.appState.accounts;
    if (accounts.length < 2) {
      return Scaffold(
        appBar: AppBar(title: const Text('Transfer')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: EmptyCard(
              icon: Icons.swap_horiz_rounded,
              title: 'Add a second account first',
              message: 'A transfer moves money between two of your accounts.',
              actionLabel: 'Add account',
              onAction: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => AccountForm(appState: widget.appState),
                ),
              ),
            ),
          ),
        ),
      );
    }
    List<DropdownMenuItem<String>> items() => [
      for (final account in accounts)
        DropdownMenuItem(
          value: account.id,
          child: Text('${account.name} · ${account.currency}'),
        ),
    ];
    return FormScaffold(
      title: 'Transfer between accounts',
      saveLabel: 'Save transfer',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _from,
              decoration: const InputDecoration(labelText: 'From'),
              items: items(),
              onChanged: (value) => setState(() => _from = value),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _to,
              decoration: const InputDecoration(labelText: 'To'),
              items: items(),
              onChanged: (value) => setState(() => _to = value),
              validator: (value) {
                if (value == null || _from == null) return 'Choose accounts.';
                if (value == _from) return 'Choose two different accounts.';
                final from = widget.appState.accountById(_from!)!;
                final to = widget.appState.accountById(value)!;
                if (from.currency != to.currency) {
                  return 'Both accounts must use the same currency.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Amount'),
              validator: _requiredAmount,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Fee (optional)',
                helperText: 'Recorded as a separate expense on the source.',
              ),
              validator: (value) => (value?.trim().isEmpty ?? true)
                  ? null
                  : _requiredAmount(value, allowZero: true),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            const SizedBox(height: 12),
            DateField(
              label: 'Date',
              date: _date,
              onChanged: (value) => setState(() => _date = value),
            ),
            const SizedBox(height: 16),
            Text(
              'A transfer is not income or spending: one account decreases '
              'and the other increases by the same amount.',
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

class BudgetForm extends StatefulWidget {
  const BudgetForm({required this.appState, super.key});

  final AppState appState;

  @override
  State<BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<BudgetForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  String? _category;
  BudgetPeriod _period = BudgetPeriod.monthly;
  late String _currency = widget.appState.defaultCurrency;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.appState.putDoc(
        Collections.budgets,
        Budget.toData(
          name: _category ?? 'All spending',
          category: _category,
          amountMinor: _minor(_amount.text),
          currency: _currency,
          period: _period,
        ),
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
      title: 'New budget',
      saveLabel: 'Save budget',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String?>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Covers'),
              items: [
                const DropdownMenuItem(child: Text('All spending')),
                for (final category in spendingCategories)
                  DropdownMenuItem(value: category, child: Text(category)),
              ],
              onChanged: (value) => setState(() => _category = value),
            ),
            const SizedBox(height: 12),
            SegmentedButton<BudgetPeriod>(
              segments: const [
                ButtonSegment(
                  value: BudgetPeriod.weekly,
                  label: Text('Weekly'),
                ),
                ButtonSegment(
                  value: BudgetPeriod.monthly,
                  label: Text('Monthly'),
                ),
              ],
              selected: {_period},
              onSelectionChanged: (value) =>
                  setState(() => _period = value.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Limit'),
                    validator: _requiredAmount,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _currency,
                    decoration: const InputDecoration(labelText: 'Currency'),
                    items: [
                      for (final code in supportedCurrencies)
                        DropdownMenuItem(value: code, child: Text(code)),
                    ],
                    onChanged: (value) => setState(() => _currency = value!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Only recorded purchases count. Transfers, repayments and '
              'expected bills are excluded.',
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

class DebtForm extends StatefulWidget {
  const DebtForm({required this.appState, super.key, this.person});

  final AppState appState;
  final PersonProfile? person;

  @override
  State<DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends State<DebtForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late final _name = TextEditingController(text: widget.person?.name ?? '');
  late String? _personId = widget.person?.id;
  DebtDirection _direction = DebtDirection.lent;
  String? _accountId;
  DateTime _issued = DateTime.now();
  DateTime? _due;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.appState.accounts.isNotEmpty) {
      _accountId = widget.appState.accounts.first.id;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final account = _accountId == null
        ? null
        : widget.appState.accountById(_accountId!);
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.appState.putDoc(
        Collections.debts,
        Debt.toData(
          personName: _name.text.trim(),
          personId: _personId,
          direction: _direction,
          principalMinor: _minor(_amount.text),
          currency: account?.currency ?? widget.appState.defaultCurrency,
          accountId: _accountId,
          issuedAt: _issued,
          dueAt: _due,
          note: _note.text.trim(),
        ),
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
    final people = widget.appState.people;
    return FormScaffold(
      title: 'Money lent or borrowed',
      saveLabel: 'Save record',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<DebtDirection>(
              segments: const [
                ButtonSegment(value: DebtDirection.lent, label: Text('I lent')),
                ButtonSegment(
                  value: DebtDirection.borrowed,
                  label: Text('I borrowed'),
                ),
              ],
              selected: {_direction},
              onSelectionChanged: (value) =>
                  setState(() => _direction = value.first),
            ),
            const SizedBox(height: 12),
            if (people.isNotEmpty && widget.person == null) ...[
              DropdownButtonFormField<String?>(
                initialValue: _personId,
                decoration: const InputDecoration(labelText: 'Person'),
                items: [
                  const DropdownMenuItem(child: Text('Someone else')),
                  for (final person in people)
                    DropdownMenuItem(
                      value: person.id,
                      child: Text(person.name),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _personId = value;
                  if (value != null) {
                    _name.text = people.firstWhere((p) => p.id == value).name;
                  }
                }),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _name,
              enabled: _personId == null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (value) =>
                  (value?.trim().isEmpty ?? true) ? 'Enter a name.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Amount'),
              validator: _requiredAmount,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _accountId,
              decoration: InputDecoration(
                labelText: _direction == DebtDirection.lent
                    ? 'Paid from'
                    : 'Received into',
              ),
              items: [
                const DropdownMenuItem(child: Text('Not through an account')),
                for (final account in widget.appState.accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text('${account.name} · ${account.currency}'),
                  ),
              ],
              onChanged: (value) => setState(() => _accountId = value),
            ),
            const SizedBox(height: 12),
            DateField(
              label: 'Date',
              date: _issued,
              onChanged: (value) => setState(() => _issued = value),
            ),
            const SizedBox(height: 12),
            DateField(
              label: 'Expected repayment (optional)',
              date: _due,
              onChanged: (value) => setState(() => _due = value),
              onClear: () => setState(() => _due = null),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Records a repayment against a debt. Returns true if one was saved.
Future<bool> showRepaymentDialog(
  BuildContext context,
  AppState appState,
  Debt debt,
) async {
  final formKey = GlobalKey<FormState>();
  final amount = await showDialog<int>(
    context: context,
    builder: (context) => ControllerScope(
      initialTexts: [(debt.outstandingMinor / 100).toStringAsFixed(2)],
      builder: (context, controllers) {
        final controller = controllers[0];
        return AlertDialog(
          title: Text(
            debt.direction == DebtDirection.lent
                ? '${debt.personName} repaid'
                : 'I repaid ${debt.personName}',
          ),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Amount',
                helperText:
                    'Outstanding ${Money.format(debt.outstandingMinor, currency: debt.currency)}',
              ),
              validator: (value) {
                final error = _requiredAmount(value);
                if (error != null) return error;
                if (_minor(value!) > debt.outstandingMinor) {
                  return 'More than the outstanding balance.';
                }
                return null;
              },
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
                  Navigator.pop(context, _minor(controller.text));
                }
              },
              child: const Text('Record'),
            ),
          ],
        );
      },
    ),
  );
  if (amount == null || !context.mounted) return false;
  return runGuarded(
    context,
    () => appState.putDoc(
      Collections.debts,
      debt.withPayment(DebtPayment(amountMinor: amount, at: DateTime.now())),
      id: debt.id,
    ),
    success: 'Repayment recorded.',
  );
}
