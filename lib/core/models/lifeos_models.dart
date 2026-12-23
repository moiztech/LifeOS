enum FinanceEntryType { expense, income }

enum TaskKind { personal, academic }

enum TaskStatus { open, completed, cancelled }

enum GoalStatus { active, paused, achieved }

class FinanceAccount {
  const FinanceAccount({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.openingMinor,
  });

  final String id;
  final String name;
  final String type;
  final String currency;
  final int openingMinor;

  factory FinanceAccount.fromMap(Map<String, Object?> map) => FinanceAccount(
    id: map['id']! as String,
    name: map['name']! as String,
    type: map['type']! as String,
    currency: map['currency']! as String,
    openingMinor: map['opening_minor']! as int,
  );
}

class FinanceEntry {
  const FinanceEntry({
    required this.id,
    required this.operationId,
    required this.type,
    required this.amountMinor,
    required this.currency,
    required this.description,
    required this.category,
    required this.accountId,
    required this.occurredAt,
  });

  final String id;
  final String operationId;
  final FinanceEntryType type;
  final int amountMinor;
  final String currency;
  final String description;
  final String category;
  final String accountId;
  final DateTime occurredAt;

  factory FinanceEntry.fromMap(Map<String, Object?> map) => FinanceEntry(
    id: map['id']! as String,
    operationId: map['operation_id']! as String,
    type: FinanceEntryType.values.byName(map['type']! as String),
    amountMinor: map['amount_minor']! as int,
    currency: map['currency']! as String,
    description: map['description']! as String,
    category: map['category_name']! as String,
    accountId: map['account_id']! as String,
    occurredAt: DateTime.fromMillisecondsSinceEpoch(map['occurred_at']! as int),
  );
}

class LifeTask {
  const LifeTask({
    required this.id,
    required this.title,
    required this.kind,
    required this.status,
    required this.priority,
    required this.createdAt,
    this.dueAt,
    this.subject,
  });

  final String id;
  final String title;
  final TaskKind kind;
  final TaskStatus status;
  final int priority;
  final DateTime createdAt;
  final DateTime? dueAt;
  final String? subject;

  bool get isCompleted => status == TaskStatus.completed;

  bool get isOverdue =>
      !isCompleted && dueAt != null && dueAt!.isBefore(DateTime.now());

  factory LifeTask.fromMap(Map<String, Object?> map) => LifeTask(
    id: map['id']! as String,
    title: map['title']! as String,
    kind: TaskKind.values.byName(map['kind']! as String),
    status: TaskStatus.values.byName(map['status']! as String),
    priority: map['priority']! as int,
    createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at']! as int),
    dueAt: map['due_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(map['due_at']! as int),
    subject: map['subject'] as String?,
  );
}

class LifeGoal {
  const LifeGoal({
    required this.id,
    required this.title,
    required this.category,
    required this.targetValue,
    required this.currentValue,
    required this.unit,
    required this.status,
    this.targetDate,
  });

  final String id;
  final String title;
  final String category;
  final double targetValue;
  final double currentValue;
  final String unit;
  final GoalStatus status;
  final DateTime? targetDate;

  double get progress => targetValue <= 0
      ? 0
      : (currentValue / targetValue).clamp(0, 1).toDouble();

  factory LifeGoal.fromMap(Map<String, Object?> map) => LifeGoal(
    id: map['id']! as String,
    title: map['title']! as String,
    category: map['category_name']! as String,
    targetValue: (map['target_value']! as num).toDouble(),
    currentValue: (map['current_value']! as num).toDouble(),
    unit: map['unit']! as String,
    status: GoalStatus.values.byName(map['status']! as String),
    targetDate: map['target_date'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(map['target_date']! as int),
  );
}

class PersonProfile {
  const PersonProfile({
    required this.id,
    required this.name,
    required this.relationship,
    this.birthday,
  });

  final String id;
  final String name;
  final String relationship;
  final DateTime? birthday;

  factory PersonProfile.fromMap(Map<String, Object?> map) => PersonProfile(
    id: map['id']! as String,
    name: map['name']! as String,
    relationship: map['relationship']! as String,
    birthday: map['birthday'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(map['birthday']! as int),
  );
}

class SubscriptionRecord {
  SubscriptionRecord({
    required this.id,
    required this.serviceName,
    required this.plan,
    required this.priceMinor,
    required this.currency,
    required this.nextRenewal,
    required this.cycle,
    required this.status,
    int? anchorDay,
  }) : anchorDay = anchorDay ?? nextRenewal.day;

