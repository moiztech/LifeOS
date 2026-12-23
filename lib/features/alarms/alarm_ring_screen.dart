import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/notifications/device_reminders.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/alarms/alarm_challenge.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';

/// Watches for ringing alarms and opens the ring screen above everything,
/// including sign-in, as soon as one starts.
class AlarmRingHost extends StatefulWidget {
  const AlarmRingHost({
    required this.appState,
    required this.device,
    required this.navigatorKey,
    required this.child,
    super.key,
  });

  final AppState appState;
  final DeviceReminders device;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<AlarmRingHost> createState() => _AlarmRingHostState();
}

class _AlarmRingHostState extends State<AlarmRingHost> {
  late final AppLifecycleListener _lifecycle;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    widget.device.ringing.addListener(_onRing);
    _lifecycle = AppLifecycleListener(
      onResume: () => widget.device.checkActiveAlarms(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRing());
  }

  @override
  void dispose() {
    widget.device.ringing.removeListener(_onRing);
    _lifecycle.dispose();
    super.dispose();
  }

  void _onRing() {
    final ring = widget.device.ringing.value;
    if (ring == null || _showing || !mounted) return;
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onRing());
      return;
    }
    LifeDoc? doc;
    for (final candidate in widget.appState.docs(Collections.alarms)) {
      if (candidate.id == ring.alarmId) doc = candidate;
    }
    _showing = true;
    navigator
        .push(
          AlarmRingScreen.route(
            alarm: doc == null ? null : Alarm(doc),
            onStopped: widget.device.finishRing,
          ),
        )
        .whenComplete(() {
          _showing = false;
          // A stopped ring is cleared; anything still set rang meanwhile.
          if (widget.device.ringing.value != null) _onRing();
        });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The full-screen alarm: the time, the label and, for challenge alarms, the
/// maths or scan task that has to be completed before the sound stops.
class AlarmRingScreen extends StatefulWidget {
  const AlarmRingScreen({
    required this.alarm,
    required this.onStopped,
    super.key,
    this.preview = false,
    this.random,
  });

  /// Null when the alarm was deleted after it was scheduled.
  final Alarm? alarm;
  final Future<void> Function() onStopped;

  /// A trial run from the alarm form: it can be closed at any time.
  final bool preview;
  final Random? random;

  static Route<void> route({
    required Alarm? alarm,
    required Future<void> Function() onStopped,
    bool preview = false,
  }) => PageRouteBuilder<void>(
    opaque: true,
    fullscreenDialog: true,
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) =>
        AlarmRingScreen(alarm: alarm, onStopped: onStopped, preview: preview),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );

  @override
  State<AlarmRingScreen> createState() => _AlarmRingScreenState();
}

class _AlarmRingScreenState extends State<AlarmRingScreen> {
  late final Timer _clock;
  DateTime _now = DateTime.now();
  late AlarmChallenge _challenge =
      widget.alarm?.effectiveChallenge ?? AlarmChallenge.none;

