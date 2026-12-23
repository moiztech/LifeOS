import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/core/widgets/glass.dart';
import 'package:lifeos/features/finance/finance_screen.dart';
import 'package:lifeos/features/forms/quick_forms.dart';
import 'package:lifeos/features/home/home_screen.dart';
import 'package:lifeos/features/more/more_screen.dart';
import 'package:lifeos/features/tasks/tasks_screen.dart';

class LifeOSShell extends StatefulWidget {
  const LifeOSShell({required this.appState, required this.auth, super.key});

  final AppState appState;
  final AuthController auth;

  @override
  State<LifeOSShell> createState() => _LifeOSShellState();
}

class _LifeOSShellState extends State<LifeOSShell> {
  int _index = 0;

  late final List<Widget> _pages = [
    HomeScreen(
      appState: widget.appState,
      auth: widget.auth,
      openFinance: () => _go(1),
      openTasks: () => _go(3),
      openMore: () => _go(4),
    ),
    FinanceScreen(appState: widget.appState),
    const SizedBox.shrink(),
    TasksScreen(appState: widget.appState),
    MoreScreen(appState: widget.appState, auth: widget.auth),
  ];

  void _go(int index) => setState(() => _index = index);

  Future<void> _selectDestination(int value) async {
    if (value == 2) {
      HapticFeedback.mediumImpact();
      await showQuickAddSheet(context, widget.appState);
      return;
    }
    if (value != _index) HapticFeedback.selectionClick();
    setState(() => _index = value);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            ),
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(index: _index, children: _pages),
        bottomNavigationBar: GlassTabBar(
          selectedIndex: _index,
          onSelected: _selectDestination,
        ),
      ),
    );
  }
}

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// A floating tab bar of frosted glass with a raised centre action.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _tabs = [
    _Tab('Home', Icons.home_outlined, Icons.home_rounded),
    _Tab(
      'Finance',
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet_rounded,
    ),
    _Tab('Add', Icons.add_rounded, Icons.add_rounded),
    _Tab(
      'Tasks',
      Icons.check_circle_outline_rounded,
      Icons.check_circle_rounded,
    ),
    _Tab('More', Icons.grid_view_outlined, Icons.grid_view_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: GlassBar(
              radius: 34,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                children: [
                  for (var i = 0; i < _tabs.length; i++)
                    Expanded(
                      child: i == 2
                          ? _AddButton(onTap: () => onSelected(2))
                          : _TabItem(
                              tab: _tabs[i],
                              selected: selectedIndex == i,
                              ink: ink,
                              muted: muted,
                              onTap: () => onSelected(i),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.tab,
    required this.selected,
    required this.ink,
    required this.muted,
    required this.onTap,
  });

  final _Tab tab;
  final bool selected;
  final Color ink;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        haptic: false,
        scale: 0.92,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: selected
                ? (dark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.055))
                : Colors.transparent,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  selected ? tab.selectedIcon : tab.icon,
                  key: ValueKey(selected),
                  size: 23,
                  color: selected ? ink : muted,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                tab.label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: -0.1,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? ink : muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: 'Add',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        haptic: false,
        scale: 0.9,
        child: SizedBox(
          height: 56,
          child: Center(
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [Color(0xFFFFFFFF), Color(0xFFC9C9CF)]
                      : const [Color(0xFF3A3A40), Color(0xFF050507)],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: dark ? 0.6 : 0.18),
                ),
                boxShadow: [
                  BoxShadow(
                    color: (dark ? Colors.white : Colors.black).withValues(
                      alpha: dark ? 0.18 : 0.28,
                    ),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(Icons.add_rounded, color: scheme.onPrimary, size: 28),
            ),
          ),
        ),
      ),
    );
  }
}