  final String id;
  final String serviceName;
  final String plan;
  final int? priceMinor;
  final String currency;
  final DateTime nextRenewal;
  final String cycle;
  final String status;

  /// Day of month the provider bills on; short months use their last day.
  final int anchorDay;

  bool get isActive => status == 'active';

  SubscriptionRecord copyWith({
    String? status,
    DateTime? nextRenewal,
    int? anchorDay,
  }) => SubscriptionRecord(
    id: id,
    serviceName: serviceName,
    plan: plan,
    priceMinor: priceMinor,
    currency: currency,
    nextRenewal: nextRenewal ?? this.nextRenewal,
    cycle: cycle,
    status: status ?? this.status,
    anchorDay: anchorDay ?? this.anchorDay,
  );

  factory SubscriptionRecord.fromMap(Map<String, Object?> map) =>
      SubscriptionRecord(
        id: map['id']! as String,
        serviceName: map['service_name']! as String,
        plan: map['plan']! as String,
        priceMinor: map['price_minor'] as int?,
        currency: map['currency']! as String,
        nextRenewal: DateTime.fromMillisecondsSinceEpoch(
          map['next_renewal']! as int,
        ),
        cycle: map['cycle']! as String,
        status: map['status']! as String,
        anchorDay: map['anchor_day'] as int?,
      );
}

class TransferRecord {
  const TransferRecord({
    required this.id,
    required this.fromAccountId,
    required this.toAccountId,
    required this.amountMinor,
    required this.currency,
    required this.occurredAt,
    this.feeMinor,
    this.note,
  });

  final String id;
  final String fromAccountId;
  final String toAccountId;
  final int amountMinor;
  final String currency;
  final DateTime occurredAt;
  final int? feeMinor;
  final String? note;

  factory TransferRecord.fromMap(Map<String, Object?> map) => TransferRecord(
    id: map['id']! as String,
    fromAccountId: map['from_account_id']! as String,
    toAccountId: map['to_account_id']! as String,
    amountMinor: map['amount_minor']! as int,
    currency: map['currency']! as String,
    occurredAt: DateTime.fromMillisecondsSinceEpoch(map['occurred_at']! as int),
    feeMinor: map['fee_minor'] as int?,
    note: map['note'] as String?,
  );
}

/// A record from the generic document store. Modules wrap it in typed views.
class LifeDoc {
  const LifeDoc({
    required this.id,
    required this.collection,
    required this.data,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String collection;
  final Map<String, Object?> data;
  final DateTime createdAt;
  final DateTime updatedAt;

  String? str(String key) => data[key] as String?;
  String text(String key) => (data[key] as String?) ?? '';
  int? integer(String key) => (data[key] as num?)?.toInt();
  double? number(String key) => (data[key] as num?)?.toDouble();
  bool flag(String key) => data[key] == true;
  DateTime? date(String key) {
    final value = data[key] as num?;
    return value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }

  List<Object?> list(String key) => (data[key] as List?) ?? const [];
}

/// Stable names for document collections (mirrors spec section 22.2).
abstract final class Collections {
  static const budgets = 'budgets';
  static const debts = 'debts';
  static const subjects = 'subjects';
  static const attendance = 'attendance';
  static const assessments = 'assessments';
  static const gradeScale = 'grade_scale';
  static const habits = 'habits';
  static const habitLogs = 'habit_logs';
  static const routines = 'routines';
  static const routineSessions = 'routine_sessions';
  static const notes = 'notes';
  static const journal = 'journal';
  static const focusSessions = 'focus_sessions';
  static const milestones = 'milestones';
  static const subscriptionEvents = 'subscription_events';
  static const alarms = 'alarms';
  static const vaultItems = 'vault_items';
}

/// Core typed tables that support deletion through the repository.
enum RecordTable {
  financeEntries('finance_entries'),
  tasks('tasks'),
  goals('goals'),
  people('people'),
  subscriptions('subscriptions'),
  accounts('accounts');

  const RecordTable(this.sqlName);
  final String sqlName;
}
