import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/alarms/alarms_screen.dart';
import 'package:lifeos/features/finance/finance_forms.dart';
import 'package:lifeos/features/focus/focus_screen.dart';
import 'package:lifeos/features/habits/habits_screens.dart';
import 'package:lifeos/features/notes/notes_screens.dart';

Future<void> showQuickAddSheet(BuildContext context, AppState appState) async {
  final action = await showModalBottomSheet<_QuickAction>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => const _QuickAddSheet(),
  );
  if (action == null || !context.mounted) return;
  final device = appState.deviceReminders;
  final page = switch (action) {
    _QuickAction.expense => FinanceEntryForm(
      appState: appState,
      initialType: FinanceEntryType.expense,
    ),
    _QuickAction.income => FinanceEntryForm(
      appState: appState,
      initialType: FinanceEntryType.income,
    ),
    _QuickAction.transfer => TransferForm(appState: appState),
    _QuickAction.task => TaskForm(appState: appState),
    _QuickAction.academic => TaskForm(
      appState: appState,
      initialKind: TaskKind.academic,
    ),
    _QuickAction.note => NoteEditor(appState: appState),
    _QuickAction.habit => HabitForm(appState: appState),
    _QuickAction.goal => GoalForm(appState: appState),
    _QuickAction.person => PersonForm(appState: appState),
    _QuickAction.subscription => SubscriptionForm(appState: appState),
    _QuickAction.alarm => AlarmForm(
      appState: appState,
      device: device is DeviceReminders ? device : null,
    ),
    _QuickAction.focus => FocusScreen(appState: appState),
  };
  await Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => page));
}

enum _QuickAction {
  expense,
  income,
  transfer,
  task,
  academic,
  note,
  habit,
  goal,
  subscription,
  person,
  alarm,
  focus,
}

class _QuickAddSheet extends StatelessWidget {
  const _QuickAddSheet();