  /// Set when the camera cannot be used: maths at its hardest instead.
  bool _scanFallback = false;
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  Future<void> _stop() async {
    if (_stopping) return;
    _stopping = true;
    unawaited(HapticFeedback.heavyImpact());
    await widget.onStopped();
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  void _useFallback() => setState(() {
    _scanFallback = true;
    _challenge = AlarmChallenge.math;
  });

  @override
  Widget build(BuildContext context) {
    final alarm = widget.alarm;
    final time =
        '${_now.hour.toString().padLeft(2, '0')}:'
        '${_now.minute.toString().padLeft(2, '0')}';
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final dayName = days[_now.weekday - 1];
    return Theme(
      data: AppTheme.dark(),
      child: Builder(
        builder: (context) {
          final t = Theme.of(context);
          return PopScope(
            canPop: widget.preview,
            child: Scaffold(
              backgroundColor: Colors.black,
              body: Stack(
                children: [
                  const Positioned.fill(child: _RingGlow()),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              if (widget.preview)
                                StatusPill(
                                  'Trial run',
                                  color: t.colorScheme.onSurfaceVariant,
                                  icon: Icons.science_outlined,
                                ),
                              const Spacer(),
                              if (widget.preview)
                                IconButton(
                                  tooltip: 'Close',
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const Icon(Icons.close_rounded),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Icon(Icons.alarm_rounded, size: 28),
                          const SizedBox(height: 6),
                          FittedBox(
                            child: Text(
                              time,
                              style: t.textTheme.displayLarge?.copyWith(
                                fontSize: 84,
                                fontWeight: FontWeight.w200,
                                letterSpacing: -3,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          Text(
                            '$dayName, ${_now.day} ${months[_now.month - 1]}',
                            style: t.textTheme.bodyMedium?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if ((alarm?.label ?? '').isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              alarm!.label,
                              textAlign: TextAlign.center,
                              style: t.textTheme.titleLarge,
                            ),
                          ],
                          const SizedBox(height: 18),
                          Expanded(
                            child: switch (_challenge) {
                              AlarmChallenge.none => _StopPanel(onStop: _stop),
                              AlarmChallenge.math => MathChallengePanel(
                                difficulty: _scanFallback
                                    ? MathDifficulty.extreme
                                    : alarm!.mathDifficulty,
                                count: _scanFallback
                                    ? max(5, alarm!.mathCount)
                                    : alarm!.mathCount,
                                ops: _scanFallback
                                    ? MathOp.values
                                    : alarm.mathOps,
                                random: widget.random,
                                onSolved: _stop,
                              ),
                              AlarmChallenge.scan => _ScanPanel(
                                alarm: alarm!,
                                onMatched: _stop,
                                onCameraFailed: _useFallback,
                              ),
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RingGlow extends StatefulWidget {
  const _RingGlow();

  @override
  State<_RingGlow> createState() => _RingGlowState();
}

class _RingGlowState extends State<_RingGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.62),
            radius: 0.9 + 0.15 * _pulse.value,
            colors: [
              Colors.white.withValues(alpha: 0.10 + 0.06 * _pulse.value),
              Colors.black,
            ],
          ),
        ),
      ),
    );
  }
}

class _StopPanel extends StatelessWidget {
  const _StopPanel({required this.onStop});

  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Pressable(
          onTap: onStop,
          child: Container(
            width: 168,
            height: 168,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.28),
                  blurRadius: 48,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: Text(
              'Stop',
              style: t.textTheme.headlineSmall?.copyWith(
                color: Colors.black,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 40),
      ],
    );
  }
}

/// Maths questions with a digit keypad. A wrong answer brings a new question
/// and does not count towards [count].
class MathChallengePanel extends StatefulWidget {
  const MathChallengePanel({
    required this.difficulty,
    required this.count,
    required this.ops,
    required this.onSolved,
    super.key,
    this.random,
  });

  final MathDifficulty difficulty;
  final int count;
  final List<MathOp> ops;
  final VoidCallback onSolved;
  final Random? random;

  @override
  State<MathChallengePanel> createState() => _MathChallengePanelState();
}

class _MathChallengePanelState extends State<MathChallengePanel>
    with SingleTickerProviderStateMixin {
  late final MathQuestionGenerator _generator = MathQuestionGenerator(
    difficulty: widget.difficulty,
    ops: widget.ops,
    random: widget.random,
  );
  late MathQuestion _question = _generator.next();
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  String _entry = '';
  int _solved = 0;
  String? _feedback;

  @override
  void didUpdateWidget(MathChallengePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.difficulty != widget.difficulty) {
      // The scan fallback switched in: start over with the new level.
      setState(() {
        _solved = 0;
        _entry = '';
        _question = MathQuestionGenerator(
          difficulty: widget.difficulty,
          ops: widget.ops,
          random: widget.random,
        ).next();
      });
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _type(String digit) {
    if (_entry.length >= 7) return;
    HapticFeedback.selectionClick();
    setState(() {
      _entry = _entry == '0' ? digit : _entry + digit;
      _feedback = null;
    });
  }

  void _erase() {
    if (_entry.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _entry = _entry.substring(0, _entry.length - 1));
  }

  void _submit() {
    if (_entry.isEmpty) return;
    if (int.tryParse(_entry) == _question.answer) {
      HapticFeedback.mediumImpact();
      _solved++;
      if (_solved >= widget.count) {
        setState(() => _entry = '');
        widget.onSolved();
        return;
      }
      setState(() {
        _entry = '';
        _feedback = 'Correct';
        _question = _generator.next();
      });
    } else {
      HapticFeedback.heavyImpact();
      _shake.forward(from: 0);
      setState(() {
        _entry = '';
        _feedback = 'Not quite. Try this one.';
        _question = _generator.next();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i < _solved ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: i < _solved
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.22),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Question ${min(_solved + 1, widget.count)} of ${widget.count}',
          style: t.textTheme.labelMedium?.copyWith(
            color: t.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) => Transform.translate(
            offset: Offset(
              sin(_shake.value * pi * 6) * 14 * (1 - _shake.value),
              0,
            ),
            child: child,
          ),
          child: Column(
            children: [
              FittedBox(
                child: Text(
                  '${_question.prompt} =',
                  key: const ValueKey('math-question'),
                  style: t.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                height: 64,
                width: double.infinity,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: Colors.white.withValues(alpha: 0.08),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                  ),
                ),
                child: Text(
                  _entry.isEmpty ? '?' : _entry,
                  style: t.textTheme.headlineMedium?.copyWith(
                    color: _entry.isEmpty
                        ? Colors.white.withValues(alpha: 0.3)
                        : Colors.white,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 28,
          child: Center(
            child: Text(
              _feedback ?? '',
              style: t.textTheme.bodySmall?.copyWith(
                color: _feedback == 'Correct'
                    ? LifeOSColors.mint
                    : LifeOSColors.coral,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const Spacer(),
        _Keypad(onDigit: _type, onErase: _erase, onSubmit: _submit),
      ],
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.onDigit,
    required this.onErase,
    required this.onSubmit,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onErase;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    Widget key(
      Widget child,
      VoidCallback onTap, {
      bool filled = false,
      String? label,
    }) {
      return Expanded(
        child: Padding(
          key: ValueKey('keypad-$label'),
          padding: const EdgeInsets.all(5),
          child: Semantics(
            button: true,
            label: label,
            child: Pressable(
              onTap: onTap,
              child: Container(
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: filled
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.09),
                ),
                child: child,
              ),
            ),
          ),
        ),
      );
    }

    Widget digit(String d) => key(
      Text(
        d,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
      () => onDigit(d),
      label: d,
    );

    return Column(
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(children: [for (final d in row) digit(d)]),
        Row(
          children: [
            key(
              const Icon(Icons.backspace_outlined, color: Colors.white),
              onErase,
              label: 'Erase',
            ),
            digit('0'),
            key(
              const Icon(Icons.check_rounded, color: Colors.black, size: 30),
              onSubmit,
              filled: true,
              label: 'Check answer',
            ),
          ],
        ),
      ],
    );
  }
}

class _ScanPanel extends StatefulWidget {
  const _ScanPanel({
    required this.alarm,
    required this.onMatched,
    required this.onCameraFailed,
  });

  final Alarm alarm;
  final VoidCallback onMatched;
  final VoidCallback onCameraFailed;

  @override
  State<_ScanPanel> createState() => _ScanPanelState();
}

class _ScanPanelState extends State<_ScanPanel> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
  );
  String? _message;
  bool _matched = false;
  bool _failed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_matched) return;
    for (final code in capture.barcodes) {
      final value = code.rawValue;
      if (value == null) continue;
      if (value == widget.alarm.scanCode) {
        _matched = true;
        widget.onMatched();
        return;
      }
    }
    if (_message == null) {
      HapticFeedback.heavyImpact();
      setState(() => _message = 'That is not the code you registered.');
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _message = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final place = widget.alarm.scanPlace;
    return Column(
      children: [
        Text(
          place.isEmpty
              ? 'Go to your registered code and scan it'
              : 'Go to the ${place.toLowerCase()} and scan your code',
          textAlign: TextAlign.center,
          style: t.textTheme.titleMedium,
        ),
        const SizedBox(height: 14),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) {
                    if (!_failed) {
                      _failed = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() {});
                      });
                    }
                    return ColoredBox(
                      color: Colors.white.withValues(alpha: 0.06),
                      child: const Center(
                        child: Icon(Icons.no_photography_outlined, size: 48),
                      ),
                    );
                  },
                ),
                const IgnorePointer(child: _ScanFrame()),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 34,
          child: Center(
            child: Text(
              _message ?? '',
              style: t.textTheme.bodySmall?.copyWith(
                color: LifeOSColors.coral,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        if (_failed)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: widget.onCameraFailed,
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('Camera unavailable: solve extreme maths'),
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Torch',
                onPressed: _controller.toggleTorch,
                icon: const Icon(Icons.flashlight_on_outlined),
              ),
              Text(
                'Lights off? Use the torch',
                style: t.textTheme.bodySmall?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FractionallySizedBox(
        widthFactor: 0.68,
        child: AspectRatio(
          aspectRatio: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 2.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the camera to register the QR code or barcode an alarm will ask
/// for. Returns the scanned code, or null if closed.
class RegisterCodeScreen extends StatefulWidget {
  const RegisterCodeScreen({super.key});

  @override
  State<RegisterCodeScreen> createState() => _RegisterCodeScreenState();
}

class _RegisterCodeScreenState extends State<RegisterCodeScreen> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final code in capture.barcodes) {
      final value = code.rawValue;
      if (value == null || value.isEmpty) continue;
      _done = true;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(code);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.dark(),
      child: Builder(
        builder: (context) {
          final t = Theme.of(context);
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              title: const Text('Register a code'),
              actions: [
                IconButton(
                  tooltip: 'Torch',
                  onPressed: _controller.toggleTorch,
                  icon: const Icon(Icons.flashlight_on_outlined),
                ),
              ],
            ),
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            MobileScanner(
                              controller: _controller,
                              onDetect: _onDetect,
                              errorBuilder: (context, error) => Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    error.errorCode ==
                                            MobileScannerErrorCode
                                                .permissionDenied
                                        ? 'Allow camera access for LifeOS in '
                                              'system settings to register a code.'
                                        : 'The camera could not start.',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            ),
                            const IgnorePointer(child: _ScanFrame()),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Point the camera at a QR code or barcode that stays '
                      'away from your bed: a printed QR on the bathroom '
                      'mirror, or the barcode on your toothpaste or coffee.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyMedium?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Entry point of the Android lock-screen alarm activity: shows only the
/// ringing alarm and its challenge, then tells the service to stop.
Future<void> runAlarmRing() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('lifeos/alarm_ring');
  final raw = await channel.invokeMethod<String>('current');
  if (raw == null) {
    await channel.invokeMethod<void>('close');
    return;
  }
  final entry = jsonDecode(raw) as Map<String, Object?>;
  final now = DateTime.now();
  final alarm = Alarm(
    LifeDoc(
      id: entry['alarmId'] as String? ?? 'alarm',
      collection: Collections.alarms,
      data: Map<String, Object?>.from(
        entry['data'] as Map? ?? const <String, Object?>{},
      ),
      createdAt: now,
      updatedAt: now,
    ),
  );
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: AlarmRingScreen(
        alarm: alarm,
        onStopped: () => channel.invokeMethod<void>('stop'),
      ),
    ),
  );
}
