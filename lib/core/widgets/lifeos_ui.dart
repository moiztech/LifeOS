import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/widgets/glass.dart';

export 'package:lifeos/core/widgets/glass.dart';

/// A scrolling page with an iOS-style large title.
class LifeOSPage extends StatelessWidget {
  const LifeOSPage({
    required this.children,
    super.key,
    this.title,
    this.subtitle,
    this.eyebrow,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 132),
  });

  final String? title;
  final String? subtitle;

  /// Small caps line above the title, such as today's date.
  final String? eyebrow;
  final List<Widget> actions;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        key: PageStorageKey(title ?? children.hashCode),
        slivers: [
          if (title != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (eyebrow != null) ...[
                                Text(
                                  eyebrow!.toUpperCase(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    letterSpacing: 1.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                              ],
                              Text(
                                title!,
                                style: theme.textTheme.headlineMedium,
                              ),
                              if (subtitle != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  subtitle!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: actions,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: padding,
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10, left: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.onSurfaceVariant,
                visualDensity: VisualDensity.compact,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(action!),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyCard extends StatelessWidget {
  const EmptyCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        children: [
          IconTile(icon, size: 56),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(fontSize: 17),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class MetricCard extends StatelessWidget {
  const MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    super.key,
    this.caption,
    this.accent,
    this.onTap,
  });

  final String label;
  final String value;
  final String? caption;
  final IconData icon;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon, color: accent, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 4),
            Text(
              caption!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.color, this.icon});

  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final effective = color ?? theme.colorScheme.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: effective.withValues(
          alpha: color == null ? 0.07 : (dark ? 0.2 : 0.12),
        ),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: effective),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: effective,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks before removing something. Returns true only on explicit confirmation.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  HapticFeedback.mediumImpact();
  final destructive = const {
    'Delete',
    'Remove',
    'Cancel subscription',
    'Delete forever',
  }.contains(confirmLabel);
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: LifeOSColors.coral,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(64, 46),
                )
              : FilledButton.styleFrom(minimumSize: const Size(64, 46)),
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Copies [value] to the clipboard and confirms it.
Future<void> copyToClipboard(
  BuildContext context,
  String value, {
  String? label,
}) async {
  await Clipboard.setData(ClipboardData(text: value));
  HapticFeedback.lightImpact();
  if (context.mounted) {
    showSnack(context, '${label ?? 'Text'} copied');
  }
}

/// Runs [action] and reports failures as a calm message instead of crashing.
Future<bool> runGuarded(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (success != null && context.mounted) showSnack(context, success);
    return true;
  } on ArgumentError catch (error) {
    if (context.mounted) showSnack(context, '${error.message}');
  } catch (error) {
    if (context.mounted) showSnack(context, 'Could not save. $error');
  }
  return false;
}

Future<T?> pushPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

/// A simple labelled progress bar; [fraction] is clamped to 0..1.
class ProgressRow extends StatelessWidget {
  const ProgressRow({
    required this.label,
    required this.fraction,
    required this.trailing,
    super.key,
    this.color,
  });

  final String label;
  final double fraction;
  final String trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                trailing,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          GlassProgressBar(fraction: fraction, color: color),
        ],
      ),
    );
  }
}

/// A slim, rounded progress track with a polished fill.
class GlassProgressBar extends StatelessWidget {
  const GlassProgressBar({
    required this.fraction,
    super.key,
    this.color,
    this.height = 7,
  });

  final double fraction;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fill = color ?? theme.colorScheme.onSurface;
    final value = fraction.isNaN ? 0.0 : fraction.clamp(0.0, 1.0);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(99),
      ),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        // heightFactor 1: the track aligns its child, so without it the
        // fill would get loose constraints and draw zero pixels tall.
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: LinearGradient(
                colors: [fill.withValues(alpha: 0.75), fill],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An iOS inset-grouped list: one glass card, rows separated by hairlines.
class GroupedCard extends StatelessWidget {
  const GroupedCard({required this.children, super.key, this.indent = 68});

  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(indent: indent, height: 1));
      rows.add(children[i]);
    }
    return GlassCard(
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

/// A glass search field with a clear button.
class GlassSearchField extends StatefulWidget {
  const GlassSearchField({
    required this.onChanged,
    super.key,
    this.hint = 'Search',
    this.initial = '',
    this.autofocus = false,
  });

  final ValueChanged<String> onChanged;
  final String hint;
  final String initial;
  final bool autofocus;

  @override
  State<GlassSearchField> createState() => _GlassSearchFieldState();
}

class _GlassSearchFieldState extends State<GlassSearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      autofocus: widget.autofocus,
      textInputAction: TextInputAction.search,
      onChanged: (value) {
        setState(() {});
        widget.onChanged(value);
      },
      decoration: InputDecoration(
        hintText: widget.hint,
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded, size: 21),
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(99),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(99),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(99),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.onSurface,
            width: 1.2,
          ),
        ),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.cancel_rounded, size: 19),
                onPressed: () {
                  _controller.clear();
                  setState(() {});
                  widget.onChanged('');
                },
              ),
      ),
    );
  }
}

