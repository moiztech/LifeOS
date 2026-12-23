import 'package:lifeos/core/models/lifeos_models.dart';

/// Displayed balance = opening + income - expenses - transfers out
/// + transfers in, adjusted for money lent or borrowed through the account and
/// the repayments of that debt (spec 4.6, 4.7, 4.11). Transfers and debt
/// principal never count as income or spending.
int computeAccountBalance({
  required FinanceAccount account,
  required List<FinanceEntry> entries,
  required List<TransferRecord> transfers,
  required List<LifeDoc> debts,
}) {
  var balance = account.openingMinor;
  for (final entry in entries) {
    if (entry.accountId != account.id) continue;
    balance += entry.type == FinanceEntryType.income
        ? entry.amountMinor
        : -entry.amountMinor;
  }
  for (final transfer in transfers) {
    if (transfer.fromAccountId == account.id) balance -= transfer.amountMinor;
    if (transfer.toAccountId == account.id) balance += transfer.amountMinor;
  }
  for (final doc in debts) {
    final debt = Debt(doc);
    final lent = debt.direction == DebtDirection.lent;
    if (debt.accountId == account.id) {
      balance += lent ? -debt.principalMinor : debt.principalMinor;
    }
    for (final payment in debt.payments) {
      if ((payment.accountId ?? debt.accountId) != account.id) continue;
      balance += lent ? payment.amountMinor : -payment.amountMinor;
    }
  }
  return balance;
}

// ------------------------------------------------------------------ budgets

enum BudgetPeriod { weekly, monthly }

class Budget {
  const Budget(this.doc);

  final LifeDoc doc;

  String get id => doc.id;
  String get name => doc.text('name');

  /// Null means an overall budget covering every spending category.
  String? get category => doc.str('category');
  int get amountMinor => doc.integer('amountMinor') ?? 0;
  String get currency => doc.str('currency') ?? 'PKR';
  BudgetPeriod get period =>
      BudgetPeriod.values.asNameMap()[doc.str('period')] ??
      BudgetPeriod.monthly;

  static Map<String, Object?> toData({
    required String name,
    required String? category,
    required int amountMinor,
    required String currency,
    required BudgetPeriod period,
  }) => {
    'name': name.trim(),
    'category': category,
    'amountMinor': amountMinor,
    'currency': currency,
    'period': period.name,
  };
}

/// [start] inclusive, [end] exclusive. Weeks start on Monday.
({DateTime start, DateTime end}) budgetRange(
  BudgetPeriod period,
  DateTime now,
) {
  switch (period) {
    case BudgetPeriod.weekly:
      final start = DateTime(now.year, now.month, now.day - (now.weekday - 1));
      return (
        start: start,
        end: DateTime(start.year, start.month, start.day + 7),
      );
    case BudgetPeriod.monthly:
      return (
        start: DateTime(now.year, now.month),
        end: DateTime(now.year, now.month + 1),
      );
  }
}

class BudgetStatus {
  const BudgetStatus({
    required this.spentMinor,
    required this.limitMinor,
    required this.daysRemaining,
  });

  final int spentMinor;
  final int limitMinor;
  final int daysRemaining;

  int get remainingMinor => limitMinor - spentMinor;
  double get fraction => limitMinor <= 0 ? 0 : spentMinor / limitMinor;
  bool get isOver => spentMinor > limitMinor;

  /// Highest standard alert threshold reached: 50, 75, 90, 100 or null.
  int? get threshold {
    final percent = fraction * 100;
    for (final level in const [100, 90, 75, 50]) {
      if (percent >= level) return level;
    }
    return null;
  }
}

/// Recorded purchases only: income, transfers, debt principal and expected
/// renewals are excluded by construction (spec 4.9).
BudgetStatus budgetStatus(
  Budget budget,
  List<FinanceEntry> entries,
  DateTime now,
) {
  final range = budgetRange(budget.period, now);
  var spent = 0;
  for (final entry in entries) {
    if (entry.type != FinanceEntryType.expense) continue;
    if (entry.currency != budget.currency) continue;
    if (budget.category != null && entry.category != budget.category) {
      continue;
    }
    if (entry.occurredAt.isBefore(range.start) ||
        !entry.occurredAt.isBefore(range.end)) {
      continue;
    }
    spent += entry.amountMinor;
  }
  final today = DateTime(now.year, now.month, now.day);
  return BudgetStatus(
    spentMinor: spent,
    limitMinor: budget.amountMinor,
    daysRemaining: range.end.difference(today).inDays,
  );
}

// ------------------------------------------------------------------ debts

enum DebtDirection { lent, borrowed }

class DebtPayment {
  const DebtPayment({
    required this.amountMinor,
    required this.at,
    this.accountId,
  });

  final int amountMinor;
  final DateTime at;
  final String? accountId;

