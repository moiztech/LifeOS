import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/notifications/device_reminders.dart' show stableId;
import 'package:lifeos/features/alarms/alarm_challenge.dart';

/// An alarm stored as a document: a time of day, optional repeat days and a
/// label. Repeating alarms ring every chosen weekday; a one-time alarm rings
/// once at [onceAt] and is then shown as off.
class Alarm {
  const Alarm(this.doc);

  final LifeDoc doc;

  String get id => doc.id;
  String get label => doc.text('label');
  int get hour => doc.integer('hour') ?? 7;
  int get minute => doc.integer('minute') ?? 0;

  /// ISO weekdays (1 = Monday). Empty means a one-time alarm.
  List<int> get weekdays =>
      doc.list('weekdays').map((day) => (day! as num).toInt()).toList()..sort();
  bool get enabled => doc.flag('enabled');
  bool get vibrate => doc.data['vibrate'] != false;
  bool get isOnce => weekdays.isEmpty;
  DateTime? get onceAt => doc.date('onceAt');

  AlarmChallenge get challenge => AlarmChallenge.parse(doc.str('challenge'));
  MathDifficulty get mathDifficulty =>
      MathDifficulty.parse(doc.str('mathDifficulty'));
  int get mathCount => (doc.integer('mathCount') ?? 3).clamp(1, 10);
  List<MathOp> get mathOps => MathOp.parseAll(doc.list('mathOps'));

  /// The registered QR code or barcode value for the scan challenge.
  String get scanCode => doc.text('scanCode');
  String get scanFormat => doc.text('scanFormat');

  /// Where the code is kept, such as "Bathroom".
  String get scanPlace => doc.text('scanPlace');

  /// A scan challenge without a registered code falls back to maths.
  AlarmChallenge get effectiveChallenge =>
      challenge == AlarmChallenge.scan && scanCode.isEmpty
      ? AlarmChallenge.math
      : challenge;

  String get challengeLabel => switch (effectiveChallenge) {
    AlarmChallenge.none => '',
    AlarmChallenge.math =>
      '$mathCount ${mathDifficulty.label.toLowerCase()} '
          '${mathCount == 1 ? 'question' : 'questions'}',
    AlarmChallenge.scan =>
      scanPlace.isEmpty ? 'Scan code' : 'Scan in ${scanPlace.toLowerCase()}',
  };

  /// The same alarm switched on or off, keeping every other setting.
  Map<String, Object?> withEnabled(bool value, {DateTime? now}) => toData(
    hour: hour,
    minute: minute,
    label: label,
    weekdays: weekdays,
    vibrate: vibrate,
    enabled: value,
    now: now,
    challenge: challenge,
    mathDifficulty: mathDifficulty,
    mathCount: mathCount,
    mathOps: mathOps,
    scanCode: scanCode,
    scanFormat: scanFormat,
    scanPlace: scanPlace,
  );

  /// Off once a one-time alarm's moment has passed.
  bool isActive(DateTime now) {
    if (!enabled) return false;
    if (!isOnce) return true;
    final at = onceAt;
    return at != null && at.isAfter(now);
  }

  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  String get repeatLabel => describeRepeat(weekdays);

  /// A distinct notification id per alarm and weekday (0 for one-time and
  /// daily alarms).
  int alarmIdFor(int weekday) => stableId('alarm:$id:$weekday');

  DateTime? nextRing(DateTime now) {
    if (!isActive(now)) return null;
    if (isOnce) return onceAt;
    return nextAlarmTime(hour, minute, now, weekdays);
  }

  static Map<String, Object?> toData({
    required int hour,
    required int minute,
    String label = '',
    List<int> weekdays = const [],
    bool enabled = true,
    bool vibrate = true,
    DateTime? now,
    AlarmChallenge challenge = AlarmChallenge.none,
    MathDifficulty mathDifficulty = MathDifficulty.medium,
    int mathCount = 3,
    List<MathOp> mathOps = MathOp.values,
    String scanCode = '',
    String scanFormat = '',
    String scanPlace = '',
  }) {
    if (challenge == AlarmChallenge.scan && scanCode.trim().isEmpty) {
      throw ArgumentError('Register a QR code or barcode for this alarm.');
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw ArgumentError('Choose a valid time.');
    }
    final days = {...weekdays}.where((d) => d >= 1 && d <= 7).toList()..sort();
    return {
      'label': label.trim(),
      'hour': hour,
      'minute': minute,
      'weekdays': days,
      'enabled': enabled,
      'vibrate': vibrate,
      'challenge': challenge.name,
      'mathDifficulty': mathDifficulty.name,
      'mathCount': mathCount.clamp(1, 10),
      'mathOps': [for (final op in mathOps) op.name],
      'scanCode': scanCode,
      'scanFormat': scanFormat,
      'scanPlace': scanPlace.trim(),
      'onceAt': days.isEmpty && enabled
          ? nextAlarmTime(
              hour,
              minute,
              now ?? DateTime.now(),
              const [],
            ).millisecondsSinceEpoch
          : null,
    };
  }
}

/// The next moment strictly after [now] at [hour]:[minute] on one of
/// [weekdays] (ISO, 1 = Monday); any day when [weekdays] is empty.
DateTime nextAlarmTime(int hour, int minute, DateTime now, List<int> weekdays) {
  for (var offset = 0; offset <= 7; offset++) {
    final candidate = DateTime(
      now.year,
      now.month,
      now.day + offset,
      hour,
      minute,
    );
    if (!candidate.isAfter(now)) continue;
    if (weekdays.isEmpty || weekdays.contains(candidate.weekday)) {
      return candidate;
    }
  }
  // Unreachable for valid weekdays; fall back to tomorrow.
  return DateTime(now.year, now.month, now.day + 1, hour, minute);
}

String describeRepeat(List<int> weekdays) {
  final days = {...weekdays};
  if (days.isEmpty) return 'Once';
  if (days.length == 7) return 'Every day';
  if (days.length == 5 && days.containsAll(const [1, 2, 3, 4, 5])) {
    return 'Weekdays';
  }
  if (days.length == 2 && days.containsAll(const [6, 7])) return 'Weekends';
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return (days.toList()..sort()).map((d) => names[d - 1]).join(', ');
}

/// "Rings in 7 h 30 min" for the next alarm, or null if none is on.
String? describeCountdown(DateTime next, DateTime now) {
  final diff = next.difference(now);
  if (diff.isNegative) return null;
  final hours = diff.inHours;
  final minutes = diff.inMinutes.remainder(60);
  if (hours == 0 && minutes == 0) return 'Rings in less than a minute';
  if (hours == 0) return 'Rings in $minutes min';
  if (hours < 24) return 'Rings in $hours h $minutes min';
  final days = diff.inDays;
  return 'Rings in $days ${days == 1 ? 'day' : 'days'}';
}
