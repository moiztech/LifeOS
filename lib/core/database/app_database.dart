import 'package:flutter/foundation.dart';

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';

abstract class LifeOSRepository {
  Future<void> initialize();

  /// Small device-local preferences, such as the offline-mode choice.
  Future<String?> readSetting(String key);

  Future<void> writeSetting(String key, String value);

  /// User-created records on this device that belong to no account yet.
  /// See ADR-006: they stay local until the user explicitly assigns them.
  Future<int> unassignedRecordCount();

  Future<List<FinanceAccount>> accounts();

  Future<List<FinanceEntry>> financeEntries();

  Future<List<LifeTask>> tasks();

  Future<List<LifeGoal>> goals();

  Future<List<PersonProfile>> people();

  Future<List<SubscriptionRecord>> subscriptions();

  Future<void> addFinanceEntry({
    required FinanceEntryType type,
    required int amountMinor,
    required String currency,
    required String description,
    required String category,
    required String accountId,
    required DateTime occurredAt,
  });

  Future<void> addTask({
    required String title,
    required TaskKind kind,
    required int priority,
    DateTime? dueAt,
    String? subject,
  });

  Future<void> toggleTask(LifeTask task);

  Future<void> addGoal({
    required String title,
    required String category,
    required double targetValue,
    required double currentValue,
    required String unit,
    DateTime? targetDate,
  });

  Future<void> addPerson({
    required String name,
    required String relationship,
    DateTime? birthday,
  });

  Future<void> addSubscription({
    required String serviceName,
    required String plan,
    required int? priceMinor,
    required String currency,
    required DateTime nextRenewal,
    required String cycle,
  });

  Future<List<TransferRecord>> transfers();

  Future<void> addAccount({
    required String name,
    required String type,
    required String currency,
    required int openingMinor,
  });

  /// Records an internal transfer atomically. A fee becomes a separate linked
  /// expense on the source account; the transfer itself is neither income nor
  /// spending (spec 4.7).
  Future<void> addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int amountMinor,
    required String currency,
    required DateTime occurredAt,
    int? feeMinor,
    String? note,
  });

  /// Removes a transfer together with its linked fee expense.
  Future<void> deleteTransfer(String id);

  Future<void> deleteRecord(RecordTable table, String id);

  Future<void> updateGoalProgress(String id, double currentValue);

  Future<void> updateSubscription(
    String id, {
    String? status,
    DateTime? nextRenewal,
    int? anchorDay,
  });

  /// Confirms the payment for the subscription's current occurrence: creates
  /// exactly one linked expense and advances the renewal. Returns false, and
  /// changes nothing, if that occurrence already has a payment (spec 5.5).
  Future<bool> recordSubscriptionPayment({
    required SubscriptionRecord subscription,
    required int amountMinor,
    required String accountId,
    required DateTime paidAt,
  });

  /// Every document of every collection. Personal data volumes are small, so
  /// the app caches them in memory and filters per module.
  Future<List<LifeDoc>> documents();

  Future<LifeDoc> putDocument(
    String collection,
    Map<String, Object?> data, {
    String? id,
  });

  Future<void> deleteDocument(String id);
}

/// Operation ID for the payment of one subscription occurrence. Its UNIQUE
/// constraint in the ledger is what makes repeated confirmations harmless.
String subscriptionPaymentOperationId(String subscriptionId, DateTime due) =>
    'sub:$subscriptionId:${dayKey(due)}';

/// Session-only repository used by the web preview. The release mobile clients
/// use [SqliteLifeOSRepository] so ordinary user records persist offline.
class MemoryLifeOSRepository implements LifeOSRepository {
  static const _uuid = Uuid();
  final List<FinanceEntry> _financeEntries = [];
  final List<LifeTask> _tasks = [];
  final List<LifeGoal> _goals = [];
  final List<PersonProfile> _people = [];
  final List<SubscriptionRecord> _subscriptions = [];
  final Map<String, String> _settings = {};
  final List<FinanceAccount> _accounts = [];
  final List<TransferRecord> _transfers = [];
  final Map<String, LifeDoc> _documents = {};
  bool _initialized = false;

  @override
  Future<List<TransferRecord>> transfers() async =>
      List.unmodifiable(_transfers);

