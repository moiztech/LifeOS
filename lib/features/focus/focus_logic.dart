import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/utils/recurrence.dart';

enum FocusState { running, paused, finished }

/// A focus session. Elapsed time is always recomputed from timestamps, never
/// from a ticking counter, so it stays correct across restarts (spec 17.1).
class FocusSession {
  const FocusSession(this.doc);

  final LifeDoc doc;

  String get id => doc.id;
  String get label => doc.text('label');
  String? get subjectId => doc.str('subjectId');
  String? get taskId => doc.str('taskId');

  /// Null for an open-ended stopwatch session.
  int? get plannedMinutes => doc.integer('plannedMinutes');
  DateTime get startedAt => doc.date('startedAt')!;
  DateTime? get pausedAt => doc.date('pausedAt');
  DateTime? get endedAt => doc.date('endedAt');
  int get pausedMs => doc.integer('pausedMs') ?? 0;
  bool get manual => doc.flag('manual');
  FocusState get state =>
      FocusState.values.asNameMap()[doc.str('state')] ?? FocusState.finished;
  bool get isActive => state != FocusState.finished;

  /// Completed duration: planned time is never credited if stopped early.
  Duration elapsed(DateTime now) {
    final reference = switch (state) {
      FocusState.running => now,
      FocusState.paused => pausedAt ?? now,
      FocusState.finished => endedAt ?? now,
    };
    final ms = reference.difference(startedAt).inMilliseconds - pausedMs;
    return Duration(milliseconds: ms < 0 ? 0 : ms);
  }

  Duration? remaining(DateTime now) {
    final planned = plannedMinutes;
    if (planned == null) return null;
    final left = Duration(minutes: planned) - elapsed(now);
    return left.isNegative ? Duration.zero : left;
  }

  bool get completedPlan =>
      plannedMinutes != null &&
      (doc.integer('completedSeconds') ?? 0) >= plannedMinutes! * 60;

  static Map<String, Object?> start({
    required String label,
    required DateTime now,
    int? plannedMinutes,
    String? subjectId,
    String? taskId,
  }) => {
    'label': label.trim().isEmpty ? 'Focus' : label.trim(),
    'plannedMinutes': plannedMinutes,
    'subjectId': subjectId,
    'taskId': taskId,
    'startedAt': now.millisecondsSinceEpoch,
    'pausedMs': 0,
    'state': FocusState.running.name,
  };

  Map<String, Object?> pause(DateTime now) {
    if (state != FocusState.running) return doc.data;
    return {
      ...doc.data,
      'state': FocusState.paused.name,
      'pausedAt': now.millisecondsSinceEpoch,
    };
  }

  Map<String, Object?> resume(DateTime now) {
    if (state != FocusState.paused || pausedAt == null) return doc.data;
    return {
      ...doc.data,
      'state': FocusState.running.name,
      'pausedAt': null,
      'pausedMs': pausedMs + now.difference(pausedAt!).inMilliseconds,
    };
  }

  Map<String, Object?> finish(DateTime now) {
    if (state == FocusState.finished) return doc.data;
    final resumed = state == FocusState.paused
        ? FocusSession(_resumedDoc(now))
        : this;
    final seconds = resumed.elapsed(now).inSeconds;
    return {
      ...resumed.doc.data,
      'state': FocusState.finished.name,
      'endedAt': now.millisecondsSinceEpoch,
      'completedSeconds': seconds,
    };
  }

  LifeDoc _resumedDoc(DateTime now) => LifeDoc(
    id: doc.id,
    collection: doc.collection,
    data: resume(now),
    createdAt: doc.createdAt,
    updatedAt: now,
  );

  int get completedSeconds => doc.integer('completedSeconds') ?? 0;

  /// A session recorded after the fact. Overlap with another finished session
  /// is rejected; the user can adjust the times instead.
  static Map<String, Object?> manualEntry({
    required String label,
    required DateTime start,
    required Duration duration,
    required List<FocusSession> existing,
    String? subjectId,
  }) {
    if (duration.inMinutes <= 0) {
      throw ArgumentError('Duration must be at least one minute.');
    }
    final end = start.add(duration);
    for (final other in existing) {
      if (other.isActive) continue;
      final otherEnd =
          other.endedAt ??
          other.startedAt.add(Duration(seconds: other.completedSeconds));
      if (start.isBefore(otherEnd) && other.startedAt.isBefore(end)) {
        throw ArgumentError(
          'This overlaps "${other.label}". Adjust the start time or duration.',
        );
      }
    }
    return {
      'label': label.trim().isEmpty ? 'Focus' : label.trim(),
      'subjectId': subjectId,
      'startedAt': start.millisecondsSinceEpoch,
      'endedAt': end.millisecondsSinceEpoch,
      'pausedMs': 0,
      'completedSeconds': duration.inSeconds,
      'state': FocusState.finished.name,
      'manual': true,
    };
  }
}

/// Completed focus minutes per day key for finished sessions.
Map<String, int> focusMinutesByDay(List<FocusSession> sessions) {
  final totals = <String, int>{};
  for (final session in sessions) {
    if (session.isActive) continue;
    final key = dayKey(session.startedAt);
    totals[key] = (totals[key] ?? 0) + session.completedSeconds ~/ 60;
  }
  return totals;
}

int focusMinutesBetween(
  List<FocusSession> sessions,
  DateTime start,
  DateTime end,
) {
  var total = 0;
  for (final session in sessions) {
    if (session.isActive) continue;
    if (session.startedAt.isBefore(start) || !session.startedAt.isBefore(end)) {
      continue;
    }
    total += session.completedSeconds ~/ 60;
  }
  return total;
}