  @override
  Widget build(BuildContext context) {
    const groups = <(String, List<(_QuickAction, IconData, String)>)>[
      (
        'Money',
        [
          (_QuickAction.expense, Icons.south_east_rounded, 'Expense'),
          (_QuickAction.income, Icons.north_east_rounded, 'Income'),
          (_QuickAction.transfer, Icons.swap_horiz_rounded, 'Transfer'),
          (_QuickAction.subscription, Icons.autorenew_rounded, 'Subscription'),
        ],
      ),
      (
        'Plan',
        [
          (_QuickAction.task, Icons.check_circle_outline_rounded, 'Task'),
          (_QuickAction.academic, Icons.school_outlined, 'Academic'),
          (_QuickAction.alarm, Icons.alarm_add_rounded, 'Alarm'),
          (_QuickAction.goal, Icons.flag_outlined, 'Goal'),
        ],
      ),
      (
        'Life',
        [
          (_QuickAction.note, Icons.edit_note_rounded, 'Note'),
          (_QuickAction.habit, Icons.repeat_rounded, 'Habit'),
          (_QuickAction.focus, Icons.timer_outlined, 'Focus'),
          (_QuickAction.person, Icons.person_add_alt_1_rounded, 'Person'),
        ],
      ),
    ];
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add to LifeOS', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              for (final (title, items) in groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 16, 2, 10),
                  child: Text(
                    title.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, item) in items.indexed) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Pressable(
                          onTap: () => Navigator.pop(context, item.$1),
                          child: Column(
                            children: [
                              IconTile(item.$2, size: 56),
                              const SizedBox(height: 7),
                              Text(
                                item.$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class FinanceEntryForm extends StatefulWidget {
  const FinanceEntryForm({
    required this.appState,
    required this.initialType,
    super.key,
  });

  final AppState appState;
  final FinanceEntryType initialType;

  @override
  State<FinanceEntryForm> createState() => _FinanceEntryFormState();
}

class _FinanceEntryFormState extends State<FinanceEntryForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  late FinanceEntryType _type = widget.initialType;
  String _category = 'Food and Drinks';
  late String _accountId = widget.appState.accounts.first.id;
  DateTime _date = DateTime.now();
  bool _saving = false;

  static const _expenseCategories = [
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
    'Other',
  ];

  static const _incomeCategories = [
    'Salary',
    'Freelance',
    'Business',
    'Gift',
    'Refund',
    'Other',
  ];

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.appState.addFinanceEntry(
        type: _type,
        amountMinor: Money.parseMinor(_amount.text),
        currency: 'PKR',
        description: _description.text,
        category: _category,
        accountId: _accountId,
        occurredAt: _date,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_type == FinanceEntryType.expense ? 'Expense' : 'Income'} saved',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = _type == FinanceEntryType.expense
        ? _expenseCategories
        : _incomeCategories;
    return FormScaffold(
      title: _type == FinanceEntryType.expense ? 'New expense' : 'New income',
      saveLabel: 'Save record',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<FinanceEntryType>(
              segments: const [
                ButtonSegment(
                  value: FinanceEntryType.expense,
                  label: Text('Expense'),
                ),
                ButtonSegment(
                  value: FinanceEntryType.income,
                  label: Text('Income'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) {
                setState(() {
                  _type = selection.first;
                  _category = _type == FinanceEntryType.expense
                      ? _expenseCategories.first
                      : _incomeCategories.first;
                });
              },
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: Theme.of(context).textTheme.displaySmall,
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: 'Rs. ',
                hintText: '0.00',
              ),
              validator: (value) {
                try {
                  Money.parseMinor(value ?? '');
                  return null;
                } on FormatException catch (error) {
                  return error.message.toString();
                }
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'What was this for?',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Add a short description.'
                  : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: categories
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _category = value!),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _accountId,
              decoration: const InputDecoration(labelText: 'Account'),
              items: widget.appState.accounts
                  .map(
                    (account) => DropdownMenuItem(
                      value: account.id,
                      child: Text('${account.name} · ${account.currency}'),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _accountId = value!),
            ),
            const SizedBox(height: 14),
            DateField(
              label: 'Transaction date',
              date: _date,
              onChanged: (value) => setState(() => _date = value),
            ),
            const SizedBox(height: 14),
            Text(
              _date.isAfter(DateTime.now())
                  ? 'Future entries are planned and are not counted as actual spending.'
                  : 'This record updates the dashboard and ledger immediately.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TaskForm extends StatefulWidget {
  const TaskForm({
    required this.appState,
    super.key,
    this.initialKind = TaskKind.personal,
  });

  final AppState appState;
  final TaskKind initialKind;

  @override
  State<TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<TaskForm> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _subject = TextEditingController();
  late TaskKind _kind = widget.initialKind;
  DateTime? _dueAt;
  int _priority = 0;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.appState.addTask(
        title: _title.text,
        kind: _kind,
        priority: _priority,
        dueAt: _dueAt,
        subject: _kind == TaskKind.academic ? _subject.text : null,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: _kind == TaskKind.personal ? 'New task' : 'New academic item',
      saveLabel: 'Add to plan',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<TaskKind>(
              segments: const [
                ButtonSegment(
                  value: TaskKind.personal,
                  label: Text('Personal'),
                ),
                ButtonSegment(
                  value: TaskKind.academic,
                  label: Text('Education'),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (selection) =>
                  setState(() => _kind = selection.first),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _kind == TaskKind.personal
                    ? 'Task'
                    : 'Academic item',
                hintText: _kind == TaskKind.personal
                    ? 'Buy groceries'
                    : 'Database Systems quiz',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Give this item a title.'
                  : null,
            ),
            if (_kind == TaskKind.academic) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _subject,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Subject',
                  hintText: 'Database Systems',
                ),
              ),
            ],
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: _priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: const [
                DropdownMenuItem(value: 0, child: Text('None')),
                DropdownMenuItem(value: 1, child: Text('Low')),
                DropdownMenuItem(value: 2, child: Text('Medium')),
                DropdownMenuItem(value: 3, child: Text('High')),
                DropdownMenuItem(value: 4, child: Text('Urgent')),
              ],
              onChanged: (value) => setState(() => _priority = value!),
            ),
            const SizedBox(height: 14),
            DateField(
              label: 'Due date (optional)',
              date: _dueAt,
              onChanged: (value) => setState(() => _dueAt = value),
              onClear: () => setState(() => _dueAt = null),
            ),
          ],
        ),
      ),
    );
  }
}

class GoalForm extends StatefulWidget {
  const GoalForm({required this.appState, super.key});

  final AppState appState;

  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _target = TextEditingController();
  final _current = TextEditingController(text: '0');
  final _unit = TextEditingController(text: '%');
  String _category = 'Personal development';
  DateTime? _targetDate;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
    _current.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.appState.addGoal(
        title: _title.text,
        category: _category,
        targetValue: double.parse(_target.text),
        currentValue: double.parse(_current.text),
        unit: _unit.text,
        targetDate: _targetDate,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: 'New measurable goal',
      saveLabel: 'Create goal',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Goal',
                hintText: 'What result do you want?',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Give your goal a clear title.'
                  : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items:
                  const [
                        'Personal development',
                        'Education',
                        'Career',
                        'Finance',
                        'Fitness',
                        'Business',
                        'Travel',
                      ]
                      .map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      )
                      .toList(),
              onChanged: (value) => setState(() => _category = value!),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _current,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Current'),
                    validator: _numberValidator,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _target,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Target'),
                    validator: _numberValidator,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _unit,
              decoration: const InputDecoration(
                labelText: 'Unit',
                hintText: 'pages, PKR, km, hours, %',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Add the measurement unit.'
                  : null,
            ),
            const SizedBox(height: 14),
            DateField(
              label: 'Target date (optional)',
              date: _targetDate,
              onChanged: (value) => setState(() => _targetDate = value),
              onClear: () => setState(() => _targetDate = null),
            ),
          ],
        ),
      ),
    );
  }

  String? _numberValidator(String? value) {
    final number = double.tryParse(value ?? '');
    return number == null || number < 0 ? 'Enter a valid number.' : null;
  }
}

