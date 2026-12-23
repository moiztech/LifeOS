import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:lifeos/features/demo/demo_data.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/app/auth_controller.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/alarms/alarms_screen.dart';
import 'package:lifeos/features/auth/auth_screens.dart';
import 'package:lifeos/features/calendar/calendar_screens.dart';
import 'package:lifeos/features/finance/finance_logic.dart';
import 'package:lifeos/features/settings/export_logic.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({required this.appState, required this.auth, super.key});

  final AppState appState;
  final AuthController auth;

  /// Writes to the app's temporary folder and opens the share sheet. The file
  /// is deleted afterwards so no unencrypted copy lingers (spec 18.3).
  Future<void> _share(
    BuildContext context,
    String name,
    String content,
    String mime,
  ) async {
    await runGuarded(context, () async {
      final bytes = Uint8List.fromList(utf8.encode(content));
      if (kIsWeb) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, name: name, mimeType: mime)],
            fileNameOverrides: [name],
          ),
        );
        return;
      }
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, name));
      await file.writeAsBytes(bytes, flush: true);
      try {
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: mime)],
            subject: name,
          ),
        );
        if (context.mounted && result.status == ShareResultStatus.dismissed) {
          showSnack(context, 'Export cancelled. Nothing was saved.');
        }
      } finally {
        if (await file.exists()) await file.delete();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final stamp = DateFormat('yyyyMMdd-HHmm').format(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: Listenable.merge([appState, auth]),
        builder: (context, _) => LifeOSPage(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
          children: [
            GlassCard(
              radius: 26,
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const LifeOSMark(size: 56),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LifeOS',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Version 1.0 · private by design',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader('Account'),
            GlassCard(
              child: ListTile(
                minTileHeight: 68,
                leading: Monogram(
                  auth.user?.displayName ?? auth.user?.email ?? 'Life OS',
                  size: 42,
                  round: true,
                ),
                title: Text(auth.user?.displayName ?? 'Account'),
                subtitle: Text(
                  auth.user?.email ?? 'Using LifeOS on this device',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => pushPage(context, AccountScreen(auth: auth)),
              ),
            ),
            const SectionHeader('Appearance'),
            Row(
              children: [
                for (final (i, mode) in const [
                  ('system', 'Automatic', Icons.brightness_auto_rounded),
                  ('light', 'Day', Icons.light_mode_outlined),
                  ('dark', 'Night', Icons.dark_mode_outlined),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _ThemeTile(
                      label: mode.$2,
                      icon: mode.$3,
                      preview: mode.$1,
                      selected: appState.themeMode == mode.$1,
                      onTap: () => appState.setThemeMode(mode.$1),
                    ),
                  ),
                ],
              ],
            ),
            const SectionHeader('Notifications'),
            Builder(
              builder: (context) {
                final reminders = appState.deviceReminders;
                if (reminders is! DeviceReminders || !reminders.supported) {
                  return const SizedBox.shrink();
                }
                return ListenableBuilder(
                  listenable: reminders,
                  builder: (context, _) => GlassCard(
                    child: SwitchListTile(
                      secondary: const Icon(
                        Icons.notifications_active_outlined,
                      ),
                      title: const Text('Device reminders'),
                      subtitle: Text(
                        reminders.status ??
                            'Renewals (7 and 3 days before, and on the day), '
                                'deadlines, birthdays and repayments at 9:00.',
                      ),
                      value: reminders.enabled,
                      onChanged: (value) => reminders.setEnabled(value),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            GroupedCard(
              indent: 56,
              children: [
                ListTile(
                  leading: const Icon(Icons.alarm_rounded),
                  title: const Text('Alarms'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      pushPage(context, AlarmsScreen(appState: appState)),
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_none_rounded),
                  title: const Text('Reminder center'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => pushPage(
                    context,
                    ReminderCenterScreen(appState: appState),
                  ),
                ),
              ],
            ),
            const SectionHeader('Money'),
            GlassCard(
              child: ListTile(
                leading: const Icon(Icons.currency_exchange_rounded),
                title: const Text('Default currency'),
                subtitle: const Text(
                  'Used for new records and reports. Existing amounts are never converted.',
                ),
                trailing: DropdownButton<String>(
                  value: appState.defaultCurrency,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final c in supportedCurrencies)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => appState.setDefaultCurrency(v!),
                ),
              ),
            ),
            const SectionHeader('Your data'),
            GlassCard(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.data_object_rounded),
                    title: const Text('Export everything (JSON)'),
                    subtitle: const Text(
                      'All modules, with a manifest and schema version',
                    ),
                    onTap: () => _share(
                      context,
                      'lifeos-export-$stamp.json',
                      encodeFullExport(appState),
                      'application/json',
                    ),
                  ),
                  const Divider(indent: 56),
                  ListTile(
                    leading: const Icon(Icons.table_chart_outlined),
                    title: const Text('Transactions (CSV)'),
                    subtitle: const Text('Opens in any spreadsheet'),
                    onTap: () => _share(
                      context,
                      'lifeos-transactions-$stamp.csv',
                      transactionsCsv(appState),
                      'text/csv',
                    ),
                  ),
                  const Divider(indent: 56),
                  DemoDataTile(appState: appState),
                  const Divider(indent: 56),
                  ListTile(
                    leading: const Icon(Icons.fact_check_outlined),
                    title: const Text('Attendance (CSV)'),
                    onTap: () => _share(
                      context,
                      'lifeos-attendance-$stamp.csv',
                      attendanceCsv(appState),
                      'text/csv',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Exported files leave LifeOS and are no longer protected by the '
              'app. Store them somewhere you trust.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SectionHeader('Privacy'),
            const GlassCard(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Your records are stored on this device. Signing in does not '
                  'upload them, and LifeOS collects no behavioural analytics. '
                  'Permissions are requested only when a feature needs them.',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.label,
    required this.icon,
    required this.preview,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String preview;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget swatch(Color bg, Color fg) => Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
      ),
      padding: const EdgeInsets.all(7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 6,
            width: 26,
            decoration: BoxDecoration(
              color: fg,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 14,
            decoration: BoxDecoration(
              color: fg.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ],
      ),
    );
    final light = swatch(const Color(0xFFF7F7FA), const Color(0xFF0B0B0D));
    final dark = swatch(const Color(0xFF111113), const Color(0xFFF5F5F7));
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? t.colorScheme.onSurface : Colors.transparent,
            width: 2,
          ),
        ),
        child: GlassCard(
          radius: 22,
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: switch (preview) {
                  'light' => light,
                  'dark' => dark,
                  _ => Row(
                    children: [
                      Expanded(child: light),
                      const SizedBox(width: 4),
                      Expanded(child: dark),
                    ],
                  ),
                },
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15),
                    const SizedBox(width: 4),
                    Text(label, style: t.textTheme.labelMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
