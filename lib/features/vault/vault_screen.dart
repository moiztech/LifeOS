import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/forms/quick_forms.dart';
import 'package:lifeos/features/vault/vault_crypto.dart';

/// Copies a secret and clears the clipboard after 45 seconds if it still
/// holds that secret.
Future<void> copySecret(
  BuildContext context,
  String value,
  String label,
) async {
  await copyToClipboard(context, value, label: label);
  Timer(const Duration(seconds: 45), () async {
    final current = await Clipboard.getData(Clipboard.kTextPlain);
    if (current?.text == value) {
      await Clipboard.setData(const ClipboardData(text: ''));
    }
  });
}

class VaultScreen extends StatefulWidget {
  const VaultScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

enum _VaultSort { name, recent, type }

class _VaultScreenState extends State<VaultScreen> {
  late final VaultSession _session = VaultSession(widget.appState);
  late final AppLifecycleListener _lifecycle;
  Timer? _idle;
  bool? _setUp;
  String _query = '';
  String _type = 'all';
  _VaultSort _sort = _VaultSort.name;

  @override
  void initState() {
    super.initState();
    _session.isSetUp().then((value) {
      if (mounted) setState(() => _setUp = value);
    });
    // Leaving the app locks the vault and closes any open item.
    _lifecycle = AppLifecycleListener(
      onHide: _lockAndPop,
      onPause: _lockAndPop,
    );
    _session.addListener(_bumpIdle);
  }

  void _bumpIdle() {
    _idle?.cancel();
    if (_session.isUnlocked) {
      _idle = Timer(const Duration(minutes: 3), _lockAndPop);
    }
  }

  Route<dynamic>? _ownRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ownRoute = ModalRoute.of(context);
  }

  void _lockAndPop() {
    if (!_session.isUnlocked) return;
    _session.lock();
    final own = _ownRoute;
    if (mounted && own != null) {
      Navigator.of(context).popUntil((route) => route == own);
    }
  }

