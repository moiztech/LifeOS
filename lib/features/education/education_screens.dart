import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/utils/recurrence.dart';
import 'package:lifeos/core/widgets/lifeos_ui.dart';
import 'package:lifeos/features/education/education_logic.dart';
import 'package:lifeos/features/forms/quick_forms.dart';

String _fmt(double value, [int digits = 1]) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(digits);

List<GradeBoundary> _scale(AppState appState) {
  final docs = appState.docs(Collections.gradeScale);
  return gradeScaleFrom(docs.isEmpty ? null : docs.first);
}

class EducationScreen extends StatelessWidget {
  const EducationScreen({required this.appState, super.key});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Education'),
        actions: [
          IconButton(
            tooltip: 'Grading scale',
            onPressed: () =>
                pushPage(context, GradeScaleScreen(appState: appState)),
            icon: const Icon(Icons.rule_rounded),
          ),
          IconButton(
            tooltip: 'Add subject',
            onPressed: () => pushPage(context, SubjectForm(appState: appState)),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final subjects = appState
              .docs(Collections.subjects)
              .map(Subject.new)
              .toList();
          final attendance = appState.docs(Collections.attendance);
          final assessments = appState.docs(Collections.assessments);
          final scale = _scale(appState);
          final bySemester = <String, List<Subject>>{};
          for (final subject in subjects) {
            bySemester
                .putIfAbsent(
                  subject.semester.isEmpty ? 'Current' : subject.semester,
                  () => [],
                )
                .add(subject);
          }
          final upcoming = appState.tasks
              .where((t) => t.kind == TaskKind.academic && !t.isCompleted)
              .take(5)
              .toList();
          return LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              if (subjects.isEmpty)
                EmptyCard(
                  icon: Icons.school_outlined,
                  title: 'Add your first subject',
                  message:
                      'Track attendance, marks and a GPA estimate on the '
                      'grading scale your institution uses.',
                  actionLabel: 'Add subject',
                  onAction: () =>
                      pushPage(context, SubjectForm(appState: appState)),
                )
              else ...[
                for (final entry in bySemester.entries) ...[
                  Builder(
                    builder: (context) {
                      final gpa = estimateGpa(entry.value, assessments, scale);
                      return GlassCard(
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.grade_outlined),
                          ),
                          title: Text(
                            gpa.gpa == null
                                ? 'Set up your GPA'
                                : 'Estimated GPA ${gpa.gpa!.toStringAsFixed(2)}',
                          ),
                          subtitle: Text(
                            scale.isEmpty
                                ? 'Enter your institution\'s grading scale to estimate a GPA.'
                                : '${entry.key} · ${_fmt(gpa.includedCredits)} credits included'
                                      '${gpa.excluded.isEmpty ? '' : ' · ${gpa.excluded.length} incomplete'}'
                                      ' · personal estimate',
                          ),
                          onTap: scale.isEmpty
                              ? () => pushPage(
                                  context,
                                  GradeScaleScreen(appState: appState),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                  SectionHeader(entry.key),
                  GlassCard(
                    child: Column(
                      children: [
                        for (final subject in entry.value)
                          Builder(
                            builder: (context) {
                              final summary = summarizeAttendance(
                                subject,
                                attendance,
                              );
                              final result = subjectResult(
                                subject.id,
                                assessments,
                              );
                              return ListTile(
                                minTileHeight: 72,
                                leading: CircleAvatar(
                                  child: Text(
                                    subject.name.characters.first.toUpperCase(),
                                  ),
                                ),
                                title: Text(subject.name),
                                subtitle: Text(
                                  [
                                    if (subject.code.isNotEmpty) subject.code,
                                    summary.percent == null
                                        ? 'No attendance recorded'
                                        : 'Attendance ${_fmt(summary.percent!)}%',
                                    if (result.currentPercent != null)
                                      'Marks ${_fmt(result.currentPercent!)}%',
                                  ].join(' · '),
                                ),
                                trailing: summary.belowRequirement
                                    ? const StatusPill(
                                        'Below',
                                        color: LifeOSColors.coral,
                                      )
                                    : const Icon(Icons.chevron_right_rounded),
                                onTap: () => pushPage(
                                  context,
                                  SubjectDetailScreen(
                                    appState: appState,
                                    subjectId: subject.id,
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ],
              if (upcoming.isNotEmpty) ...[
                const SectionHeader('Upcoming academic items'),
                GlassCard(
                  child: Column(
                    children: [
                      for (final task in upcoming)
                        ListTile(
                          leading: const Icon(Icons.assignment_outlined),
                          title: Text(task.title),
                          subtitle: Text(
                            [
                              if (task.subject?.isNotEmpty == true)
                                task.subject!,
                              if (task.dueAt != null)
                                DateFormat('d MMM').format(task.dueAt!),
                            ].join(' · '),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class SubjectForm extends StatefulWidget {
  const SubjectForm({required this.appState, super.key, this.subject});

  final AppState appState;
  final Subject? subject;

  @override
  State<SubjectForm> createState() => _SubjectFormState();
}

class _SubjectFormState extends State<SubjectForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.subject?.name);
  late final _code = TextEditingController(text: widget.subject?.code);
  late final _semester = TextEditingController(text: widget.subject?.semester);
  late final _instructor = TextEditingController(
    text: widget.subject?.instructor,
  );
  late final _credits = TextEditingController(
    text: _fmt(widget.subject?.credits ?? 3),
  );
  late final _required = TextEditingController(
    text: '${widget.subject?.attendanceRequired ?? 75}',
  );
  late bool _excusedCounts = widget.subject?.excusedCounts ?? false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _code,
      _semester,
      _instructor,
      _credits,
      _required,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.appState.putDoc(Collections.subjects, {
        ...?widget.subject?.doc.data,
        ...Subject.toData(
          name: _name.text,
          code: _code.text,
          semester: _semester.text,
          instructor: _instructor.text,
          credits: double.parse(_credits.text.trim()),
          attendanceRequired: int.parse(_required.text.trim()),
          excusedCounts: _excusedCounts,
          officialPoints: widget.subject?.officialPoints,
        ),
      }, id: widget.subject?.id),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: widget.subject == null ? 'New subject' : 'Edit subject',
      saveLabel: 'Save subject',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Subject name'),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Enter a name.' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _code,
                    decoration: const InputDecoration(
                      labelText: 'Code (optional)',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _credits,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Credit hours',
                    ),
                    validator: (v) {
                      final n = double.tryParse(v?.trim() ?? '');
                      return n == null || n < 0 ? 'Enter credits.' : null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _semester,
              decoration: const InputDecoration(
                labelText: 'Semester',
                hintText: 'e.g. Fall 2026',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _instructor,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Instructor (optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _required,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Required attendance %',
              ),
              validator: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                return n == null || n < 0 || n > 100 ? 'Enter 0 to 100.' : null;
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Excused absences count as sessions'),
              subtitle: const Text('Follow your institution\'s rule.'),
              value: _excusedCounts,
              onChanged: (v) => setState(() => _excusedCounts = v),
            ),
          ],
        ),
      ),
    );
  }
}

class SubjectDetailScreen extends StatefulWidget {
  const SubjectDetailScreen({
    required this.appState,
    required this.subjectId,
    super.key,
  });

  final AppState appState;
  final String subjectId;

  @override
  State<SubjectDetailScreen> createState() => _SubjectDetailScreenState();
}

class _SubjectDetailScreenState extends State<SubjectDetailScreen> {
  final _target = TextEditingController(text: '80');
  DateTime _day = DateTime.now();

  AppState get appState => widget.appState;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _mark(
    Subject subject,
    AttendanceStatus status,
    List<LifeDoc> records,
  ) async {
    final key = dayKey(_day);
    // One record per subject per day: marking again corrects it.
    final existing = records
        .where((r) => r.str('subjectId') == subject.id && r.str('day') == key)
        .firstOrNull;
    await appState.putDoc(Collections.attendance, {
      'subjectId': subject.id,
      'day': key,
      'status': status.name,
    }, id: existing?.id);
    if (!mounted) return;
    showSnack(
      context,
      'Marked ${status.name} for ${DateFormat('d MMM').format(_day)}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final doc = appState.docById(widget.subjectId);
        if (doc == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Subject deleted.')),
          );
        }
        final subject = Subject(doc);
        final records = appState.docs(Collections.attendance);
        final mine =
            records.where((r) => r.str('subjectId') == subject.id).toList()
              ..sort((a, b) => b.text('day').compareTo(a.text('day')));
        final summary = summarizeAttendance(subject, records);
        final assessmentDocs = appState.docs(Collections.assessments);
        final assessments = assessmentDocs
            .map(Assessment.new)
            .where((a) => a.subjectId == subject.id)
            .toList();
        final result = subjectResult(subject.id, assessmentDocs);
        final scale = _scale(appState);
        final target = double.tryParse(_target.text.trim());
        final needed = target == null
            ? null
            : result.requiredAverageFor(target);
        final current = result.currentPercent;
        final grade = current == null ? null : gradeFor(current, scale);

        String attendanceAdvice() {
          if (summary.percent == null) return 'No attendance recorded yet.';
          if (summary.mustAttend == -1) {
            return 'A ${summary.required}% requirement cannot be restored by future attendance alone.';
          }
          if (summary.mustAttend != null) {
            return 'Attend the next ${summary.mustAttend} classes to reach ${summary.required}%.';
          }
          return 'You can miss ${summary.canMiss} more class(es) and stay at or above ${summary.required}%.';
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(subject.name),
            actions: [
              IconButton(
                tooltip: 'Edit',
                onPressed: () => pushPage(
                  context,
                  SubjectForm(appState: appState, subject: subject),
                ),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () async {
                  if (await confirmAction(
                    context,
                    title: 'Delete ${subject.name}?',
                    message: 'Its attendance and marks are deleted too.',
                  )) {
                    for (final r in mine) {
                      await appState.repository.deleteDocument(r.id);
                    }
                    for (final a in assessments) {
                      await appState.repository.deleteDocument(a.id);
                    }
                    await appState.deleteDoc(subject.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          body: LifeOSPage(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
            children: [
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Attendance',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (summary.percent != null)
                        ProgressRow(
                          label:
                              '${summary.attended} of ${summary.eligible} eligible sessions',
                          fraction: summary.percent! / 100,
                          trailing: '${_fmt(summary.percent!)}%',
                          color: summary.belowRequirement
                              ? LifeOSColors.coral
                              : LifeOSColors.mint,
                        ),
                      Text(attendanceAdvice()),
                      Text(
                        '${summary.absent} absent · ${summary.excused} excused · '
                        '${summary.cancelled} cancelled',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Divider(height: 24),
                      DateField(
                        label: 'Class date',
                        date: _day,
                        onChanged: (d) => setState(() => _day = d),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final status in AttendanceStatus.values)
                            OutlinedButton(
                              onPressed: () => _mark(subject, status, records),
                              child: Text(switch (status) {
                                AttendanceStatus.attended => 'Attended',
                                AttendanceStatus.absent => 'Absent',
                                AttendanceStatus.excused => 'Excused',
                                AttendanceStatus.cancelled => 'Cancelled',
                              }),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SectionHeader(
                'Marks',
                action: 'Add',
                onAction: () => pushPage(
                  context,
                  AssessmentForm(appState: appState, subjectId: subject.id),
                ),
              ),
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        current == null
                            ? 'No graded work yet.'
                            : 'Current standing ${_fmt(current)}%'
                                  '${grade == null ? '' : ' · ${grade.grade} (${_fmt(grade.points, 2)})'}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        result.weightsComplete
                            ? '${_fmt(result.gradedWeight)}% of the final result graded.'
                            : 'Assessment weights add up to ${_fmt(result.totalWeight)}%, not 100%. '
                                  'A final grade cannot be estimated until they do.',
                      ),
                      if (subject.officialPoints != null)
                        Text(
                          'Official grade points: ${_fmt(subject.officialPoints!, 2)}',
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: TextField(
                              controller: _target,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Target %',
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              needed == null
                                  ? 'Target calculator needs complete weights and ungraded work remaining.'
                                  : needed > 100
                                  ? 'Not reachable: would need ${_fmt(needed)}% on the remaining ${_fmt(result.remainingWeight)}%.'
                                  : needed <= 0
                                  ? 'Already secured on graded work.'
                                  : 'Average ${_fmt(needed)}% needed on the remaining ${_fmt(result.remainingWeight)}%.',
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () => _officialPoints(subject),
                        child: Text(
                          subject.officialPoints == null
                              ? 'Enter official grade points'
                              : 'Change official grade points',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (assessments.isNotEmpty)
                GlassCard(
                  child: Column(
                    children: [
                      for (final a in assessments)
                        ListTile(
                          title: Text(a.title),
                          subtitle: Text(
                            '${a.category} · weight ${_fmt(a.weight)}%',
                          ),
                          trailing: Text(
                            a.isGraded
                                ? '${_fmt(a.earned!)}/${_fmt(a.max)}'
                                : 'Ungraded',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          onTap: () => pushPage(
                            context,
                            AssessmentForm(
                              appState: appState,
                              subjectId: subject.id,
                              assessment: a,
                            ),
                          ),
                          onLongPress: () async {
                            if (await confirmAction(
                              context,
                              title: 'Delete ${a.title}?',
                              message: 'These marks are removed.',
                            )) {
                              await appState.deleteDoc(a.id);
                            }
                          },
                        ),
                    ],
                  ),
                ),
              if (mine.isNotEmpty) ...[
                const SectionHeader('Attendance history'),
                GlassCard(
                  child: Column(
                    children: [
                      for (final record in mine.take(60))
                        ListTile(
                          dense: true,
                          title: Text(
                            DateFormat('EEE, d MMM yyyy')
                                .format(DateTime.parse(record.text('day'))),
                          ),
                          trailing: StatusPill(record.text('status')),
                          onLongPress: () async {
                            if (await confirmAction(
                              context,
                              title: 'Remove this session?',
                              message: 'It will no longer count.',
                            )) {
                              await appState.deleteDoc(record.id);
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _officialPoints(Subject subject) async {
    final value = await showDialog<String>(
      context: context,
      builder: (context) => ControllerScope(
        initialTexts: [
          subject.officialPoints == null
              ? ''
              : _fmt(subject.officialPoints!, 2),
        ],
        builder: (context, controllers) {
          final controller = controllers[0];
          return AlertDialog(
            title: const Text('Official grade points'),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                helperText: 'Leave empty to use the estimate',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, controller.text.trim()),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (value == null) return;
    await appState.putDoc(Collections.subjects, {
      ...subject.doc.data,
      'officialPoints': double.tryParse(value),
    }, id: subject.id);
  }
}

class AssessmentForm extends StatefulWidget {
  const AssessmentForm({
    required this.appState,
    required this.subjectId,
    super.key,
    this.assessment,
  });

  final AppState appState;
  final String subjectId;
  final Assessment? assessment;

  @override
  State<AssessmentForm> createState() => _AssessmentFormState();
}

class _AssessmentFormState extends State<AssessmentForm> {
  static const _categories = [
    'Quiz',
    'Assignment',
    'Midterm',
    'Final',
    'Project',
    'Lab',
    'Presentation',
    'Other',
  ];
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.assessment?.title);
  late final _earned = TextEditingController(
    text: widget.assessment?.earned == null
        ? ''
        : _fmt(widget.assessment!.earned!),
  );
  late final _max = TextEditingController(
    text: widget.assessment == null ? '' : _fmt(widget.assessment!.max),
  );
  late final _weight = TextEditingController(
    text: widget.assessment == null ? '' : _fmt(widget.assessment!.weight),
  );
  late String _category = widget.assessment?.category ?? 'Quiz';
  late DateTime? _date = widget.assessment?.date ?? DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _earned, _max, _weight]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => widget.appState.putDoc(
        Collections.assessments,
        Assessment.toData(
          subjectId: widget.subjectId,
          title: _title.text,
          category: _category,
          earned: _earned.text.trim().isEmpty
              ? null
              : double.parse(_earned.text.trim()),
          max: double.parse(_max.text.trim()),
          weight: double.parse(_weight.text.trim()),
          date: _date,
        ),
        id: widget.assessment?.id,
      ),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _saving = false);
    }
  }

  String? _number(String? v, {bool optional = false}) {
    final text = v?.trim() ?? '';
    if (text.isEmpty) return optional ? null : 'Required.';
    final n = double.tryParse(text);
    return n == null || n < 0 ? 'Enter a number.' : null;
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: widget.assessment == null ? 'Add marks' : 'Edit marks',
      saveLabel: 'Save',
      saving: _saving,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'e.g. Quiz 2',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Enter a title.' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in _categories)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _category = v!),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _earned,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Earned',
                      helperText: 'Empty = ungraded',
                    ),
                    validator: (v) => _number(v, optional: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _max,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Out of'),
                    validator: _number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _weight,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Weight in final result (%)',
              ),
              validator: _number,
            ),
            const SizedBox(height: 12),
            DateField(
              label: 'Date',
              date: _date,
              onChanged: (d) => setState(() => _date = d),
              onClear: () => setState(() => _date = null),
            ),
          ],
        ),
      ),
    );
  }
}

/// User-entered grade boundaries. Nothing is pre-filled: scales differ.
class GradeScaleScreen extends StatefulWidget {
  const GradeScaleScreen({required this.appState, super.key});

  final AppState appState;

  @override
  State<GradeScaleScreen> createState() => _GradeScaleScreenState();
}

class _GradeScaleScreenState extends State<GradeScaleScreen> {
  late final List<List<TextEditingController>> _rows = [
    for (final b in _scale(widget.appState))
      [
        TextEditingController(text: _fmt(b.minPercent)),
        TextEditingController(text: b.grade),
        TextEditingController(text: _fmt(b.points, 2)),
      ],
  ];

  @override
  void dispose() {
    for (final row in _rows) {
      for (final c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _save() async {
    final boundaries = <GradeBoundary>[];
    for (final row in _rows) {
      final min = double.tryParse(row[0].text.trim());
      final points = double.tryParse(row[2].text.trim());
      final grade = row[1].text.trim();
      if (min == null || points == null || grade.isEmpty) {
        showSnack(
          context,
          'Every row needs a minimum %, a grade and grade points.',
        );
        return;
      }
      boundaries.add(GradeBoundary(min, grade, points));
    }
    final docs = widget.appState.docs(Collections.gradeScale);
    await widget.appState.putDoc(Collections.gradeScale, {
      'boundaries': boundaries.map((b) => b.toJson()).toList(),
    }, id: docs.isEmpty ? null : docs.first.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: 'Grading scale',
      saveLabel: 'Save scale',
      saving: false,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Copy your institution\'s official boundaries. LifeOS does not '
            'guess a scale, and GPA results stay personal estimates until '
            'official grades are entered.',
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rows[i][0],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'From %'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _rows[i][1],
                      decoration: const InputDecoration(labelText: 'Grade'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _rows[i][2],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Points'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove row',
                    onPressed: () => setState(() => _rows.removeAt(i)),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => setState(
              () => _rows.add([
                TextEditingController(),
                TextEditingController(),
                TextEditingController(),
              ]),
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add boundary'),
          ),
        ],
      ),
    );
  }
}
