import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lifeos_db_test');
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  /// Builds a database exactly as the first released build left it.
  Future<String> createVersion1Database() async {
    final path = p.join(dir.path, 'lifeos.db');
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          final batch = db.batch();
          SqliteLifeOSRepository.createSchemaV1(batch);
          await batch.commit(noResult: true);
        },
      ),
    );
    await db.insert('accounts', {
      'id': 'cash-1',
      'name': 'Cash',
      'type': 'cash',
      'currency': 'PKR',
      'opening_minor': 0,
      'created_at': 1,
    });
    await db.insert('finance_entries', {
      'id': 'entry-1',
      'operation_id': 'entry-1',
      'type': 'expense',
      'amount_minor': 125050,
      'currency': 'PKR',
      'description': 'Groceries',
      'category_name': 'Food',
      'account_id': 'cash-1',
      'occurred_at': 2,
      'created_at': 2,
    });
    await db.insert('tasks', {
      'id': 'task-1',
      'title': 'Submit assignment',
      'kind': 'academic',
      'status': 'open',
      'priority': 1,
      'created_at': 3,
    });
    await db.insert('people', {
      'id': 'person-1',
      'name': 'Ayesha',
      'relationship': 'friend',
      'created_at': 4,
    });
    await db.close();
    return path;
  }

  test('upgrading from version 1 preserves every existing record', () async {
    final path = await createVersion1Database();
    final repository = SqliteLifeOSRepository(
      factory: databaseFactoryFfi,
      path: path,
    );
    await repository.initialize();

    final accounts = await repository.accounts();
    expect(accounts.map((a) => a.id), ['cash-1']);
    final entries = await repository.financeEntries();
    expect(entries.single.amountMinor, 125050);
    expect(entries.single.description, 'Groceries');
    expect((await repository.tasks()).single.title, 'Submit assignment');
    expect((await repository.people()).single.name, 'Ayesha');

    // Existing records are unassigned: they belong to this device only.
    expect(await repository.unassignedRecordCount(), 3);
    await repository.close();

    final raw = await databaseFactoryFfi.openDatabase(path);
    expect(await raw.getVersion(), SqliteLifeOSRepository.schemaVersion);
    final owners = await raw.rawQuery('SELECT owner_uid FROM finance_entries');
    expect(owners.single['owner_uid'], isNull);
    await raw.close();
  });

  test('settings persist across reopening the database', () async {
    final path = p.join(dir.path, 'fresh.db');
    var repository = SqliteLifeOSRepository(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(await repository.readSetting('auth.offline_mode'), isNull);
    await repository.writeSetting('auth.offline_mode', 'true');
    await repository.writeSetting('auth.offline_mode', 'false');
    await repository.close();

    repository = SqliteLifeOSRepository(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(await repository.readSetting('auth.offline_mode'), 'false');
    // A fresh install still gets exactly one Cash account and no records.
    expect(await repository.accounts(), hasLength(1));
    expect(await repository.unassignedRecordCount(), 0);
    await repository.close();
  });

  test('assignment claims only unowned records and is idempotent', () async {
    final path = await createVersion1Database();
    final repository = SqliteLifeOSRepository(
      factory: databaseFactoryFfi,
      path: path,
    );

    // 1 account + 1 entry + 1 task + 1 person.
    expect(await repository.assignUnownedRecordsTo('uid-a'), 4);
    expect(await repository.unassignedRecordCount(), 0);
    // A second account cannot take records already assigned to the first.
    expect(await repository.assignUnownedRecordsTo('uid-b'), 0);
    expect(() => repository.assignUnownedRecordsTo(' '), throwsArgumentError);
    // Records remain readable on the device after assignment.
    expect(await repository.financeEntries(), hasLength(1));
    await repository.close();
  });

  test('v3: payments are idempotent and documents round-trip', () async {
    final path = await createVersion1Database();
    final raw = await databaseFactoryFfi.openDatabase(path);
    await raw.insert('subscriptions', {
      'id': 'sub-1',
      'service_name': 'Discord',
      'plan': 'Nitro',
      'price_minor': 200000,
      'currency': 'PKR',
      'next_renewal': DateTime(2027, 1, 31).millisecondsSinceEpoch,
      'cycle': 'monthly',
      'status': 'active',
      'created_at': 5,
    });
    await raw.close();

    final repository = SqliteLifeOSRepository(
      factory: databaseFactoryFfi,
      path: path,
    );
    final sub = (await repository.subscriptions()).single;
    // Backfilled from the stored renewal date during the v3 upgrade.
    expect(sub.anchorDay, 31);
    expect(
      await repository.recordSubscriptionPayment(
        subscription: sub,
        amountMinor: 200000,
        accountId: 'cash-1',
        paidAt: DateTime(2027, 1, 31),
      ),
      isTrue,
    );
    expect(
      await repository.recordSubscriptionPayment(
        subscription: sub,
        amountMinor: 200000,
        accountId: 'cash-1',
        paidAt: DateTime(2027, 1, 31),
      ),
      isFalse,
    );
    expect(await repository.financeEntries(), hasLength(2));
    expect(
      (await repository.subscriptions()).single.nextRenewal,
      DateTime(2027, 2, 28),
    );

    final saved = await repository.putDocument('habits', {
      'name': 'Read',
      'weekdays': [1, 3],
    });
    await repository.putDocument('habits', {
      'name': 'Read daily',
      'weekdays': <int>[],
    }, id: saved.id);
    final docs = await repository.documents();
    expect(docs.single.text('name'), 'Read daily');
    expect(docs.single.createdAt, saved.createdAt);
    expect(await repository.unassignedRecordCount(), 6);
    await repository.deleteDocument(saved.id);
    expect(await repository.documents(), isEmpty);
    await repository.close();
  });
}