  Map<String, Object?> toJson() => {
    'amountMinor': amountMinor,
    'at': at.millisecondsSinceEpoch,
    'accountId': accountId,
  };

  factory DebtPayment.fromJson(Map<String, Object?> json) => DebtPayment(
    amountMinor: (json['amountMinor']! as num).toInt(),
    at: DateTime.fromMillisecondsSinceEpoch((json['at']! as num).toInt()),
    accountId: json['accountId'] as String?,
  );
}

class Debt {
  const Debt(this.doc);

  final LifeDoc doc;

  String get id => doc.id;
  String get personName => doc.text('personName');
  String? get personId => doc.str('personId');
  DebtDirection get direction => doc.str('direction') == 'borrowed'
      ? DebtDirection.borrowed
      : DebtDirection.lent;
  int get principalMinor => doc.integer('principalMinor') ?? 0;
  String get currency => doc.str('currency') ?? 'PKR';
  String? get accountId => doc.str('accountId');
  DateTime get issuedAt => doc.date('issuedAt') ?? doc.createdAt;
  DateTime? get dueAt => doc.date('dueAt');
  String get note => doc.text('note');

  List<DebtPayment> get payments => doc
      .list('payments')
      .map(
        (item) => DebtPayment.fromJson(Map<String, Object?>.from(item! as Map)),
      )
      .toList();

  int get settledMinor => payments.fold(0, (sum, p) => sum + p.amountMinor);
  int get outstandingMinor => principalMinor - settledMinor;
  bool get isSettled => outstandingMinor <= 0;

  static Map<String, Object?> toData({
    required String personName,
    String? personId,
    required DebtDirection direction,
    required int principalMinor,
    required String currency,
    String? accountId,
    required DateTime issuedAt,
    DateTime? dueAt,
    String note = '',
    List<DebtPayment> payments = const [],
  }) => {
    'personName': personName,
    'personId': personId,
    'direction': direction.name,
    'principalMinor': principalMinor,
    'currency': currency,
    'accountId': accountId,
    'issuedAt': issuedAt.millisecondsSinceEpoch,
    'dueAt': dueAt?.millisecondsSinceEpoch,
    'note': note,
    'payments': payments.map((p) => p.toJson()).toList(),
  };

  /// Data with one more repayment. Overpayment beyond the outstanding balance
  /// is rejected rather than silently recorded.
  Map<String, Object?> withPayment(DebtPayment payment) {
    if (payment.amountMinor <= 0) {
      throw ArgumentError('Repayment must be positive.');
    }
    if (payment.amountMinor > outstandingMinor) {
      throw ArgumentError('Repayment exceeds the outstanding balance.');
    }
    return {
      ...doc.data,
      'payments': [...payments.map((p) => p.toJson()), payment.toJson()],
    };
  }
}

// ------------------------------------------------------------------ reports

/// Expense totals by category within [start, end) for one currency.
Map<String, int> spendingByCategory(
  List<FinanceEntry> entries, {
  required DateTime start,
  required DateTime end,
  required String currency,
}) {
  final totals = <String, int>{};
  for (final entry in entries) {
    if (entry.type != FinanceEntryType.expense ||
        entry.currency != currency ||
        entry.occurredAt.isBefore(start) ||
        !entry.occurredAt.isBefore(end)) {
      continue;
    }
    totals.update(
      entry.category,
      (value) => value + entry.amountMinor,
      ifAbsent: () => entry.amountMinor,
    );
  }
  return Map.fromEntries(
    totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
  );
}

class MonthTotals {
  const MonthTotals(this.month, this.incomeMinor, this.expenseMinor);

  final DateTime month;
  final int incomeMinor;
  final int expenseMinor;

  int get netMinor => incomeMinor - expenseMinor;
}

/// Income and expense for the last [count] months, oldest first.
List<MonthTotals> monthlyTotals(
  List<FinanceEntry> entries, {
  required DateTime now,
  required String currency,
  int count = 6,
}) {
  return List.generate(count, (index) {
    final month = DateTime(now.year, now.month - (count - 1 - index));
    final next = DateTime(month.year, month.month + 1);
    var income = 0;
    var expense = 0;
    for (final entry in entries) {
      if (entry.currency != currency ||
          entry.occurredAt.isBefore(month) ||
          !entry.occurredAt.isBefore(next)) {
        continue;
      }
      if (entry.type == FinanceEntryType.income) {
        income += entry.amountMinor;
      } else {
        expense += entry.amountMinor;
      }
    }
    return MonthTotals(month, income, expense);
  });
}

const accountTypes = <String, String>{
  'cash': 'Cash',
  'bank': 'Bank account',
  'wallet': 'Digital wallet',
  'savings': 'Savings account',
  'credit_card': 'Credit card',
};

const supportedCurrencies = ['PKR', 'USD', 'EUR', 'GBP', 'AED', 'SAR'];