  @override
  Future<void> addAccount({
    required String name,
    required String type,
    required String currency,
    required int openingMinor,
  }) async {
    _accounts.add(
      FinanceAccount(
        id: _uuid.v7(),
        name: name.trim(),
        type: type,
        currency: currency,
        openingMinor: openingMinor,
      ),
    );
  }

  @override
  Future<void> addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int amountMinor,
    required String currency,
    required DateTime occurredAt,
    int? feeMinor,
    String? note,
  }) async {
    validateTransfer(fromAccountId, toAccountId, amountMinor, feeMinor);
    final id = _uuid.v7();
    _transfers.insert(
      0,
      TransferRecord(
        id: id,
        fromAccountId: fromAccountId,
        toAccountId: toAccountId,
        amountMinor: amountMinor,
        currency: currency,
        occurredAt: occurredAt,
        feeMinor: feeMinor,
        note: note,
      ),
    );
    if (feeMinor != null && feeMinor > 0) {
      _financeEntries.insert(
        0,
        FinanceEntry(
          id: _uuid.v7(),
          operationId: 'fee:$id',
          type: FinanceEntryType.expense,
          amountMinor: feeMinor,
          currency: currency,
          description: 'Transfer fee',
          category: 'Fees',
          accountId: fromAccountId,
          occurredAt: occurredAt,
        ),
      );
    }
  }

  @override
  Future<void> deleteTransfer(String id) async {
    _transfers.removeWhere((item) => item.id == id);
    _financeEntries.removeWhere((item) => item.operationId == 'fee:$id');
  }

  @override
  Future<void> deleteRecord(RecordTable table, String id) async {
    switch (table) {
      case RecordTable.financeEntries:
        _financeEntries.removeWhere((item) => item.id == id);
      case RecordTable.tasks:
        _tasks.removeWhere((item) => item.id == id);
      case RecordTable.goals:
        _goals.removeWhere((item) => item.id == id);
      case RecordTable.people:
        _people.removeWhere((item) => item.id == id);
      case RecordTable.subscriptions:
        _subscriptions.removeWhere((item) => item.id == id);
      case RecordTable.accounts:
        _accounts.removeWhere((item) => item.id == id);
    }
  }

  @override
  Future<void> updateGoalProgress(String id, double currentValue) async {
    final index = _goals.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final goal = _goals[index];
    _goals[index] = LifeGoal(
      id: goal.id,
      title: goal.title,
      category: goal.category,
      targetValue: goal.targetValue,
      currentValue: currentValue,
      unit: goal.unit,
      status: currentValue >= goal.targetValue
          ? GoalStatus.achieved
          : GoalStatus.active,
      targetDate: goal.targetDate,
    );
  }

  @override
  Future<void> updateSubscription(
    String id, {
    String? status,
    DateTime? nextRenewal,
    int? anchorDay,
  }) async {
    final index = _subscriptions.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final item = _subscriptions[index];
    _subscriptions[index] = item.copyWith(
      status: status,
      nextRenewal: nextRenewal,
      anchorDay: anchorDay ?? nextRenewal?.day,
    );
  }

  @override
  Future<bool> recordSubscriptionPayment({
    required SubscriptionRecord subscription,
    required int amountMinor,
    required String accountId,
    required DateTime paidAt,
  }) async {
    final operationId = subscriptionPaymentOperationId(
      subscription.id,
      subscription.nextRenewal,
    );
    if (_financeEntries.any((entry) => entry.operationId == operationId)) {
      return false;
    }
    _financeEntries.insert(
      0,
      FinanceEntry(
        id: _uuid.v7(),
        operationId: operationId,
        type: FinanceEntryType.expense,
        amountMinor: amountMinor,
        currency: subscription.currency,
        description: subscription.serviceName,
        category: 'Subscriptions',
        accountId: accountId,
        occurredAt: paidAt,
      ),
    );
    final next = advanceRenewal(
      subscription.nextRenewal,
      subscription.cycle,
      subscription.anchorDay,
    );
    final index = _subscriptions.indexWhere((s) => s.id == subscription.id);
    if (index != -1) {
      _subscriptions[index] = subscription.copyWith(
        nextRenewal: next,
        status: next == null ? 'renewed' : subscription.status,
      );
    }
    return true;
  }

  @override
  Future<List<LifeDoc>> documents() async =>
      List.unmodifiable(_documents.values);

  @override
  Future<LifeDoc> putDocument(
    String collection,
    Map<String, Object?> data, {
    String? id,
  }) async {
    final now = DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
    );
    final existing = id == null ? null : _documents[id];
    final doc = LifeDoc(
      id: id ?? _uuid.v7(),
      collection: collection,
      // Round-trip through JSON so memory and SQLite behave identically.
      data: Map<String, Object?>.from(
        jsonDecode(jsonEncode(data)) as Map<String, dynamic>,
      ),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    _documents[doc.id] = doc;
    return doc;
  }

  @override
  Future<void> deleteDocument(String id) async {
    _documents.remove(id);
  }

  @override
  Future<String?> readSetting(String key) async => _settings[key];

  @override
  Future<void> writeSetting(String key, String value) async {
    _settings[key] = value;
  }

  @override
  Future<int> unassignedRecordCount() async =>
      _financeEntries.length +
      _tasks.length +
      _goals.length +
      _people.length +
      _subscriptions.length +
      _transfers.length +
      _documents.length;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _accounts.add(
      const FinanceAccount(
        id: 'web-preview-cash',
        name: 'Cash',
        type: 'cash',
        currency: 'PKR',
        openingMinor: 0,
      ),
    );
  }

  @override
  Future<List<FinanceAccount>> accounts() async => List.unmodifiable(_accounts);

  @override
  Future<List<FinanceEntry>> financeEntries() async =>
      List.unmodifiable(_financeEntries);

  @override
  Future<List<LifeGoal>> goals() async => List.unmodifiable(_goals);

  @override
  Future<List<PersonProfile>> people() async => List.unmodifiable(_people);

  @override
  Future<List<SubscriptionRecord>> subscriptions() async =>
      List.unmodifiable(_subscriptions);

  @override
  Future<List<LifeTask>> tasks() async => List.unmodifiable(_tasks);

  @override
  Future<void> addFinanceEntry({
    required FinanceEntryType type,
    required int amountMinor,
    required String currency,
    required String description,
    required String category,
    required String accountId,
    required DateTime occurredAt,
  }) async {
    final id = _uuid.v7();
    _financeEntries.insert(
      0,
      FinanceEntry(
        id: id,
        operationId: id,
        type: type,
        amountMinor: amountMinor,
        currency: currency,
        description: description,
        category: category,
        accountId: accountId,
        occurredAt: occurredAt,
      ),
    );
  }

  @override
  Future<void> addTask({
    required String title,
    required TaskKind kind,
    required int priority,
    DateTime? dueAt,
    String? subject,
  }) async {
    _tasks.insert(
      0,
      LifeTask(
        id: _uuid.v7(),
        title: title,
        kind: kind,
        status: TaskStatus.open,
        priority: priority,
        createdAt: DateTime.now(),
        dueAt: dueAt,
        subject: subject,
      ),
    );
  }

  @override
  Future<void> toggleTask(LifeTask task) async {
    final index = _tasks.indexWhere((item) => item.id == task.id);
    if (index == -1) return;
    _tasks[index] = LifeTask(
      id: task.id,
      title: task.title,
      kind: task.kind,
      status: task.isCompleted ? TaskStatus.open : TaskStatus.completed,
      priority: task.priority,
      createdAt: task.createdAt,
      dueAt: task.dueAt,
      subject: task.subject,
    );
  }

  @override
  Future<void> addGoal({
    required String title,
    required String category,
    required double targetValue,
    required double currentValue,
    required String unit,
    DateTime? targetDate,
  }) async {
    _goals.insert(
      0,
      LifeGoal(
        id: _uuid.v7(),
        title: title,
        category: category,
        targetValue: targetValue,
        currentValue: currentValue,
        unit: unit,
        status: GoalStatus.active,
        targetDate: targetDate,
      ),
    );
  }

  @override
  Future<void> addPerson({
    required String name,
    required String relationship,
    DateTime? birthday,
  }) async {
    _people.add(
      PersonProfile(
        id: _uuid.v7(),
        name: name,
        relationship: relationship,
        birthday: birthday,
      ),
    );
  }

  @override
  Future<void> addSubscription({
    required String serviceName,
    required String plan,
    required int? priceMinor,
    required String currency,
    required DateTime nextRenewal,
    required String cycle,
  }) async {
    _subscriptions.add(
      SubscriptionRecord(
        id: _uuid.v7(),
        serviceName: serviceName,
        plan: plan,
        priceMinor: priceMinor,
        currency: currency,
        nextRenewal: nextRenewal,
        cycle: cycle,
        status: 'active',
        anchorDay: nextRenewal.day,
      ),
    );
  }
}

