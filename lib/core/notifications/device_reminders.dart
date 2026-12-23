import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/money.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/features/alarms/alarm_challenge.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';
import 'package:lifeos/features/finance/finance_logic.dart';

/// One scheduled device notification with a stable identity per source
/// occurrence and offset, so rescheduling replaces rather than duplicates.
class ReminderPlan {
  const ReminderPlan(this.key, this.title, this.body, this.when);

  final String key;
  final String title;
  final String body;
  final DateTime when;

  int get id => stableId(key);
}

/// FNV-1a, 31-bit: deterministic across runs, unlike `String.hashCode`.
int stableId(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Time of day for date-only reminders.
const reminderHour = 9;

DateTime _at9(DateTime day) =>
    DateTime(day.year, day.month, day.day, reminderHour);

/// Upcoming device reminders derived from records, nearest first. Capped
/// because iOS keeps at most 64 pending notifications.
List<ReminderPlan> planReminders(
  AppState s,
  DateTime now, {
  int horizonDays = 45,
  int limit = 60,
}) {
  final end = now.add(Duration(days: horizonDays));
  final plans = <ReminderPlan>[];
  void add(String key, String title, String body, DateTime when) {
    if (when.isAfter(now) && when.isBefore(end)) {
      plans.add(ReminderPlan(key, title, body, when));
    }
  }

  for (final task in s.tasks) {
    final due = task.dueAt;
    if (due == null || task.isCompleted) continue;
    final timed = due.hour != 0 || due.minute != 0;
    add(
      'task:${task.id}:${due.millisecondsSinceEpoch}',
      task.title,
      timed ? 'Due now' : 'Due today',
      timed ? due : _at9(due),
    );
  }
  for (final sub in s.subscriptions) {
    if (!sub.isActive) continue;
    final due = sub.nextRenewal;
    final cost = sub.priceMinor == null
        ? ''
        : ' Expected cost: ${Money.format(sub.priceMinor!, currency: sub.currency)}.';
    final occurrence = dayKey(due);
    add(
      'sub:${sub.id}:$occurrence:7',
      sub.serviceName,
      'Renews in 7 days.$cost',
      _at9(due.subtract(const Duration(days: 7))),
    );
    add(
      'sub:${sub.id}:$occurrence:3',
      sub.serviceName,
      'Renews in 3 days.',
      _at9(due.subtract(const Duration(days: 3))),
    );
    add(
      'sub:${sub.id}:$occurrence:0',
      sub.serviceName,
      'Due for renewal today. Record payment, skip or change the date.',
      _at9(due),
    );
  }
  for (final person in s.people) {
    final b = person.birthday;
    if (b == null) continue;
    for (final year in [now.year, now.year + 1]) {
      final day = b.month == 2 && b.day == 29 && DateTime(year, 3, 0).day == 28
          ? 28
          : b.day;
      add(
        'bday:${person.id}:$year',
        "${person.name}'s birthday",
        'Today',
        _at9(DateTime(year, b.month, day)),
      );
    }
  }
  for (final doc in s.docs(Collections.debts)) {
    final debt = Debt(doc);
    final due = debt.dueAt;
    if (due == null || debt.isSettled) continue;
    add(
      'debt:${debt.id}:${dayKey(due)}',
      debt.direction == DebtDirection.lent
          ? '${debt.personName} repayment due'
          : 'Repay ${debt.personName}',
      Money.format(debt.outstandingMinor, currency: debt.currency),
      _at9(due),
    );
  }
  plans.sort((a, b) => a.when.compareTo(b.when));
  return plans.take(limit).toList();
}

/// An alarm that is ringing now and waits to be stopped on the ring screen.
class AlarmRing {
  const AlarmRing({required this.alarmId, this.notificationId});

  final String alarmId;

  /// The device notification playing the sound; cancelled to silence it.
  final int? notificationId;
}

/// Schedules device notifications through the OS. Disabled until the user
/// turns reminders on; if permission is denied, the in-app reminder center
/// still shows every item (spec 11.2).
class DeviceReminders extends ChangeNotifier {
  DeviceReminders(this._appState);

  static const enabledKey = 'pref.device_reminders';
  static const _reminderPayload = 'reminder';
  static const _alarmPayloadPrefix = 'alarm:';

  /// On Android, alarms ring from LifeOS's own foreground service and
  /// lock-screen activity (ADR-014) instead of a notification sound.
  static const _nativeAlarms = MethodChannel('lifeos/alarms');
  bool get _useNativeAlarms =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final AppState _appState;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool enabled = false;
  String? status;
  Timer? _debounce;
  Timer? _ringCheck;

  /// The alarm currently ringing, shown full screen until it is stopped.
  final ValueNotifier<AlarmRing?> ringing = ValueNotifier(null);

  bool get supported => !kIsWeb && _ready;

  Future<void> initialize() async {
    if (kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // Ask only when the user turns reminders on, not at launch.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: _onResponse,
      );
      _ready = true;
      enabled = await _appState.repository.readSetting(enabledKey) == 'true';
      _appState.addListener(_scheduleSync);
      // Opened by an alarm (full-screen alert or a tap): show its ring screen.
      final launch = await _plugin.getNotificationAppLaunchDetails();
      await checkActiveAlarms(
        preferId: (launch?.didNotificationLaunchApp ?? false)
            ? launch?.notificationResponse?.id
            : null,
      );
      if (enabled) await sync();
      await syncAlarms();
    } catch (error) {
      status = 'Device reminders are unavailable here. $error';
    }
    notifyListeners();
  }

  Future<bool> setEnabled(bool value) async {
    if (!supported) return false;
    if (value) {
      final granted = await _requestPermission();
      if (!granted) {
        status =
            'Notifications are blocked. Allow them in system settings; '
            'the reminder center still lists everything.';
        notifyListeners();
        return false;
      }
    }
    enabled = value;
    await _appState.repository.writeSetting(enabledKey, '$value');
    if (value) {
      await sync();
    } else {
      await _cancelWhere(
        (payload) => payload == null || payload == _reminderPayload,
      );
      status = 'Device reminders are off.';
    }
    notifyListeners();
    return true;
  }

  Future<bool> _requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return false;
  }

  void _onResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || !payload.startsWith(_alarmPayloadPrefix)) return;
    // The Dismiss action of a plain alarm already silenced it.
    if (response.actionId != null) return;
    _present(
      AlarmRing(
        alarmId: payload.substring(_alarmPayloadPrefix.length),
        notificationId: response.id,
      ),
    );
  }

  void _present(AlarmRing ring) {
    final current = ringing.value;
    if (current != null && current.notificationId == ring.notificationId) {
      return;
    }
    ringing.value = ring;
  }

  /// Shows the ring screen for an alarm notification that is still sounding,
  /// for example when the app is opened while an alarm rings.
  Future<void> checkActiveAlarms({int? preferId}) async {
    // Android: the native activity reopens itself while an alarm rings.
    if (_useNativeAlarms) return;
    if (!supported || ringing.value != null) return;
    try {
      final active = await _plugin.getActiveNotifications();
      final alarms = active
          .where((n) => n.payload?.startsWith(_alarmPayloadPrefix) ?? false)
          .toList();
      if (alarms.isEmpty) return;
      final chosen = alarms.firstWhere(
        (n) => n.id == preferId,
        orElse: () => alarms.first,
      );
      _present(
        AlarmRing(
          alarmId: chosen.payload!.substring(_alarmPayloadPrefix.length),
          notificationId: chosen.id,
        ),
      );
    } catch (_) {
      // Not every platform lists delivered notifications.
    }
  }

  /// Silences the ringing alarm once its challenge is complete.
  Future<void> finishRing() async {
    final ring = ringing.value;
    ringing.value = null;
    final id = ring?.notificationId;
    if (id != null && supported) {
      await _plugin.cancel(id: id);
      // Cancelling also drops a repeating schedule: put it back.
      await syncAlarms();
    }
  }

  void _scheduleSync() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () async {
      if (enabled) await sync();
      await syncAlarms();
    });
  }

  Future<void> _cancelWhere(bool Function(String? payload) test) async {
    final pending = await _plugin.pendingNotificationRequests();
    for (final request in pending) {
      if (test(request.payload)) await _plugin.cancel(id: request.id);
    }
  }

  /// Asks for what alarms need: notifications, exact alarms and full-screen
  /// alerts. Returns false if notifications are refused.
  Future<bool> requestAlarmPermissions() async {
    if (!supported) return false;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return _requestPermission();
    final notifications =
        await android.requestNotificationsPermission() ?? false;
    if (!notifications) return false;
    if (await android.canScheduleExactNotifications() != true) {
      await android.requestExactAlarmsPermission();
    }
    await android.requestFullScreenIntentPermission();
    return true;
  }

  /// Replaces every scheduled alarm with the enabled alarms in storage.
  Future<void> syncAlarms() async {
    if (!supported) return;
    // Also clears alarms scheduled as notifications by earlier versions.
    await _cancelWhere(
      (payload) => payload?.startsWith(_alarmPayloadPrefix) ?? false,
    );
    final now = DateTime.now();
    if (_useNativeAlarms) {
      await _nativeAlarms.invokeMethod<bool>(
        'setAll',
        jsonEncode(nativeAlarmEntries(_appState.docs(Collections.alarms), now)),
      );
      return;
    }
    DateTime? soonest;
    for (final doc in _appState.docs(Collections.alarms)) {
      final alarm = Alarm(doc);
      if (!alarm.enabled) continue;
      final next = alarm.nextRing(now);
      if (next != null && (soonest == null || next.isBefore(soonest))) {
        soonest = next;
      }
      if (alarm.isOnce) {
        final at = alarm.onceAt;
        if (at == null || !at.isAfter(now)) continue;
        await _scheduleAlarm(alarm, alarm.alarmIdFor(0), at, null);
        continue;
      }
      if (alarm.weekdays.length == 7) {
        await _scheduleAlarm(
          alarm,
          alarm.alarmIdFor(0),
          nextAlarmTime(alarm.hour, alarm.minute, now, const []),
          DateTimeComponents.time,
        );
        continue;
      }
      for (final day in alarm.weekdays) {
        await _scheduleAlarm(
          alarm,
          alarm.alarmIdFor(day),
          nextAlarmTime(alarm.hour, alarm.minute, now, [day]),
          DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
    // While the app is open, the alert arrives as a banner; bring up the ring
    // screen at the alarm time instead.
    _ringCheck?.cancel();
    if (soonest != null) {
      _ringCheck = Timer(
        soonest.difference(now) + const Duration(seconds: 2),
        checkActiveAlarms,
      );
    }
  }

  Future<void> _scheduleAlarm(
    Alarm alarm,
    int id,
    DateTime when,
    DateTimeComponents? repeat,
  ) async {
    final challenge = alarm.effectiveChallenge;
    final plain = challenge == AlarmChallenge.none;
    await _plugin.zonedSchedule(
      id: id,
      title: alarm.label.isEmpty ? 'Alarm' : alarm.label,
      body: switch (challenge) {
        AlarmChallenge.none => alarm.timeLabel,
        AlarmChallenge.math => '${alarm.timeLabel} · Solve to stop',
        AlarmChallenge.scan => '${alarm.timeLabel} · Scan your code to stop',
      },
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      payload: '$_alarmPayloadPrefix${alarm.id}',
      matchDateTimeComponents: repeat,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'lifeos_alarms_v1',
          'Alarms',
          channelDescription: 'Wake-up and timed alarms',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          sound: const UriAndroidNotificationSound(
            'content://settings/system/alarm_alert',
          ),
          playSound: true,
          enableVibration: alarm.vibrate,
          ongoing: true,
          autoCancel: false,
          // FLAG_INSISTENT: the sound repeats until the alarm is dismissed.
          additionalFlags: Int32List.fromList(const [4]),
          visibility: NotificationVisibility.public,
          // Challenge alarms keep ringing until the challenge is done.
          timeoutAfter: plain
              ? const Duration(minutes: 10).inMilliseconds
              : null,
          actions: plain
              ? const [
                  AndroidNotificationAction(
                    'dismiss',
                    'Dismiss',
                    cancelNotification: true,
                  ),
                ]
              : null,
        ),
        iOS: const DarwinNotificationDetails(
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
      // setAlarmClock: exact, survives Doze and shows the alarm icon.
      androidScheduleMode: AndroidScheduleMode.alarmClock,
    );
  }

  /// Replaces all scheduled notifications with the current plan, so changed
  /// or deleted deadlines never leave outdated alerts behind.
  Future<void> sync() async {
    if (!supported || !enabled) return;
    final plans = planReminders(_appState, DateTime.now());
    await _cancelWhere(
      (payload) => payload == null || payload == _reminderPayload,
    );
    for (final plan in plans) {
      await _plugin.zonedSchedule(
        id: plan.id,
        title: plan.title,
        body: plan.body,
        scheduledDate: tz.TZDateTime.from(plan.when, tz.local),
        payload: _reminderPayload,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'lifeos_reminders',
            'Reminders',
            channelDescription: 'Deadlines, renewals, birthdays and repayments',
          ),
          iOS: DarwinNotificationDetails(),
        ),
        // Inexact scheduling needs no exact-alarm permission; reminders may
        // arrive a few minutes late under battery optimisation.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    status = plans.isEmpty
        ? 'Nothing to schedule in the next 45 days.'
        : '${plans.length} reminders scheduled for the next 45 days.';
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ringCheck?.cancel();
    ringing.dispose();
    _appState.removeListener(_scheduleSync);
    super.dispose();
  }
}

/// The schedule handed to the native Android alarm service: one entry per
/// ring (a weekday, every day, or a one-time moment), carrying the alarm's
/// settings so the lock-screen challenge works without opening the database.
List<Map<String, Object?>> nativeAlarmEntries(
  Iterable<LifeDoc> docs,
  DateTime now,
) {
  final entries = <Map<String, Object?>>[];
  for (final doc in docs) {
    final alarm = Alarm(doc);
    if (!alarm.enabled) continue;
    final challenge = alarm.effectiveChallenge;
    Map<String, Object?> entry(int weekday, {DateTime? onceAt}) => {
      'ringId': alarm.alarmIdFor(weekday),
      'alarmId': alarm.id,
      'hour': alarm.hour,
      'minute': alarm.minute,
      'weekday': weekday,
      'onceAt': onceAt?.millisecondsSinceEpoch ?? 0,
      'title': alarm.label.isEmpty ? 'Alarm' : alarm.label,
      'body': switch (challenge) {
        AlarmChallenge.none => alarm.timeLabel,
        AlarmChallenge.math => '${alarm.timeLabel} · Solve to stop',
        AlarmChallenge.scan => '${alarm.timeLabel} · Scan your code to stop',
      },
      'vibrate': alarm.vibrate,
      'plain': challenge == AlarmChallenge.none,
      'data': doc.data,
    };
    if (alarm.isOnce) {
      final at = alarm.onceAt;
      if (at != null && at.isAfter(now)) entries.add(entry(0, onceAt: at));
    } else if (alarm.weekdays.length == 7) {
      entries.add(entry(0));
    } else {
      for (final day in alarm.weekdays) {
        entries.add(entry(day));
      }
    }
  }
  return entries;
}
