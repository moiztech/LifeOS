import 'package:flutter/foundation.dart';

import 'package:lifeos/core/database/app_database.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/features/finance/finance_logic.dart';

class AppState extends ChangeNotifier {
  AppState(this.repository);

  final LifeOSRepository repository;

  bool isLoading = true;
  String? errorMessage;
  List<FinanceAccount> accounts = const [];
  List<FinanceEntry> financeEntries = const [];
  List<LifeTask> tasks = const [];
  List<LifeGoal> goals = const [];
  List<PersonProfile> people = const [];
  List<SubscriptionRecord> subscriptions = const [];
  List<TransferRecord> transfers = const [];
  List<LifeDoc> documents = const [];

  static const themeKey = 'pref.theme_mode';
  static const currencyKey = 'pref.currency';

  /// `system`, `light` or `dark`.
  String themeMode = 'system';

  /// Currency preselected in new records. Changing it never rewrites history.
  String defaultCurrency = 'PKR';

  /// Device notification scheduler, when the platform supports it.
  ChangeNotifier? deviceReminders;

  Future<void> initialize() async {
    try {
      await repository.initialize();
      themeMode = await repository.readSetting(themeKey) ?? 'system';
      defaultCurrency = await repository.readSetting(currencyKey) ?? 'PKR';
      await refresh(notifyLoading: false);
    } catch (error) {
      errorMessage = 'LifeOS could not open your local data. $error';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh({bool notifyLoading = true}) async {
    if (notifyLoading) {
      isLoading = true;
      notifyListeners();
    }
    try {
      final results = await Future.wait<Object>([
        repository.accounts(),
        repository.financeEntries(),
        repository.tasks(),
        repository.goals(),
        repository.people(),
        repository.subscriptions(),
        repository.transfers(),
        repository.documents(),
      ]);
      accounts = results[0] as List<FinanceAccount>;
      financeEntries = results[1] as List<FinanceEntry>;
      tasks = results[2] as List<LifeTask>;
      goals = results[3] as List<LifeGoal>;
      people = results[4] as List<PersonProfile>;
      subscriptions = results[5] as List<SubscriptionRecord>;
      transfers = results[6] as List<TransferRecord>;
      documents = results[7] as List<LifeDoc>;
      errorMessage = null;
    } catch (error) {
      errorMessage = 'Your data could not be refreshed. $error';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addFinanceEntry({
    required FinanceEntryType type,
    required int amountMinor,
    required String currency,
    required String description,
    required String category,
    required String accountId,
    required DateTime occurredAt,
  }) async {
    await repository.addFinanceEntry(
      type: type,
      amountMinor: amountMinor,
      currency: currency,
      description: description,
      category: category,
      accountId: accountId,
      occurredAt: occurredAt,
    );
    await refresh(notifyLoading: false);
  }

  Future<void> addTask({
    required String title,
    required TaskKind kind,
    required int priority,
    DateTime? dueAt,
    String? subject,
  }) async {
    await repository.addTask(
      title: title,
      kind: kind,
      priority: priority,
      dueAt: dueAt,
      subject: subject,
    );
    await refresh(notifyLoading: false);
  }

  Future<void> toggleTask(LifeTask task) async {
    await repository.toggleTask(task);
    await refresh(notifyLoading: false);
  }

  Future<void> addGoal({
    required String title,
    required String category,
    required double targetValue,
    required double currentValue,
    required String unit,
    DateTime? targetDate,
  }) async {
    await repository.addGoal(
      title: title,
      category: category,
      targetValue: targetValue,
      currentValue: currentValue,
      unit: unit,
      targetDate: targetDate,
    );
    await refresh(notifyLoading: false);
  }

  Future<void> addPerson({
    required String name,
    required String relationship,
    DateTime? birthday,
  }) async {
    await repository.addPerson(
      name: name,
      relationship: relationship,
      birthday: birthday,
    );
    await refresh(notifyLoading: false);
  }

  Future<void> addSubscription({
    required String serviceName,
    required String plan,
    required int? priceMinor,
    required String currency,
    required DateTime nextRenewal,
    required String cycle,
  }) async {
    await repository.addSubscription(
      serviceName: serviceName,
      plan: plan,
      priceMinor: priceMinor,
      currency: currency,
      nextRenewal: nextRenewal,
      cycle: cycle,
    );
    await refresh(notifyLoading: false);
  }

  // ---------------------------------------------------------------- documents

  /// Documents of one collection, newest first.
  List<LifeDoc> docs(String collection) =>
      documents.where((doc) => doc.collection == collection).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  LifeDoc? docById(String id) {
    for (final doc in documents) {
      if (doc.id == id) return doc;
    }
    return null;
  }

  Future<LifeDoc> putDoc(
    String collection,
    Map<String, Object?> data, {
    String? id,
  }) async {
    final doc = await repository.putDocument(collection, data, id: id);
    await refresh(notifyLoading: false);
    return doc;
  }

  Future<void> deleteDoc(String id) async {
    await repository.deleteDocument(id);
    await refresh(notifyLoading: false);
  }

  // ---------------------------------------------------------------- finance

  FinanceAccount? accountById(String id) {
    for (final account in accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  int accountBalance(FinanceAccount account) => computeAccountBalance(
    account: account,
    entries: financeEntries,
    transfers: transfers,
    debts: docs(Collections.debts),
  );

  Future<void> addAccount({
    required String name,
    required String type,
    required String currency,
    required int openingMinor,
  }) async {
    await repository.addAccount(
      name: name,
      type: type,
      currency: currency,
      openingMinor: openingMinor,
    );
    await refresh(notifyLoading: false);
  }

  Future<void> addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int amountMinor,
    required String currency,
    required DateTime occurredAt,
    int? feeMinor,
    String? note,
  }) async {
    await repository.addTransfer(
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      amountMinor: amountMinor,
      currency: currency,
      occurredAt: occurredAt,
      feeMinor: feeMinor,
      note: note,
    );
    await refresh(notifyLoading: false);
  }

  Future<void> deleteTransfer(String id) async {
    await repository.deleteTransfer(id);
    await refresh(notifyLoading: false);
  }

  Future<void> deleteRecord(RecordTable table, String id) async {
    await repository.deleteRecord(table, id);
    await refresh(notifyLoading: false);
  }

  Future<void> updateGoalProgress(String id, double value) async {
    await repository.updateGoalProgress(id, value);
    await refresh(notifyLoading: false);
  }

  Future<void> updateSubscription(
    String id, {
    String? status,
    DateTime? nextRenewal,
    int? anchorDay,
  }) async {
    await repository.updateSubscription(
      id,
      status: status,
      nextRenewal: nextRenewal,
      anchorDay: anchorDay,
    );
    await refresh(notifyLoading: false);
  }

  Future<bool> recordSubscriptionPayment({
    required SubscriptionRecord subscription,
    required int amountMinor,
    required String accountId,
    required DateTime paidAt,
  }) async {
    final created = await repository.recordSubscriptionPayment(
      subscription: subscription,
      amountMinor: amountMinor,
      accountId: accountId,
      paidAt: paidAt,
    );
    await refresh(notifyLoading: false);
    return created;
  }

  // ---------------------------------------------------------------- settings

  Future<void> setThemeMode(String mode) async {
    themeMode = mode;
    notifyListeners();
    await repository.writeSetting(themeKey, mode);
  }

  Future<void> setDefaultCurrency(String currency) async {
    defaultCurrency = currency;
    notifyListeners();
    await repository.writeSetting(currencyKey, currency);
  }

  int get monthExpenseMinor {
    final now = DateTime.now();
    return financeEntries
        .where(
          (entry) =>
              entry.type == FinanceEntryType.expense &&
              entry.occurredAt.year == now.year &&
              entry.occurredAt.month == now.month,
        )
        .fold(0, (sum, entry) => sum + entry.amountMinor);
  }

  int get monthIncomeMinor {
    final now = DateTime.now();
    return financeEntries
        .where(
          (entry) =>
              entry.type == FinanceEntryType.income &&
              entry.occurredAt.year == now.year &&
              entry.occurredAt.month == now.month,
        )
        .fold(0, (sum, entry) => sum + entry.amountMinor);
  }
}
