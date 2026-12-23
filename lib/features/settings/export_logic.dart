import 'dart:convert';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/features/education/education_logic.dart';

const exportSchemaVersion = 1;

/// Full machine-readable export with manifest, timestamp and schema version
/// (spec 18.3). LifeOS stores no attachments yet, so none are claimed.
Map<String, Object?> buildFullExport(AppState s, {DateTime? now}) {
  final grouped = <String, List<Map<String, Object?>>>{};
  for (final doc in s.documents) {
    grouped.putIfAbsent(doc.collection, () => []).add({
      'id': doc.id,
      'createdAt': doc.createdAt.toIso8601String(),
      'updatedAt': doc.updatedAt.toIso8601String(),
      ...doc.data,
    });
  }
  String? iso(DateTime? d) => d?.toIso8601String();
  final modules = <String, Object?>{
    'accounts': [
      for (final a in s.accounts)
        {
          'id': a.id,
          'name': a.name,
          'type': a.type,
          'currency': a.currency,
          'openingMinor': a.openingMinor,
        },
    ],
    'financeEntries': [
      for (final e in s.financeEntries)
        {
          'id': e.id,
          'operationId': e.operationId,
          'type': e.type.name,
          'amountMinor': e.amountMinor,
          'currency': e.currency,
          'description': e.description,
          'category': e.category,
          'accountId': e.accountId,
          'occurredAt': iso(e.occurredAt),
        },
    ],
    'transfers': [
      for (final t in s.transfers)
        {
          'id': t.id,
          'fromAccountId': t.fromAccountId,
          'toAccountId': t.toAccountId,
          'amountMinor': t.amountMinor,
          'currency': t.currency,
          'feeMinor': t.feeMinor,
          'note': t.note,
          'occurredAt': iso(t.occurredAt),
        },
    ],
    'tasks': [
      for (final t in s.tasks)
        {
          'id': t.id,
          'title': t.title,
          'kind': t.kind.name,
          'status': t.status.name,
          'priority': t.priority,
          'dueAt': iso(t.dueAt),
          'subject': t.subject,
          'createdAt': iso(t.createdAt),
        },
    ],
    'goals': [
      for (final g in s.goals)
        {
          'id': g.id,
          'title': g.title,
          'category': g.category,
          'currentValue': g.currentValue,
          'targetValue': g.targetValue,
          'unit': g.unit,
          'status': g.status.name,
          'targetDate': iso(g.targetDate),
        },
    ],
    'people': [
      for (final p in s.people)
        {
          'id': p.id,
          'name': p.name,
          'relationship': p.relationship,
          'birthday': iso(p.birthday),
        },
    ],
    'subscriptions': [
      for (final sub in s.subscriptions)
        {
          'id': sub.id,
          'serviceName': sub.serviceName,
          'plan': sub.plan,
          'priceMinor': sub.priceMinor,
          'currency': sub.currency,
          'nextRenewal': iso(sub.nextRenewal),
          'cycle': sub.cycle,
          'anchorDay': sub.anchorDay,
          'status': sub.status,
        },
    ],
    ...grouped,
  };
  return {
    'manifest': {
      'format': 'lifeos-export',
      'schemaVersion': exportSchemaVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'moneyFormat': 'integer minor units with ISO currency code',
      'modules': {
        for (final entry in modules.entries)
          entry.key: (entry.value! as List).length,
      },
      'attachments': const <String>[],
    },
    'data': modules,
  };
}

String encodeFullExport(AppState s, {DateTime? now}) =>
    const JsonEncoder.withIndent('  ').convert(buildFullExport(s, now: now));

String _csvCell(Object? value) {
  final text = value?.toString() ?? '';
  // Quote when needed, and neutralise spreadsheet formula injection.
  final safe = RegExp(r'^[=+\-@]').hasMatch(text) ? "'$text" : text;
  if (safe.contains(RegExp(r'[",\n\r]'))) {
    return '"${safe.replaceAll('"', '""')}"';
  }
  return safe;
}

String toCsv(List<List<Object?>> rows) =>
    rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');

/// Spreadsheet-compatible ledger with the columns listed in spec 4.12.
String transactionsCsv(AppState s) {
  final accounts = {for (final a in s.accounts) a.id: a.name};
  return toCsv([
    [
      'transaction_id',
      'date_time',
      'currency',
      'amount',
      'type',
      'account',
      'category',
      'description',
    ],
    for (final e in s.financeEntries)
      [
        e.id,
        e.occurredAt.toIso8601String(),
        e.currency,
        (e.amountMinor / 100).toStringAsFixed(2),
        e.type.name,
        accounts[e.accountId] ?? e.accountId,
        e.category,
        e.description,
      ],
    for (final t in s.transfers)
      [
        t.id,
        t.occurredAt.toIso8601String(),
        t.currency,
        (t.amountMinor / 100).toStringAsFixed(2),
        'transfer',
        '${accounts[t.fromAccountId] ?? t.fromAccountId} -> ${accounts[t.toAccountId] ?? t.toAccountId}',
        'Transfer',
        t.note ?? '',
      ],
  ]);
}

String attendanceCsv(AppState s) {
  final subjects = {
    for (final d in s.docs(Collections.subjects)) d.id: Subject(d),
  };
  final records = s.docs(Collections.attendance)
    ..sort((a, b) => a.text('day').compareTo(b.text('day')));
  return toCsv([
    ['date', 'subject', 'code', 'status'],
    for (final r in records)
      [
        r.text('day'),
        subjects[r.text('subjectId')]?.name ?? '',
        subjects[r.text('subjectId')]?.code ?? '',
        r.text('status'),
      ],
  ]);
}
