import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTextThemeData,
        CupertinoTheme,
        CupertinoThemeData;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart' show Barcode, BarcodeFormat;

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/alarms/alarm_challenge.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';
import 'package:lifeos/features/alarms/alarm_ring_screen.dart';
import 'package:lifeos/features/forms/quick_forms.dart';

class AlarmsScreen extends StatelessWidget {
  const AlarmsScreen({required this.appState, super.key});

  final AppState appState;

  DeviceReminders? get _device {
    final device = appState.deviceReminders;
    return device is DeviceReminders ? device : null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final now = DateTime.now();
        final alarms = appState.docs(Collections.alarms).map(Alarm.new).toList()
          ..sort(
            (a, b) =>
                (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute),
          );
        Alarm? next;
        DateTime? nextAt;
        for (final alarm in alarms) {
          final at = alarm.nextRing(now);
          if (at != null && (nextAt == null || at.isBefore(nextAt))) {
            next = alarm;
            nextAt = at;
          }
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Alarms')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => pushPage(
              context,
              AlarmForm(appState: appState, device: _device),
            ),
            icon: const Icon(Icons.add_alarm_rounded),
            label: const Text('New alarm'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
            children: [
              GlassCard(
                color: Theme.of(context).colorScheme.primary,
                radius: 28,
                padding: const EdgeInsets.all(22),
                child: Builder(
                  builder: (context) {
                    final t = Theme.of(context);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NEXT ALARM',
                          style: t.textTheme.labelSmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                            letterSpacing: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          next?.timeLabel ?? '--:--',
                          style: t.textTheme.displayMedium?.copyWith(
                            fontWeight: FontWeight.w300,
                            letterSpacing: -2,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          next == null
                              ? 'No alarm is on'
                              : [
                                  if (next.label.isNotEmpty) next.label,
                                  describeCountdown(nextAt!, now) ?? '',
                                ].join(' · '),
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (_device != null &&
                  _device!.status != null &&
                  !_device!.supported)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'This device cannot schedule alarms.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SectionHeader('Your alarms'),
              if (alarms.isEmpty)
                EmptyCard(
                  icon: Icons.alarm_rounded,
                  title: 'Wake up on time',
                  message: 'Alarms ring with your alarm sound, even when the phone is locked or idle.',
                  actionLabel: 'Set an alarm',
                  onAction: () => pushPage(
                    context,
                    AlarmForm(appState: appState, device: _device),
                  ),
                )
              else
                for (final alarm in alarms) ...[
                  SwipeToDelete(
                    itemKey: alarm.id,
                    confirmTitle: 'Delete this alarm?',
                    onDelete: () async {
                      await appState.deleteDoc(alarm.id);
                      await _device?.syncAlarms();
                    },
                    child: _AlarmTile(
                      alarm: alarm,
                      now: now,
                      onTap: () => pushPage(
                        context,
                        AlarmForm(
                          appState: appState,
                          device: _device,
                          alarm: alarm,
                        ),
                      ),
                      onToggle: (value) async {
                        if (value && _device != null) {
                          final ok = await _device!.requestAlarmPermissions();
                          if (!ok && context.mounted) {
                            showSnack(
                              context,
                              'Allow notifications for LifeOS so alarms can ring.',
                            );
                          }
                        }
                        await appState.putDoc(
                          Collections.alarms,
                          alarm.withEnabled(value),
                          id: alarm.id,
                        );
                        await _device?.syncAlarms();
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _AlarmTile extends StatelessWidget {
  const _AlarmTile({
    required this.alarm,
    required this.now,
    required this.onTap,
    required this.onToggle,
  });

  final Alarm alarm;
  final DateTime now;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final active = alarm.isActive(now);
    final faded = t.colorScheme.onSurface.withValues(alpha: 0.38);
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alarm.timeLabel,
                  style: t.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w300,
                    fontSize: 44,
                    letterSpacing: -1.5,
                    color: active ? null : faded,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  [
                    if (alarm.label.isNotEmpty) alarm.label,
                    alarm.repeatLabel,
                  ].join(' · '),
                  style: t.textTheme.bodySmall?.copyWith(
                    color: active ? t.colorScheme.onSurfaceVariant : faded,
                  ),
                ),
                if (alarm.effectiveChallenge != AlarmChallenge.none) ...[
                  const SizedBox(height: 8),
                  Opacity(
                    opacity: active ? 1 : 0.45,
                    child: StatusPill(
                      alarm.challengeLabel,
                      icon: alarm.effectiveChallenge == AlarmChallenge.math
                          ? Icons.calculate_outlined
                          : Icons.qr_code_scanner_rounded,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Switch(value: active, onChanged: onToggle),
        ],
      ),
    );
  }
}

class AlarmForm extends StatefulWidget {
  const AlarmForm({
    required this.appState,
    required this.device,
    super.key,
    this.alarm,
  });

  final AppState appState;
  final DeviceReminders? device;
  final Alarm? alarm;

  @override
  State<AlarmForm> createState() => _AlarmFormState();
}

class _AlarmFormState extends State<AlarmForm> {
  late DateTime _time = DateTime(
    2000,
    1,
    1,
    widget.alarm?.hour ?? 7,
    widget.alarm?.minute ?? 0,
  );
  late final TextEditingController _label = TextEditingController(
    text: widget.alarm?.label ?? '',
  );
  late final Set<int> _days = {...?widget.alarm?.weekdays};
  late bool _vibrate = widget.alarm?.vibrate ?? true;
  late AlarmChallenge _challenge =
      widget.alarm?.challenge ?? AlarmChallenge.none;
  late MathDifficulty _difficulty =
      widget.alarm?.mathDifficulty ?? MathDifficulty.medium;
  late int _count = widget.alarm?.mathCount ?? 3;
  late final Set<MathOp> _ops = {...?widget.alarm?.mathOps};
  late String _scanCode = widget.alarm?.scanCode ?? '';
  late String _scanFormat = widget.alarm?.scanFormat ?? '';
  late final TextEditingController _place = TextEditingController(
    text: widget.alarm?.scanPlace ?? '',
  );
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (_ops.isEmpty) _ops.addAll(MathOp.values);
  }

  @override
  void dispose() {
    _label.dispose();
    _place.dispose();
    super.dispose();
  }

  Map<String, Object?> _data() => Alarm.toData(
    hour: _time.hour,
    minute: _time.minute,
    label: _label.text,
    weekdays: _days.toList(),
    vibrate: _vibrate,
    challenge: _challenge,
    mathDifficulty: _difficulty,
    mathCount: _count,
    mathOps: [
      for (final op in MathOp.values)
        if (_ops.contains(op)) op,
    ],
    scanCode: _scanCode,
    scanFormat: _scanFormat,
    scanPlace: _place.text,
  );

  Future<void> _registerCode() async {
    final code = await Navigator.of(context).push<Barcode>(
      MaterialPageRoute(builder: (_) => const RegisterCodeScreen()),
    );
    if (code == null || !mounted) return;
    setState(() {
      _scanCode = code.rawValue ?? '';
      _scanFormat = describeBarcodeFormat(code.format);
    });
    showSnack(context, '$_scanFormat registered');
  }

  void _tryIt() {
    if (_challenge == AlarmChallenge.scan && _scanCode.isEmpty) {
      showSnack(context, 'Register a code first.');
      return;
    }
    final now = DateTime.now();
    Navigator.of(context).push(
      AlarmRingScreen.route(
        alarm: Alarm(
          LifeDoc(
            id: 'preview',
            collection: Collections.alarms,
            data: _data(),
            createdAt: now,
            updatedAt: now,
          ),
        ),
        onStopped: () async {
          if (mounted) showSnack(context, 'Done. That is how it will stop.');
        },
        preview: true,
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final device = widget.device;
    if (device != null) {
      final ok = await device.requestAlarmPermissions();
      if (!ok && mounted) {
        showSnack(
          context,
          'Saved. Allow notifications for LifeOS so the alarm can ring.',
        );
      }
    }
    if (!mounted) return;
    final saved = await runGuarded(context, () async {
      await widget.appState.putDoc(
        Collections.alarms,
        _data(),
        id: widget.alarm?.id,
      );
      await device?.syncAlarms();
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) {
      final next = nextAlarmTime(
        _time.hour,
        _time.minute,
        DateTime.now(),
        _days.toList(),
      );
      showSnack(
        context,
        describeCountdown(next, DateTime.now()) ?? 'Alarm saved',
      );
      Navigator.pop(context);
    }
  }

  Widget _mathOptions(ThemeData t) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Difficulty', style: t.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final level in MathDifficulty.values)
                ChoiceChip(
                  label: chipLabel(context, level.label, _difficulty == level),
                  selected: _difficulty == level,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _difficulty = level),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'For example ${_difficulty.example}',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text('Questions', style: t.textTheme.labelLarge)),
              GlassIconButton(
                icon: Icons.remove_rounded,
                tooltip: 'Fewer questions',
                onPressed: _count > 1 ? () => setState(() => _count--) : null,
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '$_count',
                  key: const ValueKey('question-count'),
                  textAlign: TextAlign.center,
                  style: t.textTheme.titleLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              GlassIconButton(
                icon: Icons.add_rounded,
                tooltip: 'More questions',
                onPressed: _count < 10 ? () => setState(() => _count++) : null,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Operations', style: t.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final op in MathOp.values)
                FilterChip(
                  label: chipLabel(
                    context,
                    '${op.symbol}  ${switch (op) {
                      MathOp.add => 'Add',
                      MathOp.subtract => 'Subtract',
                      MathOp.multiply => 'Multiply',
                      MathOp.divide => 'Divide',
                    }}',
                    _ops.contains(op),
                  ),
                  selected: _ops.contains(op),
                  showCheckmark: false,
                  onSelected: (on) => setState(() {
                    // At least one operation stays on.
                    if (on) {
                      _ops.add(op);
                    } else if (_ops.length > 1) {
                      _ops.remove(op);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'A wrong answer brings a new question. The alarm keeps ringing '
            'until every question is solved.',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _scanOptions(ThemeData t) {
    final registered = _scanCode.isNotEmpty;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(
                registered
                    ? Icons.qr_code_2_rounded
                    : Icons.qr_code_scanner_rounded,
                color: registered ? LifeOSColors.mint : t.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      registered ? '$_scanFormat registered' : 'No code yet',
                      style: t.textTheme.titleSmall,
                    ),
                    Text(
                      registered
                          ? 'Ends in ${_tail(_scanCode)}'
                          : 'Scan a QR code or barcode to use',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _registerCode,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(
              registered ? 'Register a different code' : 'Register code',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _place,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Where it is kept',
              hintText: 'Bathroom',
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Keep it away from your bed, such as the bathroom or kitchen. '
            'The alarm keeps ringing until you walk there and scan it.',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  static String _tail(String code) =>
      code.length <= 4 ? code : '…${code.substring(code.length - 4)}';

  @override
  Widget build(BuildContext context) {
    const names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final t = Theme.of(context);
    return FormScaffold(
      title: widget.alarm == null ? 'New alarm' : 'Edit alarm',
      saveLabel: 'Save alarm',
      saving: _saving,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(
              height: 200,
              child: CupertinoTheme(
                data: CupertinoThemeData(
                  brightness: t.brightness,
                  textTheme: CupertinoTextThemeData(
                    dateTimePickerTextStyle: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 24,
                      fontWeight: FontWeight.w500,
                      color: t.colorScheme.onSurface,
                    ),
                  ),
                ),
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  use24hFormat: true,
                  initialDateTime: _time,
                  onDateTimeChanged: (value) {
                    HapticFeedback.selectionClick();
                    _time = value;
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Label',
              hintText: 'Wake up',
              prefixIcon: Icon(Icons.label_outline_rounded),
            ),
          ),
          const SizedBox(height: 18),
          Text('Repeat', style: t.textTheme.titleSmall),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var day = 1; day <= 7; day++)
                Pressable(
                  onTap: () => setState(
                    () => _days.contains(day)
                        ? _days.remove(day)
                        : _days.add(day),
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _days.contains(day)
                          ? t.colorScheme.primary
                          : t.colorScheme.onSurface.withValues(alpha: 0.06),
                    ),
                    child: Text(
                      names[day - 1],
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _days.contains(day)
                            ? t.colorScheme.onPrimary
                            : t.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(describeRepeat(_days.toList()), style: t.textTheme.bodySmall),
          const SizedBox(height: 14),
          GlassCard(
            child: SwitchListTile(
              title: const Text('Vibrate'),
              secondary: const Icon(Icons.vibration_rounded),
              value: _vibrate,
              onChanged: (v) => setState(() => _vibrate = v),
            ),
          ),
          const SizedBox(height: 22),
          Text('To stop the alarm', style: t.textTheme.titleSmall),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final option in AlarmChallenge.values) ...[
                if (option != AlarmChallenge.values.first)
                  const SizedBox(width: 10),
                Expanded(
                  child: _ChallengeTile(
                    challenge: option,
                    selected: _challenge == option,
                    onTap: () => setState(() => _challenge = option),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: switch (_challenge) {
              AlarmChallenge.none => const SizedBox(width: double.infinity),
              AlarmChallenge.math => _mathOptions(t),
              AlarmChallenge.scan => _scanOptions(t),
            },
          ),
          if (_challenge != AlarmChallenge.none) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _tryIt,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Try it now'),
            ),
          ],
          if (widget.alarm != null) ...[
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: () async {
                if (await confirmAction(
                  context,
                  title: 'Delete this alarm?',
                  message: 'It will no longer ring.',
                )) {
                  await widget.appState.deleteDoc(widget.alarm!.id);
                  await widget.device?.syncAlarms();
                  if (context.mounted) Navigator.pop(context);
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete alarm'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChallengeTile extends StatelessWidget {
  const _ChallengeTile({
    required this.challenge,
    required this.selected,
    required this.onTap,
  });

  final AlarmChallenge challenge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final fg = selected ? t.colorScheme.onPrimary : t.colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: selected
                ? t.colorScheme.primary
                : t.colorScheme.onSurface.withValues(alpha: 0.06),
          ),
          child: Column(
            children: [
              Icon(switch (challenge) {
                AlarmChallenge.none => Icons.touch_app_outlined,
                AlarmChallenge.math => Icons.calculate_outlined,
                AlarmChallenge.scan => Icons.qr_code_scanner_rounded,
              }, color: fg),
              const SizedBox(height: 6),
              FittedBox(
                child: Text(
                  challenge.label,
                  style: TextStyle(fontWeight: FontWeight.w600, color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A readable name for a scanned code's format.
String describeBarcodeFormat(BarcodeFormat format) => switch (format) {
  BarcodeFormat.qrCode => 'QR code',
  BarcodeFormat.dataMatrix => 'Data Matrix code',
  BarcodeFormat.aztec => 'Aztec code',
  BarcodeFormat.pdf417 => 'PDF417 code',
  BarcodeFormat.unknown || BarcodeFormat.all => 'Code',
  _ => 'Barcode',
};
