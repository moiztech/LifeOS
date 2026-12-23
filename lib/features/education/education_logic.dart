import 'package:lifeos/core/models/lifeos_models.dart';

enum AttendanceStatus { attended, absent, excused, cancelled }

class Subject {
  const Subject(this.doc);

  final LifeDoc doc;

  String get id => doc.id;
  String get name => doc.text('name');
  String get code => doc.text('code');
  String get semester => doc.text('semester');
  String get instructor => doc.text('instructor');
  double get credits => doc.number('credits') ?? 0;

  /// Minimum attendance percentage required by the institution.
  int get attendanceRequired => doc.integer('attendanceRequired') ?? 75;

  /// Whether excused absences count as eligible sessions (institution rule).
  bool get excusedCounts => doc.flag('excusedCounts');

  /// Official grade points, once entered; replaces the personal estimate.
  double? get officialPoints => doc.number('officialPoints');

  static Map<String, Object?> toData({
    required String name,
    String code = '',
    String semester = '',
    String instructor = '',
    double credits = 3,
    int attendanceRequired = 75,
    bool excusedCounts = false,
    double? officialPoints,
  }) => {
    'name': name.trim(),
    'code': code.trim(),
    'semester': semester.trim(),
    'instructor': instructor.trim(),
    'credits': credits,
    'attendanceRequired': attendanceRequired,
    'excusedCounts': excusedCounts,
    'officialPoints': officialPoints,
  };
}

class AttendanceSummary {
  const AttendanceSummary({
    required this.attended,
    required this.absent,
    required this.excused,
    required this.cancelled,
    required this.required,
    required this.excusedCounts,
  });

  final int attended;
  final int absent;
  final int excused;
  final int cancelled;
  final int required;
  final bool excusedCounts;

  /// Cancelled meetings never count; excused ones only if the policy says so.
  int get eligible => attended + absent + (excusedCounts ? excused : 0);

  /// Null when there is nothing to measure ("No attendance recorded").
  double? get percent => eligible == 0 ? null : attended * 100 / eligible;

  bool get belowRequirement => percent != null && percent! < required;

  /// Further absences possible without dropping below the requirement,
  /// assuming every later absence counts: floor(attended / r - eligible).
  /// Example from spec 8.5: 24 of 30 at 75% gives 2.
  int? get canMiss {
    if (percent == null || belowRequirement || required <= 0) return null;
    return (attended * 100 / required - eligible + 1e-9).floor();
  }

  /// Consecutive attendances needed to reach the requirement again, or null if
  /// not below it. Returns -1 when attendance alone cannot recover it (a 100%
  /// requirement after any absence).
  int? get mustAttend {
    if (!belowRequirement) return null;
    if (required >= 100) return -1;
    final r = required / 100;
    return ((r * eligible - attended) / (1 - r) - 1e-9).ceil();
  }
}

AttendanceSummary summarizeAttendance(Subject subject, List<LifeDoc> records) {
  var attended = 0, absent = 0, excused = 0, cancelled = 0;
  for (final record in records) {
    if (record.str('subjectId') != subject.id) continue;
    switch (AttendanceStatus.values.asNameMap()[record.str('status')]) {
      case AttendanceStatus.attended:
        attended++;
      case AttendanceStatus.absent:
        absent++;
      case AttendanceStatus.excused:
        excused++;
      case AttendanceStatus.cancelled:
        cancelled++;
      case null:
        break;
    }
  }
  return AttendanceSummary(
    attended: attended,
    absent: absent,
    excused: excused,
    cancelled: cancelled,
    required: subject.attendanceRequired,
    excusedCounts: subject.excusedCounts,
  );
}

class Assessment {
  const Assessment(this.doc);

  final LifeDoc doc;

  String get id => doc.id;
  String get subjectId => doc.text('subjectId');
  String get title => doc.text('title');
  String get category => doc.text('category');

  /// Null while ungraded.
  double? get earned => doc.number('earned');
  double get max => doc.number('max') ?? 0;

  /// Share of the final result, in percent.
  double get weight => doc.number('weight') ?? 0;
  DateTime? get date => doc.date('date');
  bool get isGraded => earned != null;

