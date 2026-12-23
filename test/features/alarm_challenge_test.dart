import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/features/alarms/alarm_challenge.dart';
import 'package:lifeos/features/alarms/alarm_logic.dart';
import 'package:lifeos/features/alarms/alarm_ring_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Evaluates a question prompt with normal precedence, failing on inexact
/// division or a negative intermediate result.
int evaluate(String prompt) {
  final tokens = RegExp(r'\d+|[+−×÷()]').allMatches(prompt).map((m) => m[0]!);
  final list = tokens.toList();
  var i = 0;
  late int Function() expr;
  int atom() {
    final token = list[i++];
    if (token == '(') {
      final value = expr();
      expect(list[i++], ')');
      return value;
    }
    return int.parse(token);
  }

  int term() {
    var value = atom();
    while (i < list.length && (list[i] == '×' || list[i] == '÷')) {
      final op = list[i++];
      final right = atom();
      if (op == '×') {
        value *= right;
      } else {
        expect(value % right, 0, reason: '$prompt divides exactly');
        value ~/= right;
      }
    }
    return value;
  }

  expr = () {
    var value = term();
    while (i < list.length && (list[i] == '+' || list[i] == '−')) {
      final op = list[i++];
      final right = term();
      value = op == '+' ? value + right : value - right;
      expect(value, greaterThanOrEqualTo(0), reason: '$prompt stays positive');
    }
    return value;
  };
  final result = expr();
  expect(i, list.length, reason: 'all of "$prompt" was read');
  return result;
}

void main() {
  test('every difficulty gives correct, whole, non-negative answers', () {
    for (final level in MathDifficulty.values) {
      final generator = MathQuestionGenerator(
        difficulty: level,
        random: Random(level.index + 7),
      );
      for (var n = 0; n < 400; n++) {
        final q = generator.next();
        expect(evaluate(q.prompt), q.answer, reason: '$level: $q');
        expect(q.answer, greaterThanOrEqualTo(0));
      }
    }
  });

  test('operations can be limited and difficulty sets the size', () {
    final easyTimes = MathQuestionGenerator(
      difficulty: MathDifficulty.easy,
      ops: const [MathOp.multiply],
      random: Random(1),
    );
    for (var n = 0; n < 100; n++) {
      final q = easyTimes.next();
      expect(q.prompt, contains('×'));
      expect(q.answer, lessThanOrEqualTo(81));
    }
    final hardAdd = MathQuestionGenerator(
      difficulty: MathDifficulty.hard,
      ops: const [MathOp.add],
      random: Random(2),
    );
    for (var n = 0; n < 100; n++) {
      final q = hardAdd.next();
      expect(q.prompt, contains('+'));
      expect(q.answer, greaterThanOrEqualTo(240));
    }
    final extreme = MathQuestionGenerator(
      difficulty: MathDifficulty.extreme,
      random: Random(3),
    );
    for (var n = 0; n < 100; n++) {
      // Two operations in every extreme question.
      final ops = RegExp('[+−×÷]').allMatches(extreme.next().prompt).length;
      expect(ops, 2);
    }
  });

  test('a question never repeats straight away', () {
    final generator = MathQuestionGenerator(
      difficulty: MathDifficulty.easy,
      random: Random(4),
    );
    var last = generator.next();
    for (var n = 0; n < 200; n++) {
      final q = generator.next();
      expect(q.prompt, isNot(last.prompt));
      last = q;
    }
  });

  test('challenge settings are stored and kept when toggled', () {
    final data = Alarm.toData(
      hour: 6,
      minute: 30,
      weekdays: const [1, 2, 3, 4, 5],
      challenge: AlarmChallenge.math,
      mathDifficulty: MathDifficulty.hard,
      mathCount: 5,
      mathOps: const [MathOp.add, MathOp.divide],
    );
    final now = DateTime(2026, 12, 23);
    final alarm = Alarm(
      LifeDoc(
        id: 'a',
        collection: Collections.alarms,
        data: data,
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(alarm.challenge, AlarmChallenge.math);
    expect(alarm.mathDifficulty, MathDifficulty.hard);
    expect(alarm.mathCount, 5);
    expect(alarm.mathOps, [MathOp.add, MathOp.divide]);
    expect(alarm.challengeLabel, '5 hard questions');
    final off = alarm.withEnabled(false);
    expect(off['enabled'], false);
    expect(off['challenge'], 'math');
    expect(off['mathCount'], 5);
    expect(
      () => Alarm.toData(hour: 6, minute: 0, challenge: AlarmChallenge.scan),
      throwsArgumentError,
    );
  });

  testWidgets('the alarm stops only after every question is solved', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final now = DateTime(2026, 12, 23);
    final alarm = Alarm(
      LifeDoc(
        id: 'a',
        collection: Collections.alarms,
        data: Alarm.toData(
          hour: 6,
          minute: 0,
          label: 'Wake up',
          challenge: AlarmChallenge.math,
          mathDifficulty: MathDifficulty.easy,
          mathCount: 2,
        ),
        createdAt: now,
        updatedAt: now,
      ),
    );
    var stopped = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AlarmRingScreen(
          alarm: alarm,
          random: Random(9),
          onStopped: () async => stopped++,
        ),
      ),
    );
    await tester.pump();

    String question() {
      final text = tester.widget<Text>(
        find.byKey(const ValueKey('math-question')),
      );
      return text.data!.replaceAll(' =', '');
    }

    Future<void> answer(int value) async {
      for (final digit in '$value'.split('')) {
        await tester.tap(find.byKey(ValueKey('keypad-$digit')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('keypad-Check answer')));
      await tester.pump(const Duration(milliseconds: 500));
    }

    expect(find.text('Wake up'), findsOneWidget);
    expect(find.text('Question 1 of 2'), findsOneWidget);

    // A wrong answer brings a new question and does not count.
    final first = question();
    await answer(evaluate(first) + 1);
    expect(find.text('Not quite. Try this one.'), findsOneWidget);
    expect(find.text('Question 1 of 2'), findsOneWidget);
    expect(question(), isNot(first));

    await answer(evaluate(question()));
    expect(find.text('Question 2 of 2'), findsOneWidget);
    expect(stopped, 0);
    await answer(evaluate(question()));
    expect(stopped, 1);
    await tester.pump(const Duration(seconds: 1));
  });
}
