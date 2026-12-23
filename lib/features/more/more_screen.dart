import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';
import 'package:lifeos/features/alarms/alarms_screen.dart';
import 'package:lifeos/features/auth/auth_screens.dart';
import 'package:lifeos/features/calendar/agenda.dart';
import 'package:lifeos/features/calendar/calendar_screens.dart';
import 'package:lifeos/features/education/education_screens.dart';
import 'package:lifeos/features/finance/finance_screens.dart';
import 'package:lifeos/features/finance/reports_screen.dart';
import 'package:lifeos/features/focus/focus_screen.dart';
import 'package:lifeos/features/habits/habits_screens.dart';
import 'package:lifeos/features/more/record_lists.dart';
import 'package:lifeos/features/notes/notes_screens.dart';
import 'package:lifeos/features/search/search_screen.dart';
import 'package:lifeos/features/settings/settings_screen.dart';
import 'package:lifeos/features/vault/vault_screen.dart';

class _Module {
  const _Module(this.name, this.icon, this.caption, this.builder);

  final String name;
  final IconData icon;
  final String caption;
  final Widget Function() builder;
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({required this.appState, required this.auth, super.key});

  final AppState appState;
  final AuthController auth;

  String _count(int n, String one, [String? many]) =>
      n == 0 ? 'None yet' : '$n ${n == 1 ? one : (many ?? '${one}s')}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appState, auth]),
      builder: (context, _) {
        final now = DateTime.now();
        final activeSubs = appState.subscriptions.where((s) => s.isActive);
        final alarms = appState.docs(Collections.alarms).map(Alarm.new);
        final nextAlarm = alarms
            .map((a) => (a, a.nextRing(now)))
            .where((p) => p.$2 != null)
            .fold<(Alarm, DateTime?)?>(
              null,
              (best, p) => best == null || p.$2!.isBefore(best.$2!) ? p : best,
            );
        final attention = attentionItems(appState, now).length;

        final sections = <String, List<_Module>>{
          'Money': [
            _Module(
              'Subscriptions',
              Icons.autorenew_rounded,
              _count(activeSubs.length, 'active', 'active'),
              () => SubscriptionsListScreen(appState: appState),
            ),
            _Module(
              'Budgets',
              Icons.donut_large_rounded,
              _count(appState.docs(Collections.budgets).length, 'budget'),
              () => BudgetsScreen(appState: appState),
            ),
            _Module(
              'Lent & owed',
              Icons.handshake_outlined,
              _count(appState.docs(Collections.debts).length, 'record'),
              () => DebtsScreen(appState: appState),
            ),
            _Module(
              'Reports',
              Icons.insights_rounded,
              'Spending insights',
              () => ReportsScreen(appState: appState),
            ),
          ],
          'Plan': [
            _Module(
              'Calendar',
              Icons.calendar_month_outlined,
              'Everything by date',
              () => CalendarScreen(appState: appState),
            ),
            _Module(
              'Reminders',
              Icons.notifications_none_rounded,
              attention == 0 ? 'All clear' : '$attention need attention',
              () => ReminderCenterScreen(appState: appState),
            ),
            _Module(
              'Alarms',
              Icons.alarm_rounded,
              nextAlarm == null ? 'None on' : 'Next ${nextAlarm.$1.timeLabel}',
              () => AlarmsScreen(appState: appState),
            ),
            _Module(
              'Goals',
              Icons.flag_outlined,
              _count(appState.goals.length, 'goal'),
              () => GoalsListScreen(appState: appState),
            ),
          ],
          'Growth': [
            _Module(
              'Habits',
              Icons.repeat_rounded,
              _count(appState.docs(Collections.habits).length, 'habit'),
              () => HabitsScreen(appState: appState),
            ),
            _Module(
              'Focus',
              Icons.timer_outlined,
              'Deep work timer',
              () => FocusScreen(appState: appState),
            ),
            _Module(
              'Notes',
              Icons.edit_note_rounded,
              _count(
                appState
                    .docs(Collections.notes)
                    .where((n) => n.date('trashedAt') == null)
                    .length,
                'note',
              ),
              () => NotesScreen(appState: appState),
            ),
            _Module(
              'Education',
              Icons.school_outlined,
              _count(appState.docs(Collections.subjects).length, 'subject'),
              () => EducationScreen(appState: appState),
            ),
          ],
          'Private': [
            _Module(
              'People',
              Icons.people_outline_rounded,
              _count(appState.people.length, 'person', 'people'),
              () => PeopleListScreen(appState: appState),
            ),
            _Module(
              'Vault',
              Icons.shield_outlined,
              _count(appState.docs(Collections.vaultItems).length, 'item'),
              () => VaultScreen(appState: appState),
            ),
          ],
        };

        final user = auth.user;
        return LifeOSPage(
          title: 'More',
          actions: [
            GlassIconButton(
              icon: Icons.search_rounded,
              tooltip: 'Search',
              onPressed: () =>
                  pushPage(context, SearchScreen(appState: appState)),
            ),
            GlassIconButton(
              icon: Icons.settings_outlined,
              tooltip: 'Settings',
              onPressed: () => pushPage(
                context,
                SettingsScreen(appState: appState, auth: auth),
              ),
            ),
          ],
          children: [
            const SizedBox(height: 14),
            GlassCard(
              key: const ValueKey('account-tile'),
              onTap: () => pushPage(context, AccountScreen(auth: auth)),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Monogram(
                    user?.displayName ?? user?.email ?? 'Life OS',
                    size: 52,
                    round: true,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Account',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user == null
                              ? 'Private on this device'
                              : user.email ?? user.displayName ?? 'Signed in',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    user == null
                        ? 'On device'
                        : user.emailVerified
                        ? 'Signed in'
                        : 'Verify email',
                    color: user != null && !user.emailVerified
                        ? LifeOSColors.amber
                        : null,
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            for (final MapEntry(key: title, value: modules)
                in sections.entries) ...[
              SectionHeader(title),
              GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisExtent: 112,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: modules.length,
                itemBuilder: (context, index) {
                  final module = modules[index];
                  return Pressable(
                    onTap: () => pushPage(context, module.builder()),
                    child: GlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconTile(module.icon, size: 38),
                              const Spacer(),
                              Icon(
                                Icons.arrow_outward_rounded,
                                size: 16,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            module.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            module.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}