  @override
  void dispose() {
    _idle?.cancel();
    _lifecycle.dispose();
    _session.lock();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        final setUp = _setUp;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Vault'),
            actions: [
              if (_session.isUnlocked)
                IconButton(
                  tooltip: 'Lock now',
                  icon: const Icon(Icons.lock_outline_rounded),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    _session.lock();
                  },
                ),
            ],
          ),
          floatingActionButton: _session.isUnlocked
              ? FloatingActionButton.extended(
                  onPressed: () => _add(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add item'),
                )
              : null,
          body: setUp == null
              ? const Center(child: CircularProgressIndicator.adaptive())
              : !setUp
              ? _SetupView(
                  onCreate: (code) async {
                    await _session.create(code);
                    if (mounted) setState(() => _setUp = true);
                  },
                )
              : !_session.isUnlocked
              ? _UnlockView(
                  onUnlock: _session.unlock,
                  onReset: () async {
                    await _session.reset();
                    if (mounted) setState(() => _setUp = false);
                  },
                )
              : _buildList(context),
        );
      },
    );
  }

  Future<void> _add(BuildContext context) async {
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'What would you like to keep?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.82,
                children: [
                  for (final MapEntry(:key, :value) in vaultTypes.entries)
                    Pressable(
                      onTap: () => Navigator.pop(sheet, key),
                      child: Column(
                        children: [
                          IconTile(value.icon, size: 52),
                          const SizedBox(height: 6),
                          Text(
                            value.label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (type == null || !context.mounted) return;
    await pushPage(context, VaultItemForm(session: _session, type: type));
  }

  Widget _buildList(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final items =
        _session.items
            .where((i) => _type == 'all' || i.type == _type)
            .where(
              (i) =>
                  q.isEmpty ||
                  i.title.toLowerCase().contains(q) ||
                  i.kind.label.toLowerCase().contains(q) ||
                  i.fields.entries.any(
                    (f) =>
                        !i.kind.secret.contains(f.key) &&
                        f.value.toLowerCase().contains(q),
                  ),
            )
            .toList()
          ..sort((a, b) {
            if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
            return switch (_sort) {
              _VaultSort.name => a.title.toLowerCase().compareTo(
                b.title.toLowerCase(),
              ),
              _VaultSort.recent => b.updatedAt.compareTo(a.updatedAt),
              _VaultSort.type => a.kind.label.compareTo(b.kind.label),
            };
          });
    final presentTypes = {for (final i in _session.items) i.type};
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
      children: [
        GlassCard(
          color: Theme.of(context).colorScheme.primary,
          radius: 26,
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(Icons.verified_user_outlined, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Builder(
                  builder: (context) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_session.items.length} '
                        '${_session.items.length == 1 ? 'item' : 'items'} protected',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'AES-256 encrypted · locks when you leave',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_session.items.isEmpty)
          EmptyCard(
            icon: Icons.badge_outlined,
            title: 'Your documents, one tap away',
            message: 'Keep ID card, passport, bank and card numbers here. Tap any field to copy it.',
            actionLabel: 'Add first item',
            onAction: () => _add(context),
          )
        else ...[
          ListToolbar<String, _VaultSort>(
            hint: 'Search the vault',
            onSearch: (v) => setState(() => _query = v),
            filters: [
              const Choice('all', 'All'),
              for (final MapEntry(:key, :value) in vaultTypes.entries)
                if (presentTypes.contains(key))
                  Choice(key, value.label, icon: value.icon),
            ],
            filter: presentTypes.contains(_type) ? _type : 'all',
            onFilter: (v) => setState(() => _type = v),
            sorts: const [
              Choice(_VaultSort.name, 'Name'),
              Choice(_VaultSort.recent, 'Recently updated'),
              Choice(_VaultSort.type, 'Type'),
            ],
            sort: _sort,
            onSort: (v) => setState(() => _sort = v),
          ),
          GlassCard(
            child: Column(
              children: [
                for (final (i, item) in items.indexed) ...[
                  if (i > 0) const Divider(indent: 68),
                  ListTile(
                    minTileHeight: 66,
                    leading: IconTile(item.kind.icon, size: 40),
                    title: Text(item.title),
                    subtitle: Text('${item.kind.label} · ${item.hint}'),
                    trailing: item.favorite
                        ? const Icon(Icons.star_rounded, size: 20)
                        : const Icon(Icons.chevron_right_rounded),
                    onTap: () => pushPage(
                      context,
                      VaultItemScreen(session: _session, itemId: item.id),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SetupView extends StatefulWidget {
  const _SetupView({required this.onCreate});

  final Future<void> Function(String passcode) onCreate;

  @override
  State<_SetupView> createState() => _SetupViewState();
}

class _SetupViewState extends State<_SetupView> {
  final _code = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _understood = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.length < 6) {
      setState(() => _error = 'Use at least 6 characters.');
      return;
    }
    if (_code.text != _confirm.text) {
      setState(() => _error = 'The two passcodes do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await widget.onCreate(_code.text);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
      children: [
        const Center(child: _VaultBadge()),
        const SizedBox(height: 20),
        Text(
          'Create your vault',
          textAlign: TextAlign.center,
          style: t.textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          'Everything inside is encrypted on this device with a key made from your passcode. LifeOS never stores the passcode itself.',
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium?.copyWith(
            color: t.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _code,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(
            labelText: 'Vault passcode',
            prefixIcon: Icon(Icons.password_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirm,
          obscureText: true,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Confirm passcode',
            prefixIcon: const Icon(Icons.password_rounded),
            errorText: _error,
          ),
        ),
        const SizedBox(height: 10),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _understood,
          onChanged: (v) => setState(() => _understood = v ?? false),
          title: const Text(
            'I understand that a forgotten passcode cannot be recovered.',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy || !_understood ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : const Text('Create vault'),
        ),
      ],
    );
  }
}

class _UnlockView extends StatefulWidget {
  const _UnlockView({required this.onUnlock, required this.onReset});

  final Future<bool> Function(String passcode) onUnlock;
  final Future<void> Function() onReset;

  @override
  State<_UnlockView> createState() => _UnlockViewState();
}

class _UnlockViewState extends State<_UnlockView> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.onUnlock(_code.text);
    if (!mounted) return;
    if (!ok) HapticFeedback.heavyImpact();
    setState(() {
      _busy = false;
      _error = ok ? null : 'That passcode is not right.';
      if (!ok) _code.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
      children: [
        const Center(child: _VaultBadge()),
        const SizedBox(height: 22),
        Text(
          'Vault locked',
          textAlign: TextAlign.center,
          style: t.textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        Text(
          'Enter your passcode to open it.',
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium?.copyWith(
            color: t.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 26),
        TextField(
          controller: _code,
          obscureText: true,
          autofocus: true,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Passcode',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            errorText: _error,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : const Text('Unlock'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            if (await confirmAction(
              context,
              title: 'Erase the vault?',
              message:
                  'Without the passcode the items cannot be decrypted. '
                  'Erasing deletes every vault item so you can start again.',
              confirmLabel: 'Delete',
            )) {
              await widget.onReset();
            }
          },
          child: const Text('Forgot passcode?'),
        ),
      ],
    );
  }
}

class _VaultBadge extends StatelessWidget {
  const _VaultBadge();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFFFFFFFF), Color(0xFFBEBEC4)]
              : const [Color(0xFF3A3A40), Color(0xFF060608)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.5 : 0.25),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Icon(
        Icons.shield_moon_outlined,
        size: 44,
        color: dark ? Colors.black : Colors.white,
      ),
    );
  }
}

class VaultItemScreen extends StatefulWidget {
  const VaultItemScreen({
    required this.session,
    required this.itemId,
    super.key,
  });

  final VaultSession session;
  final String itemId;

  @override
  State<VaultItemScreen> createState() => _VaultItemScreenState();
}

class _VaultItemScreenState extends State<VaultItemScreen> {
  final _revealed = <String>{};

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final matches = widget.session.items.where(
          (i) => i.id == widget.itemId,
        );
        if (matches.isEmpty) {
          return const Scaffold(body: SizedBox.shrink());
        }
        final item = matches.first;
        final t = Theme.of(context);
        final fields = [
          for (final field in item.kind.fields)
            if ((item.fields[field] ?? '').isNotEmpty) field,
          for (final field in item.fields.keys)
            if (!item.kind.fields.contains(field)) field,
        ];
        return Scaffold(
          appBar: AppBar(
            title: Text(item.kind.label),
            actions: [
              IconButton(
                tooltip: item.favorite ? 'Remove from favourites' : 'Favourite',
                icon: Icon(
                  item.favorite
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                ),
                onPressed: () => widget.session.save(
                  type: item.type,
                  title: item.title,
                  fields: item.fields,
                  favorite: !item.favorite,
                  id: item.id,
                ),
              ),
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => pushPage(
                  context,
                  VaultItemForm(
                    session: widget.session,
                    type: item.type,
                    item: item,
                  ),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Center(child: IconTile(item.kind.icon, size: 64)),
              const SizedBox(height: 12),
              Text(
                item.title,
                textAlign: TextAlign.center,
                style: t.textTheme.headlineSmall,
              ),
              Text(
                'Updated ${DateFormat('d MMM yyyy').format(item.updatedAt)}',
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              GroupedCard(
                indent: 16,
                children: [
                  for (final field in fields)
                    _FieldRow(
                      label: field,
                      value: item.fields[field]!,
                      secret: item.kind.secret.contains(field),
                      revealed: _revealed.contains(field),
                      onReveal: () => setState(
                        () => _revealed.contains(field)
                            ? _revealed.remove(field)
                            : _revealed.add(field),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Tap a field to copy it. Copied secrets clear from the clipboard after 45 seconds.',
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => copyToClipboard(
                  context,
                  [
                    item.title,
                    for (final f in fields) '$f: ${item.fields[f]}',
                  ].join('\n'),
                  label: 'All details',
                ),
                icon: const Icon(Icons.copy_all_rounded),
                label: const Text('Copy all details'),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: LifeOSColors.coral,
                ),
                onPressed: () async {
                  if (await confirmAction(
                    context,
                    title: 'Delete "${item.title}"?',
                    message: 'It is removed from the vault for good.',
                  )) {
                    await widget.session.delete(item.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete item'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.value,
    required this.secret,
    required this.revealed,
    required this.onReveal,
  });

  final String label;
  final String value;
  final bool secret;
  final bool revealed;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shown = secret && !revealed ? '•' * value.length.clamp(6, 16) : value;
    return ListTile(
      onTap: () => copySecret(context, value, label),
      onLongPress: secret ? onReveal : null,
      title: Text(
        label,
        style: t.textTheme.labelMedium?.copyWith(
          color: t.colorScheme.onSurfaceVariant,
        ),
      ),
      subtitle: Text(
        shown,
        style: t.textTheme.titleMedium?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
          letterSpacing: secret && !revealed ? 2 : 0.2,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (secret)
            IconButton(
              tooltip: revealed ? 'Hide' : 'Show',
              icon: Icon(
                revealed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
              ),
              onPressed: onReveal,
            ),
          IconButton(
            tooltip: 'Copy $label',
            icon: const Icon(Icons.copy_rounded, size: 19),
            onPressed: () => copySecret(context, value, label),
          ),
        ],
      ),
    );
  }
}

class VaultItemForm extends StatefulWidget {
  const VaultItemForm({
    required this.session,
    required this.type,
    super.key,
    this.item,
  });

  final VaultSession session;
  final String type;
  final VaultItem? item;

  @override
  State<VaultItemForm> createState() => _VaultItemFormState();
}

class _VaultItemFormState extends State<VaultItemForm> {
  late final VaultType _kind = vaultTypes[widget.type] ?? vaultTypes['note']!;
  late final _title = TextEditingController(
    text: widget.item?.title ?? _kind.label,
  );
  late final Map<String, TextEditingController> _fields = {
    for (final field in _kind.fields)
      field: TextEditingController(text: widget.item?.fields[field] ?? ''),
  };
  final _obscured = <String>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _obscured.addAll(
      _kind.secret.where((f) => f == 'Password' || f == 'CVV' || f == 'PIN'),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.session.save(
        type: widget.type,
        title: _title.text,
        fields: {
          for (final MapEntry(:key, :value) in _fields.entries) key: value.text,
        },
        favorite: widget.item?.favorite ?? false,
        id: widget.item?.id,
      ),
      success: 'Saved to vault',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  TextInputType _keyboard(String field) {
    final f = field.toLowerCase();
    if (f.contains('date') || f.contains('expiry')) {
      return TextInputType.datetime;
    }
    if (f == 'cvv' ||
        f == 'pin' ||
        f.contains('card number') ||
        f.contains('branch')) {
      return TextInputType.number;
    }
    if (f.contains('email') || f.contains('website')) {
      return TextInputType.emailAddress;
    }
    if (f == 'note') return TextInputType.multiline;
    return TextInputType.text;
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: widget.item == null ? 'New ${_kind.label.toLowerCase()}' : 'Edit',
      saveLabel: 'Save securely',
      saving: _saving,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: IconTile(_kind.icon, size: 56)),
          const SizedBox(height: 18),
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          for (final field in _kind.fields) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _fields[field],
              keyboardType: _keyboard(field),
              maxLines: field == 'Note' ? 8 : 1,
              minLines: field == 'Note' ? 4 : 1,
              obscureText: _obscured.contains(field),
              autocorrect: false,
              enableSuggestions: !_kind.secret.contains(field),
              decoration: InputDecoration(
                labelText: field,
                alignLabelWithHint: field == 'Note',
                suffixIcon: _kind.secret.contains(field)
                    ? IconButton(
                        tooltip: _obscured.contains(field) ? 'Show' : 'Hide',
                        icon: Icon(
                          _obscured.contains(field)
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscured.contains(field)
                              ? _obscured.remove(field)
                              : _obscured.add(field),
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
