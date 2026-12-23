import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/features/education/education_logic.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/focus/focus_logic.dart';
import 'package:lifeos/features/habits/habit_logic.dart';

/// A state with one or more records in every module.
Future<AppState> seededState() async {
  final state = AppState(MemoryLifeOSRepository());
  await state.initialize();
  final now = DateTime.now();
  final cash = state.accounts.single;
  await state.addAccount(
    name: 'Bank',
    type: 'bank',
    currency: 'PKR',
    openingMinor: 1000000,
  );
  final bank = state.accounts.last;
  await state.addFinanceEntry(
    type: FinanceEntryType.expense,
    amountMinor: 125000,
    currency: 'PKR',
    description: 'Groceries, "weekly"',
    category: 'Food and Drinks',
    accountId: cash.id,
    occurredAt: now,
  );
  await state.addTransfer(
    fromAccountId: bank.id,
    toAccountId: cash.id,
    amountMinor: 500000,
    currency: 'PKR',
    occurredAt: now,
    feeMinor: 2500,
  );
  await state.addTask(
    title: 'Submit lab report',
    kind: TaskKind.academic,
    priority: 3,
    dueAt: now,
    subject: 'Physics',
  );
  await state.addPerson(
    name: 'Ayesha',
    relationship: 'Friend',
    birthday: DateTime(2000, now.month, now.day),
  );
  await state.addSubscription(
    serviceName: 'Discord',
    plan: 'Nitro',
    priceMinor: 200000,
    currency: 'PKR',
    nextRenewal: now.add(const Duration(days: 2)),
    cycle: 'monthly',
  );
  await state.addGoal(
    title: 'Emergency fund',
    category: 'Finance',
    targetValue: 100,
    currentValue: 40,
    unit: 'k',
    targetDate: now.add(const Duration(days: 30)),
  );
  await state.putDoc(
    Collections.budgets,
    Budget.toData(
      name: 'Food',
      category: 'Food and Drinks',
      amountMinor: 130000,
      currency: 'PKR',
      period: BudgetPeriod.monthly,
    ),
  );
  await state.putDoc(
    Collections.debts,
    Debt.toData(
      personName: 'Ali',
      direction: DebtDirection.lent,
      principalMinor: 50000,
      currency: 'PKR',
      accountId: cash.id,
      issuedAt: now,
      dueAt: now.add(const Duration(days: 3)),
    ),
  );
  final subject = await state.putDoc(
    Collections.subjects,
    Subject.toData(name: 'Physics', code: 'PHY-101'),
  );
  await state.putDoc(Collections.attendance, {
    'subjectId': subject.id,
    'day': dayKey(now),
    'status': 'absent',
  });
  await state.putDoc(
    Collections.assessments,
    Assessment.toData(
      subjectId: subject.id,
      title: 'Quiz 1',
      category: 'Quiz',
      earned: 8,
      max: 10,
      weight: 10,
      date: now,
    ),
  );
  final habit = await state.putDoc(
    Collections.habits,
    Habit.toData(
      name: 'Read',
      startDate: now.subtract(const Duration(days: 3)),
    ),
  );
  await state.putDoc(Collections.habitLogs, {
    'habitId': habit.id,
    'day': dayKey(now.subtract(const Duration(days: 1))),
    'value': 1,
  });
  await state.putDoc(Collections.routines, {
    'name': 'Morning',
    'steps': ['Water', 'Stretch'],
  });
  await state.putDoc(Collections.notes, {
    'title': 'Ideas',
    'body': '- call the bank\n- plan trip',
    'pinned': true,
    'tags': ['plans'],
  });
  await state.putDoc(Collections.journal, {
    'title': '',
    'body': 'Good day.',
    'date': now.millisecondsSinceEpoch,
    'mood': 'Good',
  });
  await state.putDoc(
    Collections.focusSessions,
    FocusSession.manualEntry(
      label: 'Revision',
      start: now.subtract(const Duration(hours: 3)),
      duration: const Duration(minutes: 45),
      existing: const [],
    ),
  );
  return state;
}