/// Shared validation for both repositories.
void validateTransfer(String from, String to, int amountMinor, int? feeMinor) {
  if (from == to) {
    throw ArgumentError('Choose two different accounts.');
  }
  if (amountMinor <= 0) throw ArgumentError('Amount must be positive.');
  if (feeMinor != null && feeMinor < 0) {
    throw ArgumentError('Fee cannot be negative.');
  }
}

class SqliteLifeOSRepository implements LifeOSRepository {
  SqliteLifeOSRepository({this._factory, this._path});

  static const schemaVersion = 3;
  static const _uuid = Uuid();

  /// Tables holding user records. Each carries a nullable `owner_uid`.
  static const ownedTables = [
    'accounts',
    'finance_entries',
    'tasks',
    'goals',
    'people',
    'subscriptions',
    'transfers',
    'documents',
  ];

  static const _version1Tables = [
    'accounts',
    'finance_entries',
    'tasks',
    'goals',
    'people',
    'subscriptions',
  ];

  final DatabaseFactory? _factory;
  final String? _path;
  Database? _database;

  Future<Database> get _db async {
    final existing = _database;
    if (existing != null) return existing;
    await initialize();
    return _database!;
  }

  @override
  Future<void> initialize() async {
    if (_database != null) return;
    final factory = _factory ?? databaseFactory;
    final path = _path ?? p.join(await factory.getDatabasesPath(), 'lifeos.db');
    _database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (database, version) async {
          final batch = database.batch();
          createSchemaV1(batch);
          _upgradeToV2(batch);
          _upgradeToV3(batch);
          await batch.commit(noResult: true);
        },
        onUpgrade: (database, oldVersion, newVersion) async {
          final batch = database.batch();
          if (oldVersion < 2) _upgradeToV2(batch);
          if (oldVersion < 3) _upgradeToV3(batch);
          await batch.commit(noResult: true);
        },
      ),
    );
    await _ensureCashAccount();
  }

  /// The original (version 1) schema. Never edit it: later versions change
  /// the database only through additive migrations such as [_upgradeToV2].
  @visibleForTesting
  static void createSchemaV1(Batch batch) {
    batch.execute('''
          CREATE TABLE accounts (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            currency TEXT NOT NULL,
            opening_minor INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
          )
        ''');
    batch.execute('''
          CREATE TABLE finance_entries (
            id TEXT PRIMARY KEY,
            operation_id TEXT NOT NULL UNIQUE,
            type TEXT NOT NULL,
            amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
            currency TEXT NOT NULL,
            description TEXT NOT NULL,
            category_name TEXT NOT NULL,
            account_id TEXT NOT NULL REFERENCES accounts(id),
            occurred_at INTEGER NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
    batch.execute('''
          CREATE INDEX idx_finance_entries_occurred
          ON finance_entries(occurred_at DESC)
        ''');
    batch.execute('''
          CREATE TABLE tasks (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            kind TEXT NOT NULL,
            status TEXT NOT NULL,
            priority INTEGER NOT NULL DEFAULT 0,
            due_at INTEGER,
            subject TEXT,
            completed_at INTEGER,
            created_at INTEGER NOT NULL
          )
        ''');
    batch.execute('''
          CREATE INDEX idx_tasks_due ON tasks(status, due_at)
        ''');
    batch.execute('''
          CREATE TABLE goals (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            category_name TEXT NOT NULL,
            target_value REAL NOT NULL,
            current_value REAL NOT NULL,
            unit TEXT NOT NULL,
            target_date INTEGER,
            status TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
    batch.execute('''
          CREATE TABLE people (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            relationship TEXT NOT NULL,
            birthday INTEGER,
            created_at INTEGER NOT NULL
          )
        ''');
    batch.execute('''
          CREATE TABLE subscriptions (
            id TEXT PRIMARY KEY,
            service_name TEXT NOT NULL,
            plan TEXT NOT NULL,
            price_minor INTEGER,
            currency TEXT NOT NULL,
            next_renewal INTEGER NOT NULL,
            cycle TEXT NOT NULL,
            status TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
  }

  /// Version 2: device settings and record ownership (ADR-006). Existing rows
  /// keep `owner_uid = NULL`, meaning they belong to this device only.
  static void _upgradeToV2(Batch batch) {
    batch.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    for (final table in _version1Tables) {
      batch.execute('ALTER TABLE $table ADD COLUMN owner_uid TEXT');
    }
  }

  /// Version 3: internal transfers, the generic document store for smaller
  /// modules, and an explicit billing anchor day for subscriptions.
  static void _upgradeToV3(Batch batch) {
    batch.execute('''
      CREATE TABLE transfers (
        id TEXT PRIMARY KEY,
        operation_id TEXT NOT NULL UNIQUE,
        from_account_id TEXT NOT NULL REFERENCES accounts(id),
        to_account_id TEXT NOT NULL REFERENCES accounts(id),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency TEXT NOT NULL,
        fee_minor INTEGER CHECK(fee_minor IS NULL OR fee_minor >= 0),
        note TEXT,
        occurred_at INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        owner_uid TEXT,
        CHECK(from_account_id <> to_account_id)
      )
    ''');
    batch.execute('''
      CREATE TABLE documents (
        id TEXT PRIMARY KEY,
        collection TEXT NOT NULL,
        data TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        owner_uid TEXT
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_documents_collection ON documents(collection)',
    );
    batch.execute('ALTER TABLE subscriptions ADD COLUMN anchor_day INTEGER');
    batch.execute('''
      UPDATE subscriptions SET anchor_day = CAST(
        strftime('%d', next_renewal / 1000, 'unixepoch', 'localtime')
        AS INTEGER)
    ''');
  }

  @override
  Future<List<TransferRecord>> transfers() async {
    final rows = await (await _db).query(
      'transfers',
      orderBy: 'occurred_at DESC',
    );
    return rows.map(TransferRecord.fromMap).toList(growable: false);
  }

  @override
  Future<void> addAccount({
    required String name,
    required String type,
    required String currency,
    required int openingMinor,
  }) async {
    await (await _db).insert('accounts', {
      'id': _uuid.v7(),
      'name': name.trim(),
      'type': type,
      'currency': currency,
      'opening_minor': openingMinor,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int amountMinor,
    required String currency,
    required DateTime occurredAt,
    int? feeMinor,
    String? note,
  }) async {
    validateTransfer(fromAccountId, toAccountId, amountMinor, feeMinor);
    final id = _uuid.v7();
    final now = DateTime.now().millisecondsSinceEpoch;
    await (await _db).transaction((txn) async {
      await txn.insert('transfers', {
        'id': id,
        'operation_id': id,
        'from_account_id': fromAccountId,
        'to_account_id': toAccountId,
        'amount_minor': amountMinor,
        'currency': currency,
        'fee_minor': feeMinor,
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'created_at': now,
      });
      if (feeMinor != null && feeMinor > 0) {
        await txn.insert('finance_entries', {
          'id': _uuid.v7(),
          'operation_id': 'fee:$id',
          'type': FinanceEntryType.expense.name,
          'amount_minor': feeMinor,
          'currency': currency,
          'description': 'Transfer fee',
          'category_name': 'Fees',
          'account_id': fromAccountId,
          'occurred_at': occurredAt.millisecondsSinceEpoch,
          'created_at': now,
        });
      }
    });
  }

  @override
  Future<void> deleteTransfer(String id) async {
    await (await _db).transaction((txn) async {
      await txn.delete(
        'finance_entries',
        where: 'operation_id = ?',
        whereArgs: ['fee:$id'],
      );
      await txn.delete('transfers', where: 'id = ?', whereArgs: [id]);
    });
  }

  @override
  Future<void> deleteRecord(RecordTable table, String id) async {
    await (await _db).delete(table.sqlName, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> updateGoalProgress(String id, double currentValue) async {
    await (await _db).rawUpdate(
      'UPDATE goals SET current_value = ?, status = CASE '
      'WHEN ? >= target_value THEN ? ELSE ? END WHERE id = ?',
      [
        currentValue,
        currentValue,
        GoalStatus.achieved.name,
        GoalStatus.active.name,
        id,
      ],
    );
  }

  @override
  Future<void> updateSubscription(
    String id, {
    String? status,
    DateTime? nextRenewal,
    int? anchorDay,
  }) async {
    final values = <String, Object?>{
      'status': ?status,
      if (nextRenewal != null) ...{
        'next_renewal': nextRenewal.millisecondsSinceEpoch,
        'anchor_day': anchorDay ?? nextRenewal.day,
      },
    };
    if (values.isEmpty) return;
    await (await _db).update(
      'subscriptions',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<bool> recordSubscriptionPayment({
    required SubscriptionRecord subscription,
    required int amountMinor,
    required String accountId,
    required DateTime paidAt,
  }) async {
    final operationId = subscriptionPaymentOperationId(
      subscription.id,
      subscription.nextRenewal,
    );
    return (await _db).transaction((txn) async {
      final inserted = await txn.insert('finance_entries', {
        'id': _uuid.v7(),
        'operation_id': operationId,
        'type': FinanceEntryType.expense.name,
        'amount_minor': amountMinor,
        'currency': subscription.currency,
        'description': subscription.serviceName,
        'category_name': 'Subscriptions',
        'account_id': accountId,
        'occurred_at': paidAt.millisecondsSinceEpoch,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      // 0 means the UNIQUE operation_id already exists: already paid.
      if (inserted == 0) return false;
      final next = advanceRenewal(
        subscription.nextRenewal,
        subscription.cycle,
        subscription.anchorDay,
      );
      await txn.update(
        'subscriptions',
        next == null
            ? {'status': 'renewed'}
            : {'next_renewal': next.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [subscription.id],
      );
      return true;
    });
  }

  @override
  Future<List<LifeDoc>> documents() async {
    final rows = await (await _db).query('documents');
    return rows
        .map(
          (row) => LifeDoc(
            id: row['id']! as String,
            collection: row['collection']! as String,
            data: Map<String, Object?>.from(
              jsonDecode(row['data']! as String) as Map<String, dynamic>,
            ),
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              row['created_at']! as int,
            ),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(
              row['updated_at']! as int,
            ),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<LifeDoc> putDocument(
    String collection,
    Map<String, Object?> data, {
    String? id,
  }) async {
    final database = await _db;
    final docId = id ?? _uuid.v7();
    final now = DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
    );
    final encoded = jsonEncode(data);
    final updated = await database.update(
      'documents',
      {'data': encoded, 'updated_at': now.millisecondsSinceEpoch},
      where: 'id = ? AND collection = ?',
      whereArgs: [docId, collection],
    );
    var createdAt = now;
    if (updated == 0) {
      await database.insert('documents', {
        'id': docId,
        'collection': collection,
        'data': encoded,
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
      });
    } else {
      final row = await database.query(
        'documents',
        columns: ['created_at'],
        where: 'id = ?',
        whereArgs: [docId],
      );
      createdAt = DateTime.fromMillisecondsSinceEpoch(
        row.first['created_at']! as int,
      );
    }
    return LifeDoc(
      id: docId,
      collection: collection,
      data: Map<String, Object?>.from(
        jsonDecode(encoded) as Map<String, dynamic>,
      ),
      createdAt: createdAt,
      updatedAt: now,
    );
  }

  @override
  Future<void> deleteDocument(String id) async {
    await (await _db).delete('documents', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<String?> readSetting(String key) async {
    final rows = await (await _db).query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  @override
  Future<void> writeSetting(String key, String value) async {
    await (await _db).insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<int> unassignedRecordCount() async {
    final database = await _db;
    var total = 0;
    // The automatically created Cash account is not counted as user content,
    // but it is assigned together with the records that reference it.
    for (final table in ownedTables.where((table) => table != 'accounts')) {
      total +=
          Sqflite.firstIntValue(
            await database.rawQuery(
              'SELECT COUNT(*) FROM $table WHERE owner_uid IS NULL',
            ),
          ) ??
          0;
    }
    return total;
  }

  /// Assigns every unowned record on this device to [uid] in one transaction
  /// and returns the number of rows changed. Per ADR-006 this runs only after
  /// the user explicitly confirms it for a verified account, as the first step
  /// of enabling cloud sync; signing in alone never calls it.
  Future<int> assignUnownedRecordsTo(String uid) async {
    if (uid.trim().isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'must not be empty');
    }
    return (await _db).transaction((txn) async {
      var changed = 0;
      for (final table in ownedTables) {
        changed += await txn.rawUpdate(
          'UPDATE $table SET owner_uid = ? WHERE owner_uid IS NULL',
          [uid],
        );
      }
      return changed;
    });
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  Future<void> _ensureCashAccount() async {
    final database = _database!;
    final count =
        Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM accounts'),
        ) ??
        0;
    if (count == 0) {
      await database.insert('accounts', {
        'id': _uuid.v7(),
        'name': 'Cash',
        'type': 'cash',
        'currency': 'PKR',
        'opening_minor': 0,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }

  @override
  Future<List<FinanceAccount>> accounts() async {
    final rows = await (await _db).query('accounts', orderBy: 'created_at ASC');
    return rows.map(FinanceAccount.fromMap).toList(growable: false);
  }

  @override
  Future<List<FinanceEntry>> financeEntries() async {
    final rows = await (await _db).query(
      'finance_entries',
      orderBy: 'occurred_at DESC',
      limit: 250,
    );
    return rows.map(FinanceEntry.fromMap).toList(growable: false);
  }

  @override
  Future<List<LifeTask>> tasks() async {
    final rows = await (await _db).query(
      'tasks',
      orderBy: 'CASE WHEN due_at IS NULL THEN 1 ELSE 0 END, due_at ASC, created_at DESC',
    );
    return rows.map(LifeTask.fromMap).toList(growable: false);
  }

  @override
  Future<List<LifeGoal>> goals() async {
    final rows = await (await _db).query('goals', orderBy: 'created_at DESC');
    return rows.map(LifeGoal.fromMap).toList(growable: false);
  }

  @override
  Future<List<PersonProfile>> people() async {
    final rows = await (await _db).query(
      'people',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(PersonProfile.fromMap).toList(growable: false);
  }

  @override
  Future<List<SubscriptionRecord>> subscriptions() async {
    final rows = await (await _db).query(
      'subscriptions',
      orderBy: 'next_renewal ASC',
    );
    return rows.map(SubscriptionRecord.fromMap).toList(growable: false);
  }

  @override
  Future<void> addFinanceEntry({
    required FinanceEntryType type,
    required int amountMinor,
    required String currency,
    required String description,
    required String category,
    required String accountId,
    required DateTime occurredAt,
  }) async {
    final id = _uuid.v7();
    await (await _db).insert('finance_entries', {
      'id': id,
      'operation_id': id,
      'type': type.name,
      'amount_minor': amountMinor,
      'currency': currency,
      'description': description.trim(),
      'category_name': category,
      'account_id': accountId,
      'occurred_at': occurredAt.millisecondsSinceEpoch,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> addTask({
    required String title,
    required TaskKind kind,
    required int priority,
    DateTime? dueAt,
    String? subject,
  }) async {
    await (await _db).insert('tasks', {
      'id': _uuid.v7(),
      'title': title.trim(),
      'kind': kind.name,
      'status': TaskStatus.open.name,
      'priority': priority,
      'due_at': dueAt?.millisecondsSinceEpoch,
      'subject': (subject?.trim().isEmpty ?? true) ? null : subject!.trim(),
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> toggleTask(LifeTask task) async {
    final completed = !task.isCompleted;
    await (await _db).update(
      'tasks',
      {
        'status': completed ? TaskStatus.completed.name : TaskStatus.open.name,
        'completed_at': completed
            ? DateTime.now().millisecondsSinceEpoch
            : null,
      },
      where: 'id = ?',
      whereArgs: [task.id],
    );
  }

  @override
  Future<void> addGoal({
    required String title,
    required String category,
    required double targetValue,
    required double currentValue,
    required String unit,
    DateTime? targetDate,
  }) async {
    await (await _db).insert('goals', {
      'id': _uuid.v7(),
      'title': title.trim(),
      'category_name': category,
      'target_value': targetValue,
      'current_value': currentValue,
      'unit': unit.trim(),
      'target_date': targetDate?.millisecondsSinceEpoch,
      'status': GoalStatus.active.name,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> addPerson({
    required String name,
    required String relationship,
    DateTime? birthday,
  }) async {
    await (await _db).insert('people', {
      'id': _uuid.v7(),
      'name': name.trim(),
      'relationship': relationship,
      'birthday': birthday?.millisecondsSinceEpoch,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> addSubscription({
    required String serviceName,
    required String plan,
    required int? priceMinor,
    required String currency,
    required DateTime nextRenewal,
    required String cycle,
  }) async {
    await (await _db).insert('subscriptions', {
      'id': _uuid.v7(),
      'service_name': serviceName.trim(),
      'plan': plan.trim(),
      'price_minor': priceMinor,
      'currency': currency,
      'next_renewal': nextRenewal.millisecondsSinceEpoch,
      'anchor_day': nextRenewal.day,
      'cycle': cycle,
      'status': 'active',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }
}
