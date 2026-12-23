import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/alarms/alarm_challenge.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';
import 'package:lifeos/features/education/education_logic.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/focus/focus_logic.dart';
import 'package:lifeos/features/habits/habit_logic.dart';

/// Built with `--dart-define=LIFEOS_DEMO=true`: loads sample data once, on
/// the first launch, for showing the app.
const demoBuild = bool.fromEnvironment('LIFEOS_DEMO');

const _idsKey = 'demo.ids';
const _autoKey = 'demo.autoloaded';

/// Whether sample data is currently loaded (and can be removed).
Future<bool> hasDemoData(AppState s) async =>
    (await s.repository.readSetting(_idsKey) ?? '').isNotEmpty;

/// Loads the sample data on the first launch of a demo build.
Future<void> autoLoadDemoData(AppState s) async {
  if (!demoBuild || s.errorMessage != null) return;
  if (await s.repository.readSetting(_autoKey) == 'true') return;
  await s.repository.writeSetting(_autoKey, 'true');
  await loadDemoData(s);
}

int _rs(num rupees) => (rupees * 100).round();

/// Fills every module with realistic sample records: six months of money,
/// tasks, goals, habits with streaks, notes, focus, classes and alarms.
/// Every record it creates is remembered so [removeDemoData] can take
/// exactly those away again.
Future<void> loadDemoData(AppState s, {DateTime? now}) async {
  if (await hasDemoData(s)) return;
  final repo = s.repository;
  final before = _Snapshot.of(s);
  final today = now ?? DateTime.now();
  final day = dateOnly(today);
  final random = Random(42);
  const pkr = 'PKR';
  DateTime daysAgo(int n, [int hour = 12, int minute = 0]) =>
      DateTime(day.year, day.month, day.day - n, hour, minute);
  DateTime inDays(int n, [int hour = 0, int minute = 0]) =>
      DateTime(day.year, day.month, day.day + n, hour, minute);

  // ------------------------------------------------------------- accounts
  await repo.addAccount(
    name: 'Meezan Bank',
    type: 'bank',
    currency: pkr,
    openingMinor: _rs(240000),
  );
  await repo.addAccount(
    name: 'JazzCash',
    type: 'wallet',
    currency: pkr,
    openingMinor: _rs(6500),
  );
  await repo.addAccount(
    name: 'Savings',
    type: 'savings',
    currency: pkr,
    openingMinor: _rs(135000),
  );
  final accounts = await repo.accounts();
  String accountId(String name) => accounts.lastWhere((a) => a.name == name).id;
  final bank = accountId('Meezan Bank');
  final wallet = accountId('JazzCash');
  final savings = accountId('Savings');
  // Cash spending goes to the account the app started with, if any.
  final cashId =
      accounts.where((a) => before.accounts.contains(a.id)).firstOrNull?.id ??
      wallet;

  // ------------------------------------------------------------- ledger
  Future<void> spend(
    String what,
    String category,
    num amount,
    DateTime at, {
    String? from,
  }) async {
    if (at.isAfter(today)) return;
    await repo.addFinanceEntry(
      type: FinanceEntryType.expense,
      amountMinor: _rs(amount),
      currency: pkr,
      description: what,
      category: category,
      accountId: from ?? bank,
      occurredAt: at,
    );
  }

  Future<void> earn(
    String what,
    String category,
    num amount,
    DateTime at,
  ) async {
    if (at.isAfter(today)) return;
    await repo.addFinanceEntry(
      type: FinanceEntryType.income,
      amountMinor: _rs(amount),
      currency: pkr,
      description: what,
      category: category,
      accountId: bank,
      occurredAt: at,
    );
  }

  for (var m = 5; m >= 0; m--) {
    final month = DateTime(day.year, day.month - m);
    DateTime on(int d, [int hour = 12]) =>
        DateTime(month.year, month.month, d, hour, random.nextInt(60));
    await earn('Salary · Arbisoft', 'Salary', 185000, on(1, 10));
    if (m.isEven) {
      await earn(
        'Upwork · mobile app milestone',
        'Freelance',
        42000 + random.nextInt(6) * 4000,
        on(14, 18),
      );
    }
    await spend('House rent', 'Housing', 55000, on(2, 9));
    await spend(
      'K-Electric bill',
      'Utilities',
      9800 + random.nextInt(60) * 100,
      on(6, 11),
    );
    await spend(
      'Sui Gas bill',
      'Utilities',
      2400 + random.nextInt(20) * 100,
      on(7, 11),
    );
    await spend('Nayatel fiber', 'Utilities', 4200, on(5, 20));
    await spend('Netflix', 'Subscriptions', 1100, on(9, 21));
    await spend('Spotify Premium', 'Subscriptions', 349, on(12, 8));
    await spend('Gym membership', 'Health', 6000, on(3, 7));
    await spend('Sent to Ammi', 'Family', 25000, on(4, 19));
    for (final week in [3, 10, 17, 24]) {
      await spend(
        ['Imtiaz groceries', 'Carrefour groceries', 'Al-Fatah groceries'][week %
            3],
        'Food and Drinks',
        6200 + random.nextInt(40) * 100,
        on(week, 18),
      );
      await spend(
        'Fuel · PSO',
        'Transport',
        4500 + random.nextInt(15) * 100,
        on(week + 1, 8),
      );
    }
    for (final d in [6, 13, 20, 27]) {
      await spend(
        [
          'Kolachi dinner',
          'Coffee · Gloria Jean\'s',
          'Savour Foods',
          'Butt Karahi',
        ][d % 4],
        'Food and Drinks',
        1200 + random.nextInt(30) * 100,
        on(d, 21),
        from: d.isEven ? wallet : cashId,
      );
      await spend(
        'Careem ride',
        'Transport',
        450 + random.nextInt(10) * 50,
        on(d + 1, 9),
        from: wallet,
      );
    }
    if (m % 2 == 1) {
      await spend(
        'Daraz order',
        'Shopping',
        3500 + random.nextInt(50) * 100,
        on(16, 22),
        from: wallet,
      );
    }
    if (m == 3) {
      await spend('Sapphire · winter clothes', 'Shopping', 14800, on(19, 17));
    }
    if (m == 2) {
      await spend('Pharmacy', 'Health', 2350, on(11, 13), from: cashId);
    }
    if (m == 1) {
      await spend('Udemy · Flutter course', 'Education', 2900, on(8, 22));
    }
    await repo.addTransfer(
      fromAccountId: bank,
      toAccountId: savings,
      amountMinor: _rs(30000),
      currency: pkr,
      occurredAt: on(2, 10),
      note: 'Monthly saving',
    );
    if (on(15).isBefore(today)) {
      await repo.addTransfer(
        fromAccountId: bank,
        toAccountId: wallet,
        amountMinor: _rs(10000),
        currency: pkr,
        occurredAt: on(15, 12),
      );
    }
  }
  // This week, so Home and the ledger look alive.
  await spend(
    'Chai and paratha',
    'Food and Drinks',
    380,
    daysAgo(0, 9, 15),
    from: cashId,
  );
  await spend(
    'Careem ride',
    'Transport',
    620,
    daysAgo(1, 18, 40),
    from: wallet,
  );
  await spend(
    'Lunch · Salt\'n Pepper',
    'Food and Drinks',
    2150,
    daysAgo(2, 14),
    from: wallet,
  );

  // ------------------------------------------------------------- budgets
  for (final (name, category, amount) in [
    ('Food', 'Food and Drinks', 38000),
    ('Transport', 'Transport', 24000),
    ('Shopping', 'Shopping', 12000),
    ('Bills', 'Utilities', 20000),
  ]) {
    await repo.putDocument(
      Collections.budgets,
      Budget.toData(
        name: name,
        category: category,
        amountMinor: _rs(amount),
        currency: pkr,
        period: BudgetPeriod.monthly,
      ),
    );
  }

  // ------------------------------------------------------------- debts
  await repo.putDocument(
    Collections.debts,
    Debt.toData(
      personName: 'Hamza',
      direction: DebtDirection.lent,
      principalMinor: _rs(8000),
      currency: pkr,
      accountId: wallet,
      issuedAt: daysAgo(12),
      dueAt: inDays(5),
      note: 'Concert tickets',
    ),
  );
  await repo.putDocument(
    Collections.debts,
    Debt.toData(
      personName: 'Bilal',
      direction: DebtDirection.borrowed,
      principalMinor: _rs(5000),
      currency: pkr,
      accountId: cashId,
      issuedAt: daysAgo(20),
      dueAt: inDays(10),
    ),
  );

  // ------------------------------------------------------------- subscriptions
  for (final (name, plan, price, renew, cycle) in [
    ('Netflix', 'Standard', 1100, 6, 'monthly'),
    ('Spotify', 'Premium Individual', 349, 3, 'monthly'),
    ('YouTube Premium', 'Individual', 479, 11, 'monthly'),
    ('ChatGPT', 'Plus', 5600, 18, 'monthly'),
    ('Canva', 'Pro', 11500, 96, 'yearly'),
    ('Gym', 'Shapes · monthly', 6000, 2, 'monthly'),
  ]) {
    await repo.addSubscription(
      serviceName: name,
      plan: plan,
      priceMinor: _rs(price),
      currency: pkr,
      nextRenewal: inDays(renew),
      cycle: cycle,
    );
  }

  // ------------------------------------------------------------- tasks
  for (final (title, kind, priority, due, subject) in [
    ('Pay K-Electric bill', TaskKind.personal, 3, inDays(0, 17), null),
    ('Call Ammi', TaskKind.personal, 2, inDays(0, 20), null),
    (
      'Data Structures assignment 3',
      TaskKind.academic,
      3,
      inDays(1, 23, 59),
      'Data Structures',
    ),
    ('Book car service', TaskKind.personal, 1, inDays(3), null),
    (
      'Linear Algebra quiz prep',
      TaskKind.academic,
      2,
      inDays(2, 9),
      'Linear Algebra',
    ),
    ('Renew CNIC', TaskKind.personal, 2, inDays(9), null),
    ('Send invoice to client', TaskKind.personal, 3, daysAgo(1, 18), null),
    (
      'Technical writing draft',
      TaskKind.academic,
      2,
      inDays(6),
      'Technical Writing',
    ),
    ('Plan Hunza trip', TaskKind.personal, 1, null, null),
  ]) {
    await repo.addTask(
      title: title,
      kind: kind,
      priority: priority,
      dueAt: due,
      subject: subject,
    );
  }
  for (final title in ['Buy groceries', 'Submit lab report', 'Pay rent']) {
    await repo.addTask(
      title: title,
      kind: TaskKind.personal,
      priority: 2,
      dueAt: daysAgo(2),
    );
    final task = (await repo.tasks()).lastWhere((t) => t.title == title);
    await repo.toggleTask(task);
  }

  // ------------------------------------------------------------- goals
  for (final (title, category, target, current, unit, due) in [
    ('Emergency fund', 'Finance', 300.0, 165.0, 'k PKR', inDays(120)),
    ('Read 24 books', 'Learning', 24.0, 11.0, 'books', inDays(190)),
    ('Run 150 km', 'Health', 150.0, 96.0, 'km', inDays(60)),
    ('New laptop fund', 'Finance', 280.0, 98.0, 'k PKR', inDays(150)),
    ('Finish Flutter course', 'Career', 40.0, 31.0, 'lessons', inDays(25)),
  ]) {
    await repo.addGoal(
      title: title,
      category: category,
      targetValue: target,
      currentValue: current,
      unit: unit,
      targetDate: due,
    );
  }

  // ------------------------------------------------------------- people
  for (final (name, relation, birthday) in [
    ('Ammi', 'Family', DateTime(1968, day.month, day.day + 12)),
    ('Abbu', 'Family', DateTime(1964, 3, 14)),
    ('Ayesha', 'Friend', DateTime(2001, day.month, day.day + 4)),
    ('Hamza', 'Colleague', DateTime(1998, 9, 2)),
    ('Sara', 'Friend', DateTime(2000, 6, 21)),
    ('Bilal', 'Friend', null),
  ]) {
    await repo.addPerson(
      name: name,
      relationship: relation,
      birthday: birthday,
    );
  }

  // ------------------------------------------------------------- habits
  Future<void> habit(
    Map<String, Object?> data,
    bool Function(int daysAgo) done, {
    double Function(int daysAgo)? value,
  }) async {
    final doc = await repo.putDocument(Collections.habits, data);
    for (var n = 0; n < 35; n++) {
      if (!done(n)) continue;
      await repo.putDocument(Collections.habitLogs, {
        'habitId': doc.id,
        'day': dayKey(daysAgo(n)),
        'value': value?.call(n) ?? 1,
      });
    }
  }

  final start = daysAgo(40);
  await habit(
    Habit.toData(name: 'Read 20 minutes', startDate: start),
    (n) => n < 12 || (n > 13 && n % 3 != 0),
  );
  await habit(
    Habit.toData(
      name: 'Drink water',
      kind: HabitKind.count,
      target: 8,
      unit: 'glasses',
      startDate: start,
    ),
    (n) => n > 0,
    value: (n) => 5.0 + (n * 7 % 4),
  );
  await habit(
    Habit.toData(name: 'Workout', weekdays: const [1, 3, 5], startDate: start),
    (n) => daysAgo(n).weekday.isOdd && daysAgo(n).weekday < 6 && n != 9,
  );
  await habit(
    Habit.toData(name: 'Meditate', startDate: start),
    (n) => n > 0 && n < 22,
  );
  await habit(
    Habit.toData(name: 'No sugar', startDate: start),
    (n) => n % 5 != 2,
  );
  await repo.putDocument(Collections.routines, {
    'name': 'Morning routine',
    'steps': ['Glass of water', 'Stretch 10 min', 'Plan the day', 'Read'],
  });
  await repo.putDocument(Collections.routines, {
    'name': 'Wind down',
    'steps': ['Phone away', 'Journal', 'Lights off by 11'],
  });

  // ------------------------------------------------------------- notes
  for (final (title, body, pinned, tags) in [
    (
      'Hunza trip plan',
      '- Leave Islamabad Friday 5 am\n- Night stay in Naran\n- Attabad Lake boating\n- Budget: Rs. 60,000 for two',
      true,
      ['travel', 'plans'],
    ),
    (
      'App ideas',
      '- Expense split for flatmates\n- Prayer-time aware focus timer\n- Offline Urdu dictionary',
      true,
      ['ideas'],
    ),
    (
      'Books to read',
      '1. Atomic Habits\n2. Deep Work\n3. The Psychology of Money\n4. Aag ka Darya',
      false,
      ['reading'],
    ),
    (
      'Meeting notes · client',
      'Wants dark mode, offline sync and Urdu support. Next demo on Thursday. Send estimate by Monday.',
      false,
      ['work'],
    ),
    (
      'Grocery list',
      '- Atta 10 kg\n- Doodh\n- Eggs\n- Chicken 2 kg\n- Green tea',
      false,
      ['home'],
    ),
  ]) {
    await repo.putDocument(Collections.notes, {
      'title': title,
      'body': body,
      'pinned': pinned,
      'tags': tags,
    });
  }
  for (final (n, mood, body) in [
    (
      0,
      'Good',
      'Productive morning. Finished the API integration before lunch.',
    ),
    (1, 'Great', 'Ran 8 km, new best pace. Dinner with Ayesha and Sara.'),
    (3, 'Okay', 'Slow day. Too many meetings, but the quiz prep is on track.'),
    (6, 'Good', 'Family day. Ammi made biryani.'),
  ]) {
    await repo.putDocument(Collections.journal, {
      'title': '',
      'body': body,
      'date': daysAgo(n, 22).millisecondsSinceEpoch,
      'mood': mood,
    });
  }

  // ------------------------------------------------------------- education
  final subjects = <String, String>{};
  for (final (name, code, teacher, credits) in [
    ('Data Structures', 'CS-201', 'Dr. Imran Khan', 4.0),
    ('Linear Algebra', 'MTH-231', 'Ms. Fatima Ali', 3.0),
    ('Technical Writing', 'ENG-210', 'Mr. Usman Tariq', 2.0),
  ]) {
    final doc = await repo.putDocument(
      Collections.subjects,
      Subject.toData(
        name: name,
        code: code,
        semester: 'Fall',
        instructor: teacher,
        credits: credits,
      ),
    );
    subjects[name] = doc.id;
    for (var n = 1; n <= 28; n++) {
      final date = daysAgo(n);
      if (date.weekday > 5 || (date.weekday + name.length) % 2 != 0) continue;
      final status = (n + name.length) % 9 == 0
          ? AttendanceStatus.absent
          : AttendanceStatus.attended;
      await repo.putDocument(Collections.attendance, {
        'subjectId': doc.id,
        'day': dayKey(date),
        'status': status.name,
      });
    }
  }
  for (final (subject, title, category, earned, max, weight, n) in [
    ('Data Structures', 'Quiz 1', 'Quiz', 9.0, 10.0, 5.0, 30),
    ('Data Structures', 'Assignment 2', 'Assignment', 18.0, 20.0, 10.0, 12),
    ('Data Structures', 'Midterm', 'Exam', 41.0, 50.0, 30.0, 20),
    ('Linear Algebra', 'Quiz 1', 'Quiz', 7.0, 10.0, 5.0, 25),
    ('Linear Algebra', 'Midterm', 'Exam', 36.0, 50.0, 30.0, 18),
    ('Technical Writing', 'Essay 1', 'Assignment', 17.0, 20.0, 15.0, 15),
  ]) {
    await repo.putDocument(
      Collections.assessments,
      Assessment.toData(
        subjectId: subjects[subject]!,
        title: title,
        category: category,
        earned: earned,
        max: max,
        weight: weight,
        date: daysAgo(n),
      ),
    );
  }

  // ------------------------------------------------------------- focus
  for (var n = 0; n < 7; n++) {
    final sessions = n == 0 ? 1 : 1 + (n * 5 % 3);
    for (var k = 0; k < sessions; k++) {
      final begin = daysAgo(n, 9 + k * 3, 30);
      if (begin.isAfter(today)) continue;
      await repo.putDocument(
        Collections.focusSessions,
        FocusSession.manualEntry(
          label: [
            'Deep work',
            'Data Structures',
            'Reading',
            'Client project',
          ][(n + k) % 4],
          start: begin,
          duration: Duration(minutes: 25 + ((n + k) * 15) % 50),
          existing: const [],
        ),
      );
    }
  }

  // ------------------------------------------------------------- alarms
  // Saved switched off, so the sample never rings on a real phone.
  for (final data in [
    Alarm.toData(
      hour: 6,
      minute: 0,
      label: 'Gym',
      weekdays: const [1, 3, 5],
      enabled: false,
      challenge: AlarmChallenge.math,
      mathDifficulty: MathDifficulty.medium,
      mathCount: 3,
    ),
    Alarm.toData(
      hour: 7,
      minute: 15,
      label: 'Wake up',
      weekdays: const [1, 2, 3, 4, 5],
      enabled: false,
      challenge: AlarmChallenge.math,
      mathDifficulty: MathDifficulty.hard,
      mathCount: 2,
    ),
    Alarm.toData(
      hour: 9,
      minute: 30,
      label: 'Weekend',
      weekdays: const [6, 7],
      enabled: false,
    ),
  ]) {
    await repo.putDocument(Collections.alarms, data);
  }

  await s.refresh(notifyLoading: false);
  final created = _Snapshot.of(s).minus(before);
  await repo.writeSetting(_idsKey, jsonEncode(created));
}