/// One option of a [FilterChipBar] or [SortButton].
class Choice<T> {
  const Choice(this.value, this.label, {this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// A horizontally scrolling row of single-select pills.
class FilterChipBar<T> extends StatelessWidget {
  const FilterChipBar({
    required this.choices,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<Choice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final onInk = Theme.of(context).colorScheme.onPrimary;
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: choices.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final choice = choices[index];
          final isSelected = choice.value == selected;
          return ChoiceChip(
            label: Text(
              choice.label,
              style: TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
                color: isSelected
                    ? onInk
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
            avatar: choice.icon == null
                ? null
                : Icon(choice.icon, size: 16, color: isSelected ? onInk : null),
            selected: isSelected,
            onSelected: (_) {
              HapticFeedback.selectionClick();
              onSelected(choice.value);
            },
          );
        },
      ),
    );
  }
}

/// A glass button that opens a menu of sort orders, ticking the current one.
class SortButton<T> extends StatelessWidget {
  const SortButton({
    required this.choices,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<Choice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PopupMenuButton<T>(
      tooltip: 'Sort',
      initialValue: selected,
      onSelected: (value) {
        HapticFeedback.selectionClick();
        onSelected(value);
      },
      position: PopupMenuPosition.under,
      itemBuilder: (context) => [
        for (final choice in choices)
          PopupMenuItem<T>(
            value: choice.value,
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: choice.value == selected
                      ? const Icon(Icons.check_rounded, size: 18)
                      : null,
                ),
                Text(choice.label),
              ],
            ),
          ),
      ],
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.85),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: const Icon(Icons.swap_vert_rounded, size: 21),
      ),
    );
  }
}

/// Search, sort and filter controls stacked above a list.
class ListToolbar<F, S> extends StatelessWidget {
  const ListToolbar({
    required this.onSearch,
    super.key,
    this.hint = 'Search',
    this.filters,
    this.filter,
    this.onFilter,
    this.sorts,
    this.sort,
    this.onSort,
  });

  final ValueChanged<String> onSearch;
  final String hint;
  final List<Choice<F>>? filters;
  final F? filter;
  final ValueChanged<F>? onFilter;
  final List<Choice<S>>? sorts;
  final S? sort;
  final ValueChanged<S>? onSort;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: GlassSearchField(onChanged: onSearch, hint: hint),
            ),
            if (sorts != null) ...[
              const SizedBox(width: 10),
              SortButton<S>(
                choices: sorts!,
                selected: sort as S,
                onSelected: onSort!,
              ),
            ],
          ],
        ),
        if (filters != null) ...[
          const SizedBox(height: 12),
          FilterChipBar<F>(
            choices: filters!,
            selected: filter as F,
            onSelected: onFilter!,
          ),
        ],
        const SizedBox(height: 14),
      ],
    );
  }
}

/// Swipe left to delete, with confirmation. The row stays if declined.
class SwipeToDelete extends StatelessWidget {
  const SwipeToDelete({
    required this.child,
    required this.itemKey,
    required this.onDelete,
    required this.confirmTitle,
    super.key,
    this.confirmMessage = 'This cannot be undone.',
  });

  final Widget child;
  final Object itemKey;
  final Future<void> Function() onDelete;
  final String confirmTitle;
  final String confirmMessage;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(itemKey),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) =>
          confirmAction(context, title: confirmTitle, message: confirmMessage),
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: LifeOSColors.coral,
          borderRadius: BorderRadius.circular(22),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      child: child,
    );
  }
}

/// Owns text controllers for exactly as long as a dialog is on screen, so
/// they are never disposed while the closing animation still uses them.
/// Dialogs return their values through `Navigator.pop`.
class ControllerScope extends StatefulWidget {
  const ControllerScope({
    required this.initialTexts,
    required this.builder,
    super.key,
  });

  final List<String> initialTexts;
  final Widget Function(
    BuildContext context,
    List<TextEditingController> controllers,
  )
  builder;

  @override
  State<ControllerScope> createState() => _ControllerScopeState();
}

class _ControllerScopeState extends State<ControllerScope> {
  late final List<TextEditingController> _controllers = [
    for (final text in widget.initialTexts) TextEditingController(text: text),
  ];

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controllers);
}

/// A chip label whose ink follows the selection, for use in any chip.
Widget chipLabel(BuildContext context, String text, bool selected) {
  final scheme = Theme.of(context).colorScheme;
  return Text(
    text,
    style: TextStyle(
      fontFamily: AppTheme.fontFamily,
      fontWeight: FontWeight.w600,
      fontSize: 13.5,
      color: selected ? scheme.onPrimary : scheme.onSurface,
    ),
  );
}