class PersonForm extends StatefulWidget {
  const PersonForm({required this.appState, super.key});

  final AppState appState;

  @override
  State<PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends State<PersonForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  String _relationship = 'Friend';
  DateTime? _birthday;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.appState.addPerson(
        name: _name.text,
        relationship: _relationship,
        birthday: _birthday,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: 'New person',
      saveLabel: 'Save profile',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name or nickname'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? 'Add a name.' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _relationship,
              decoration: const InputDecoration(labelText: 'Relationship'),
              items:
                  const ['Friend', 'Family', 'Colleague', 'Classmate', 'Other']
                      .map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      )
                      .toList(),
              onChanged: (value) => setState(() => _relationship = value!),
            ),
            const SizedBox(height: 14),
            DateField(
              label: 'Birthday (optional)',
              date: _birthday,
              onChanged: (value) => setState(() => _birthday = value),
              onClear: () => setState(() => _birthday = null),
            ),
          ],
        ),
      ),
    );
  }
}

class SubscriptionForm extends StatefulWidget {
  const SubscriptionForm({required this.appState, super.key});

  final AppState appState;

  @override
  State<SubscriptionForm> createState() => _SubscriptionFormState();
}

class _SubscriptionFormState extends State<SubscriptionForm> {
  final _formKey = GlobalKey<FormState>();
  final _service = TextEditingController();
  final _plan = TextEditingController();
  final _price = TextEditingController();
  DateTime _nextRenewal = DateTime.now().add(const Duration(days: 30));
  String _cycle = 'monthly';
  bool _unknownPrice = false;
  bool _saving = false;

  @override
  void dispose() {
    _service.dispose();
    _plan.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.appState.addSubscription(
        serviceName: _service.text,
        plan: _plan.text,
        priceMinor: _unknownPrice ? null : Money.parseMinor(_price.text),
        currency: 'PKR',
        nextRenewal: _nextRenewal,
        cycle: _cycle,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: 'New subscription',
      saveLabel: 'Track subscription',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _service,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Service',
                hintText: 'Discord, Spotify, hosting...',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Add the service name.'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _plan,
              decoration: const InputDecoration(
                labelText: 'Plan or description',
                hintText: 'Optional',
              ),
            ),
            const SizedBox(height: 14),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Price is unknown'),
              value: _unknownPrice,
              onChanged: (value) => setState(() => _unknownPrice = value),
            ),
            if (!_unknownPrice) ...[
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Expected price',
                  prefixText: 'Rs. ',
                ),
                validator: (value) {
                  if (_unknownPrice) return null;
                  try {
                    Money.parseMinor(value ?? '');
                    return null;
                  } on FormatException catch (error) {
                    return error.message.toString();
                  }
                },
              ),
              const SizedBox(height: 14),
            ],
            DropdownButtonFormField<String>(
              initialValue: _cycle,
              decoration: const InputDecoration(labelText: 'Billing cycle'),
              items: const [
                DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                DropdownMenuItem(value: 'quarterly', child: Text('Quarterly')),
                DropdownMenuItem(value: 'annual', child: Text('Annual')),
                DropdownMenuItem(
                  value: 'one-time',
                  child: Text('One-time expiry'),
                ),
              ],
              onChanged: (value) => setState(() => _cycle = value!),
            ),
            const SizedBox(height: 14),
            DateField(
              label: 'Next renewal',
              date: _nextRenewal,
              onChanged: (value) => setState(() => _nextRenewal = value),
            ),
            const SizedBox(height: 12),
            Text(
              'Tracking a renewal never charges the account. A payment becomes spending only after you confirm it.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FormScaffold extends StatelessWidget {
  const FormScaffold({
    required this.title,
    required this.saveLabel,
    required this.saving,
    required this.onSave,
    required this.child,
    super.key,
  });

  final String title;
  final String saveLabel;
  final bool saving;
  final VoidCallback onSave;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: child,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: FilledButton(
            onPressed: saving ? null : onSave,
            child: saving
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(saveLabel),
          ),
        ),
      ),
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({
    required this.label,
    required this.date,
    required this.onChanged,
    this.onClear,
    super.key,
  });

  final String label;
  final DateTime? date;
  final ValueChanged<DateTime> onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        tileColor: Theme.of(context).inputDecorationTheme.fillColor,
        leading: const Icon(Icons.calendar_today_outlined),
        title: Text(label),
        subtitle: Text(
          date == null
              ? 'Not set'
              : MaterialLocalizations.of(context).formatMediumDate(date!),
        ),
        trailing: onClear != null && date != null
            ? IconButton(
                tooltip: 'Clear date',
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded),
              )
            : const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: date ?? DateTime.now(),
            firstDate: DateTime(1900),
            lastDate: DateTime.now().add(const Duration(days: 3650)),
          );
          if (picked != null) onChanged(picked);
        },
      ),
    );
  }
}