/// Deletes exactly the records [loadDemoData] created. Anything added since,
/// and any account the user has since used, stays.
Future<void> removeDemoData(AppState s) async {
  final raw = await s.repository.readSetting(_idsKey) ?? '';
  if (raw.isEmpty) return;
  final ids = (jsonDecode(raw) as Map<String, Object?>).map(
    (key, value) => MapEntry(key, [for (final id in value! as List) '$id']),
  );
  final repo = s.repository;
  Future<void> each(String key, Future<void> Function(String id) delete) async {
    for (final id in ids[key] ?? const <String>[]) {
      try {
        await delete(id);
      } catch (_) {
        // Still referenced by the user's own records: keep it.
      }
    }
  }

  await each('docs', repo.deleteDocument);
  await each('transfers', repo.deleteTransfer);
  await each(
    'entries',
    (id) => repo.deleteRecord(RecordTable.financeEntries, id),
  );
  await each('tasks', (id) => repo.deleteRecord(RecordTable.tasks, id));
  await each('goals', (id) => repo.deleteRecord(RecordTable.goals, id));
  await each('people', (id) => repo.deleteRecord(RecordTable.people, id));
  await each(
    'subscriptions',
    (id) => repo.deleteRecord(RecordTable.subscriptions, id),
  );
  await each('accounts', (id) => repo.deleteRecord(RecordTable.accounts, id));
  await repo.writeSetting(_idsKey, '');
  await s.refresh(notifyLoading: false);
}