  static Map<String, Object?> toData({
    required String subjectId,
    required String title,
    required String category,
    required double? earned,
    required double max,
    required double weight,
    DateTime? date,
  }) {
    if (max <= 0) throw ArgumentError('Maximum marks must be positive.');
    if (earned != null && (earned < 0 || earned > max)) {
      throw ArgumentError('Marks must be between 0 and $max.');
    }
    if (weight < 0 || weight > 100) {
      throw ArgumentError('Weight must be between 0 and 100.');
    }
    return {
      'subjectId': subjectId,
      'title': title.trim(),
      'category': category,
      'earned': earned,
      'max': max,
      'weight': weight,
      'date': date?.millisecondsSinceEpoch,
    };
  }
}

class SubjectResult {
  const SubjectResult({
    required this.earnedPoints,
    required this.gradedWeight,
    required this.totalWeight,
  });

  /// Percentage points of the final result already earned.
  final double earnedPoints;
  final double gradedWeight;
  final double totalWeight;

  bool get weightsComplete => (totalWeight - 100).abs() < 0.01;
  double get remainingWeight => 100 - gradedWeight;
  bool get isFinal => weightsComplete && remainingWeight.abs() < 0.01;

  /// Standing on graded work so far, as a percentage. Null before any grade.
  double? get currentPercent =>
      gradedWeight <= 0 ? null : earnedPoints * 100 / gradedWeight;

  /// Average percentage needed on the remaining weight to finish at
  /// [targetPercent]. Null when unavailable (weights incomplete or nothing
  /// remaining); values above 100 mean the target is infeasible.
  double? requiredAverageFor(double targetPercent) {
    if (!weightsComplete || remainingWeight <= 0.01) return null;
    return (targetPercent - earnedPoints) * 100 / remainingWeight;
  }
}

SubjectResult subjectResult(String subjectId, List<LifeDoc> assessmentDocs) {
  var earned = 0.0, graded = 0.0, total = 0.0;
  for (final doc in assessmentDocs) {
    final assessment = Assessment(doc);
    if (assessment.subjectId != subjectId) continue;
    total += assessment.weight;
    if (assessment.isGraded && assessment.max > 0) {
      graded += assessment.weight;
      earned += assessment.earned! / assessment.max * assessment.weight;
    }
  }
  return SubjectResult(
    earnedPoints: earned,
    gradedWeight: graded,
    totalWeight: total,
  );
}

/// A user-entered grade boundary. LifeOS never invents a grading scale.
class GradeBoundary {
  const GradeBoundary(this.minPercent, this.grade, this.points);

  final double minPercent;
  final String grade;
  final double points;

  Map<String, Object?> toJson() => {
    'min': minPercent,
    'grade': grade,
    'points': points,
  };

  factory GradeBoundary.fromJson(Map<String, Object?> json) => GradeBoundary(
    (json['min']! as num).toDouble(),
    json['grade']! as String,
    (json['points']! as num).toDouble(),
  );
}

List<GradeBoundary> gradeScaleFrom(LifeDoc? doc) {
  if (doc == null) return const [];
  return doc
      .list('boundaries')
      .map(
        (item) =>
            GradeBoundary.fromJson(Map<String, Object?>.from(item! as Map)),
      )
      .toList()
    ..sort((a, b) => b.minPercent.compareTo(a.minPercent));
}

GradeBoundary? gradeFor(double percent, List<GradeBoundary> scale) {
  for (final boundary in scale) {
    if (percent >= boundary.minPercent) return boundary;
  }
  return null;
}

class GpaEstimate {
  const GpaEstimate(this.gpa, this.includedCredits, this.excluded);

  /// Null when no subject has a final result.
  final double? gpa;
  final double includedCredits;

  /// Subjects left out because results or weights are incomplete.
  final List<Subject> excluded;
}

/// Credit-weighted GPA: sum(points x credits) / included credits. Official
/// points take precedence; otherwise only complete weighted results count.
GpaEstimate estimateGpa(
  List<Subject> subjects,
  List<LifeDoc> assessmentDocs,
  List<GradeBoundary> scale,
) {
  var weighted = 0.0, credits = 0.0;
  final excluded = <Subject>[];
  for (final subject in subjects) {
    double? points = subject.officialPoints;
    if (points == null && scale.isNotEmpty) {
      final result = subjectResult(subject.id, assessmentDocs);
      if (result.isFinal && result.currentPercent != null) {
        points = gradeFor(result.currentPercent!, scale)?.points;
      }
    }
    if (points == null || subject.credits <= 0) {
      excluded.add(subject);
      continue;
    }
    weighted += points * subject.credits;
    credits += subject.credits;
  }
  return GpaEstimate(
    credits == 0 ? null : weighted / credits,
    credits,
    excluded,
  );
}
