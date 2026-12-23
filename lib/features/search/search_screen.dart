import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/education/education_screens.dart';
import 'package:lifeos/features/notes/notes_screens.dart';
import 'package:lifeos/features/subscriptions/subscription_detail.dart';

class SearchResult {
  const SearchResult(
    this.module,
    this.title,
    this.detail,
    this.icon, [
    this.open,
  ]);

  final String module;
  final String title;
  final String detail;
  final IconData icon;
  final Widget Function()? open;
}

/// Local search across modules. Trashed notes are excluded. Nothing is sent
/// to a server or indexed in the cloud (spec 18.2).
List<SearchResult> searchAll(AppState s, String rawQuery) {
  final q = rawQuery.trim().toLowerCase();
  if (q.length < 2) return const [];
  bool has(String text) => text.toLowerCase().contains(q);
  final results = <SearchResult>[];
  for (final t in s.tasks) {
    if (has(t.title) || has(t.subject ?? '')) {
      results.add(
        SearchResult(
          'Tasks',
          t.title,
          t.isCompleted
              ? 'Completed'
              : (t.dueAt == null
                    ? 'No date'
                    : DateFormat('d MMM').format(t.dueAt!)),
          Icons.check_circle_outline_rounded,
        ),
      );
    }
  }
  for (final e in s.financeEntries) {
    if (has(e.description) || has(e.category)) {
      results.add(
        SearchResult(
          'Transactions',
          e.description,
          '${e.category} · ${Money.format(e.amountMinor, currency: e.currency)} · ${DateFormat('d MMM yyyy').format(e.occurredAt)}',
          Icons.receipt_long_outlined,
        ),
      );
    }
  }
  for (final g in s.goals) {
    if (has(g.title) || has(g.category)) {
      results.add(
        SearchResult('Goals', g.title, g.category, Icons.flag_outlined),
      );
    }
  }
  for (final p in s.people) {
    if (has(p.name)) {
      results.add(
        SearchResult(
          'People',
          p.name,
          p.relationship,
          Icons.person_outline_rounded,
        ),
      );
    }
  }
  for (final sub in s.subscriptions) {
    if (has(sub.serviceName) || has(sub.plan)) {
      results.add(
        SearchResult(
          'Subscriptions',
          sub.serviceName,
          sub.plan,
          Icons.autorenew_rounded,
          () => SubscriptionDetailScreen(appState: s, subscriptionId: sub.id),
        ),
      );
    }
  }
  for (final d in s.docs(Collections.subjects)) {
    if (has(d.text('name')) ||
        has(d.text('code')) ||
        has(d.text('instructor'))) {
      results.add(
        SearchResult(
          'Subjects',
          d.text('name'),
          d.text('code'),
          Icons.school_outlined,
          () => SubjectDetailScreen(appState: s, subjectId: d.id),
        ),
      );
    }
  }
  for (final d in s.docs(Collections.notes)) {
    if (d.date('trashedAt') != null) continue;
    if (has(d.text('title')) ||
        has(d.text('body')) ||
        d.list('tags').any((t) => has('$t'))) {
      results.add(
        SearchResult(
          'Notes',
          d.text('title').isEmpty ? 'Untitled' : d.text('title'),
          d.text('body').replaceAll('\n', ' '),
          Icons.note_outlined,
          () => NoteEditor(appState: s, note: d),
        ),
      );
    }
  }
  for (final d in s.docs(Collections.journal)) {
    if (has(d.text('title')) || has(d.text('body'))) {
      results.add(
        SearchResult(
          'Journal',
          d.text('title').isEmpty
              ? DateFormat('d MMM yyyy').format(d.date('date') ?? d.createdAt)
              : d.text('title'),
          d.text('body').replaceAll('\n', ' '),
          Icons.auto_stories_outlined,
          () => JournalEditor(appState: s, entry: d),
        ),
      );
    }
  }
  for (final d in s.docs(Collections.habits)) {
    if (has(d.text('name'))) {
      results.add(
        SearchResult('Habits', d.text('name'), '', Icons.loop_rounded),
      );
    }
  }
  for (final d in s.docs(Collections.debts)) {
    if (has(d.text('personName')) || has(d.text('note'))) {
      results.add(
        SearchResult(
          'Lent & borrowed',
          d.text('personName'),
          d.text('note'),
          Icons.handshake_outlined,
        ),
      );
    }
  }
  return results;
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _query = '';
  String _module = 'All';

  @override
  Widget build(BuildContext context) {
    final all = searchAll(widget.appState, _query);
    final modules = {for (final r in all) r.module}.toList();
    final results = _module == 'All' || !modules.contains(_module)
        ? all
        : all.where((r) => r.module == _module).toList();
    final grouped = <String, List<SearchResult>>{};
    for (final r in results) {
      grouped.putIfAbsent(r.module, () => []).add(r);
    }
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          GlassSearchField(
            autofocus: true,
            hint: 'Tasks, money, notes, people…',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          if (_query.trim().length < 2) ...[
            const SizedBox(height: 30),
            const Center(
              child: IconTile(Icons.manage_search_rounded, size: 60),
            ),
            const SizedBox(height: 14),
            Text(
              'Search everything',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Results come from this device only, instantly.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ] else if (results.isEmpty) ...[
            const SizedBox(height: 40),
            Text(
              'No matches for "${_query.trim()}"',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            if (modules.length > 1) ...[
              FilterChipBar<String>(
                choices: [
                  Choice('All', 'All · ${all.length}'),
                  for (final m in modules)
                    Choice(m, '$m · ${all.where((r) => r.module == m).length}'),
                ],
                selected: modules.contains(_module) ? _module : 'All',
                onSelected: (v) => setState(() => _module = v),
              ),
              const SizedBox(height: 6),
            ],
            for (final MapEntry(key: module, value: items)
                in grouped.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
                child: Text(
                  module,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              GlassCard(
                child: Column(
                  children: [
                    for (final (i, r) in items.indexed) ...[
                      if (i > 0) const Divider(indent: 68),
                      ListTile(
                        leading: IconTile(r.icon, size: 38),
                        title: Text(
                          r.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: r.detail.isEmpty
                            ? null
                            : Text(
                                r.detail,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailing: r.open == null
                            ? null
                            : const Icon(Icons.chevron_right_rounded),
                        onTap: r.open == null
                            ? () => copyToClipboard(context, r.title)
                            : () => pushPage(context, r.open!()),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