class _Snapshot {
  _Snapshot(this.parts);

  factory _Snapshot.of(AppState s) => _Snapshot({
    'accounts': {for (final a in s.accounts) a.id},
    'entries': {for (final e in s.financeEntries) e.id},
    'transfers': {for (final t in s.transfers) t.id},
    'tasks': {for (final t in s.tasks) t.id},
    'goals': {for (final g in s.goals) g.id},
    'people': {for (final p in s.people) p.id},
    'subscriptions': {for (final x in s.subscriptions) x.id},
    'docs': {for (final d in s.documents) d.id},
  });

  final Map<String, Set<String>> parts;

  Set<String> get accounts => parts['accounts']!;

  Map<String, List<String>> minus(_Snapshot other) => {
    for (final entry in parts.entries)
      entry.key: entry.value.difference(other.parts[entry.key]!).toList(),
  };
}

/// Settings row that fills the app with sample data or removes it again.
class DemoDataTile extends StatefulWidget {
  const DemoDataTile({required this.appState, super.key});

  final AppState appState;

  @override
  State<DemoDataTile> createState() => _DemoDataTileState();
}

class _DemoDataTileState extends State<DemoDataTile> {
  bool? _loaded;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    hasDemoData(widget.appState).then((value) {
      if (mounted) setState(() => _loaded = value);
    });
  }

  Future<void> _toggle() async {
    final loaded = _loaded ?? false;
    if (loaded &&
        !await confirmAction(
          context,
          title: 'Remove sample data?',
          message: 'Only the sample records are deleted. Your own stay.',
        )) {
      return;
    }
    setState(() => _busy = true);
    if (loaded) {
      await removeDemoData(widget.appState);
    } else {
      await loadDemoData(widget.appState);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _loaded = !loaded;
    });
    showSnack(context, loaded ? 'Sample data removed' : 'Sample data added');
  }

  @override
  Widget build(BuildContext context) {
    final loaded = _loaded ?? false;
    return ListTile(
      leading: Icon(
        loaded ? Icons.auto_delete_outlined : Icons.auto_awesome_outlined,
      ),
      title: Text(loaded ? 'Remove sample data' : 'Fill with sample data'),
      subtitle: Text(
        loaded
            ? 'Takes away only the sample records'
            : 'Six months of example records in every module',
      ),
      trailing: _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: _busy || _loaded == null ? null : _toggle,
    );
  }
}
