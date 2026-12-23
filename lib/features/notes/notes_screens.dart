import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/forms/quick_forms.dart';

/// Notes in the trash are kept until removed by the user ("restore deleted
/// notes"); nothing is purged automatically.
bool _trashed(LifeDoc note) => note.date('trashedAt') != null;

class NotesScreen extends StatefulWidget {
  const NotesScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  String _query = '';
  String _filter = 'all';
  String _sort = 'edited';

  bool get _showTrash => _filter == 'trash';

  AppState get appState => widget.appState;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Notes & journal'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Notes'),
              Tab(text: 'Journal'),
            ],
          ),
        ),
        floatingActionButton: Builder(
          builder: (context) => FloatingActionButton.extended(
            onPressed: () => pushPage(
              context,
              DefaultTabController.of(context).index == 0
                  ? NoteEditor(appState: appState)
                  : JournalEditor(appState: appState),
            ),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Write'),
          ),
        ),
        body: ListenableBuilder(
          listenable: appState,
          builder: (context, _) =>
              TabBarView(children: [_notes(context), _journal(context)]),
        ),
      ),
    );
  }

  Widget _notes(BuildContext context) {
    final q = _query.toLowerCase();
    final notes =
        appState
            .docs(Collections.notes)
            .where((n) => _trashed(n) == _showTrash)
            .where(
              (n) =>
                  _filter == 'all' ||
                  _filter == 'trash' ||
                  (_filter == 'pinned' && n.flag('pinned')) ||
                  n.list('tags').any((t) => '#$t' == _filter),
            )
            .where((n) {
              if (q.isEmpty) return true;
              return n.text('title').toLowerCase().contains(q) ||
                  n.text('body').toLowerCase().contains(q) ||
                  n.list('tags').any((t) => '$t'.toLowerCase().contains(q));
            })
            .toList()
          ..sort((a, b) {
            if (a.flag('pinned') != b.flag('pinned')) {
              return a.flag('pinned') ? -1 : 1;
            }
            return switch (_sort) {
              'created' => b.createdAt.compareTo(a.createdAt),
              'title' =>
                a
                    .text('title')
                    .toLowerCase()
                    .compareTo(b.text('title').toLowerCase()),
              _ => b.updatedAt.compareTo(a.updatedAt),
            };
          });
    final tags = {
      for (final n in appState.docs(Collections.notes))
        if (!_trashed(n))
          for (final t in n.list('tags'))
            if ('$t'.isNotEmpty) '#$t',
    }.toList()..sort();
    return LifeOSPage(
      children: [
        ListToolbar<String, String>(
          hint: 'Search notes and tags',
          onSearch: (v) => setState(() => _query = v),
          filters: [
            const Choice('all', 'All'),
            const Choice('pinned', 'Pinned', icon: Icons.push_pin_outlined),
            for (final tag in tags) Choice(tag, tag),
            const Choice('trash', 'Trash', icon: Icons.delete_outline_rounded),
          ],
          filter:
              _filter == 'all' ||
                  _filter == 'pinned' ||
                  _filter == 'trash' ||
                  tags.contains(_filter)
              ? _filter
              : 'all',
          onFilter: (v) => setState(() => _filter = v),
          sorts: const [
            Choice('edited', 'Last edited'),
            Choice('created', 'Date created'),
            Choice('title', 'Title'),
          ],
          sort: _sort,
          onSort: (v) => setState(() => _sort = v),
        ),
        if (notes.isEmpty)
          GlassCard(
            child: ListTile(
              title: Text(
                _showTrash
                    ? 'Trash is empty.'
                    : q.isEmpty
                    ? 'No notes yet.'
                    : 'No matching notes.',
              ),
            ),
          )
        else
          GlassCard(
            child: Column(
              children: [
                for (final note in notes)
                  ListTile(
                    leading: Icon(
                      note.flag('pinned')
                          ? Icons.push_pin_rounded
                          : Icons.note_outlined,
                    ),
                    title: Text(
                      note.text('title').isEmpty
                          ? 'Untitled'
                          : note.text('title'),
                    ),
                    subtitle: Text(
                      [
                        DateFormat('d MMM, HH:mm').format(note.updatedAt),
                        if (note.list('tags').isNotEmpty)
                          note.list('tags').map((t) => '#$t').join(' '),
                        note.text('body').replaceAll('\n', ' '),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: _showTrash
                        ? null
                        : () => pushPage(
                            context,
                            NoteEditor(appState: appState, note: note),
                          ),
                    trailing: _showTrash
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Restore',
                                onPressed: () => appState.putDoc(
                                  Collections.notes,
                                  {...note.data, 'trashedAt': null},
                                  id: note.id,
                                ),
                                icon: const Icon(Icons.restore_rounded),
                              ),
                              IconButton(
                                tooltip: 'Delete forever',
                                onPressed: () async {
                                  if (await confirmAction(
                                    context,
                                    title: 'Delete forever?',
                                    message: 'This note cannot be restored.',
                                  )) {
                                    await appState.deleteDoc(note.id);
                                  }
                                },
                                icon: const Icon(Icons.delete_forever_outlined),
                              ),
                            ],
                          )
                        : null,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _journal(BuildContext context) {
    final entries = appState.docs(Collections.journal)
      ..sort(
        (a, b) => (b.date('date') ?? b.createdAt).compareTo(
          a.date('date') ?? a.createdAt,
        ),
      );
    return LifeOSPage(
      children: [
        if (entries.isEmpty)
          const GlassCard(
            child: ListTile(
              title: Text('Your journal is empty.'),
              subtitle: Text(
                'Private reflections, gratitude and memories. Several entries per day are fine.',
              ),
            ),
          )
        else
          GlassCard(
            child: Column(
              children: [
                for (final entry in entries)
                  ListTile(
                    leading: const Icon(Icons.auto_stories_outlined),
                    title: Text(
                      entry.text('title').isEmpty
                          ? DateFormat('EEEE, d MMM')
                                .format(entry.date('date') ?? entry.createdAt)
                          : entry.text('title'),
                    ),
                    subtitle: Text(
                      [
                        DateFormat('d MMM yyyy')
                            .format(entry.date('date') ?? entry.createdAt),
                        if (entry.text('mood').isNotEmpty) entry.text('mood'),
                        entry.text('body').replaceAll('\n', ' '),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => pushPage(
                      context,
                      JournalEditor(appState: appState, entry: entry),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Autosaves locally about half a second after typing stops, and on close.
class NoteEditor extends StatefulWidget {
  const NoteEditor({required this.appState, super.key, this.note});

  final AppState appState;
  final LifeDoc? note;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _title = TextEditingController(text: widget.note?.text('title'));
  late final _body = TextEditingController(text: widget.note?.text('body'));
  late final _tags = TextEditingController(
    text: widget.note?.list('tags').join(', ') ?? '',
  );
  late String? _id = widget.note?.id;
  late bool _pinned = widget.note?.flag('pinned') ?? false;
  Timer? _debounce;
  bool _saved = true;

  @override
  void dispose() {
    _debounce?.cancel();
    if (!_saved) _save();
    _title.dispose();
    _body.dispose();
    _tags.dispose();
    super.dispose();
  }

  void _changed() {
    _saved = false;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _save);
    setState(() {});
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final body = _body.text;
    if (_id == null && title.isEmpty && body.trim().isEmpty) return;
    _saved = true;
    final doc = await widget.appState.putDoc(Collections.notes, {
      'title': title,
      'body': body,
      'pinned': _pinned,
      'tags': _tags.text
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(),
      'trashedAt': null,
    }, id: _id);
    _id = doc.id;
    if (mounted) setState(() {});
  }

  Future<void> _makeTask() async {
    final lines = _body.text
        .split('\n')
        .map(
          (l) =>
              l.replaceFirst(RegExp(r'^\s*([-*]|\[ ?\]|\d+\.)\s*'), '').trim(),
        )
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      showSnack(context, 'Write a line first, then turn it into a task.');
      return;
    }
    final line = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Turn a line into a task'),
        children: [
          for (final line in lines.take(30))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, line),
              child: Text(line),
            ),
        ],
      ),
    );
    if (line == null) return;
    await widget.appState.addTask(
      title: line,
      kind: TaskKind.personal,
      priority: 1,
    );
    if (mounted) showSnack(context, 'Task created. The note is unchanged.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _saved ? 'Saved on this device' : 'Saving...',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        actions: [
          IconButton(
            tooltip: _pinned ? 'Unpin' : 'Pin',
            onPressed: () {
              _pinned = !_pinned;
              _changed();
            },
            icon: Icon(
              _pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Turn a line into a task',
            onPressed: _makeTask,
            icon: const Icon(Icons.add_task_rounded),
          ),
          if (_id != null)
            IconButton(
              tooltip: 'Move to trash',
              onPressed: () async {
                _debounce?.cancel();
                final title = _title.text.trim();
                await widget.appState.putDoc(Collections.notes, {
                  'title': title,
                  'body': _body.text,
                  'pinned': _pinned,
                  'tags': _tags.text
                      .split(',')
                      .map((t) => t.trim())
                      .where((t) => t.isNotEmpty)
                      .toList(),
                  'trashedAt': DateTime.now().millisecondsSinceEpoch,
                }, id: _id);
                _saved = true;
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _title,
            onChanged: (_) => _changed(),
            style: Theme.of(context).textTheme.titleLarge,
            decoration: const InputDecoration(
              hintText: 'Title',
              border: InputBorder.none,
              filled: false,
            ),
          ),
          TextField(
            controller: _tags,
            onChanged: (_) => _changed(),
            decoration: const InputDecoration(
              hintText: 'Tags, separated by commas',
              prefixIcon: Icon(Icons.tag_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            onChanged: (_) => _changed(),
            maxLines: null,
            minLines: 12,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              hintText: 'Start writing...',
              border: InputBorder.none,
              filled: false,
            ),
          ),
        ],
      ),
    );
  }
}

class JournalEditor extends StatefulWidget {
  const JournalEditor({required this.appState, super.key, this.entry});

  final AppState appState;
  final LifeDoc? entry;

  @override
  State<JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends State<JournalEditor> {
  static const _moods = ['Great', 'Good', 'Okay', 'Low', 'Rough'];
  static const _prompts = [
    'What went well today?',
    'What are you grateful for?',
    'What would you like to prioritise tomorrow?',
  ];
  late final _title = TextEditingController(text: widget.entry?.text('title'));
  late final _body = TextEditingController(text: widget.entry?.text('body'));
  late DateTime _date = widget.entry?.date('date') ?? DateTime.now();
  late String? _mood = widget.entry?.str('mood');
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_body.text.trim().isEmpty && _title.text.trim().isEmpty) {
      showSnack(context, 'Write something first.');
      return;
    }
    setState(() => _saving = true);
    await widget.appState.putDoc(Collections.journal, {
      'title': _title.text.trim(),
      'body': _body.text,
      'date': _date.millisecondsSinceEpoch,
      'mood': _mood,
    }, id: widget.entry?.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Journal'),
        actions: [
          if (widget.entry != null)
            IconButton(
              tooltip: 'Delete entry',
              onPressed: () async {
                if (await confirmAction(
                  context,
                  title: 'Delete this entry?',
                  message: 'It cannot be restored.',
                )) {
                  await widget.appState.deleteDoc(widget.entry!.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DateField(
            label: 'Date',
            date: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Title (optional)'),
          ),
          const SizedBox(height: 12),
          Text(
            'Mood label (optional)',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final mood in _moods)
                ChoiceChip(
                  label: chipLabel(context, mood, _mood == mood),
                  selected: _mood == mood,
                  onSelected: (s) => setState(() => _mood = s ? mood : null),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            children: [
              for (final prompt in _prompts)
                ActionChip(
                  label: Text(prompt),
                  onPressed: () {
                    final prefix = _body.text.isEmpty ? '' : '\n\n';
                    _body.text = '${_body.text}$prefix$prompt\n';
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            maxLines: null,
            minLines: 10,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              hintText: 'Write freely. This stays on your device.',
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save entry'),
          ),
        ),
      ),
    );
  }
}
