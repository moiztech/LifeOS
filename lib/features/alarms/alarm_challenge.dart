import 'dart:math';

/// How an alarm is turned off.
enum AlarmChallenge {
  none('Tap to stop'),
  math('Solve maths'),
  scan('Scan a code');

  const AlarmChallenge(this.label);

  final String label;

  static AlarmChallenge parse(String? value) => AlarmChallenge.values
      .firstWhere((c) => c.name == value, orElse: () => AlarmChallenge.none);
}

enum MathDifficulty {
  easy('Easy', '7 + 8'),
  medium('Medium', '47 + 38'),
  hard('Hard', '43 × 7'),
  extreme('Extreme', '(48 + 27) × 6');

  const MathDifficulty(this.label, this.example);

  final String label;
  final String example;

  static MathDifficulty parse(String? value) => MathDifficulty.values
      .firstWhere((d) => d.name == value, orElse: () => MathDifficulty.medium);
}

enum MathOp {
  add('+'),
  subtract('−'),
  multiply('×'),
  divide('÷');

  const MathOp(this.symbol);

  final String symbol;

  bool get isAdditive => this == add || this == subtract;

  static List<MathOp> parseAll(List<Object?> values) {
    final ops = [
      for (final op in MathOp.values)
        if (values.contains(op.name)) op,
    ];
    return ops.isEmpty ? MathOp.values : ops;
  }
}

/// A question whose answer is always a whole number of zero or more, so the
/// ring screen needs only a digit keypad.
class MathQuestion {
  const MathQuestion(this.prompt, this.answer);

  final String prompt;
  final int answer;

  @override
  String toString() => '$prompt = $answer';
}

/// Generates alarm maths questions. Subtraction never goes below zero and
/// division is always exact.
class MathQuestionGenerator {
  MathQuestionGenerator({
    required this.difficulty,
    List<MathOp> ops = MathOp.values,
    Random? random,
  }) : ops = ops.isEmpty ? MathOp.values : ops,
       _random = random ?? Random();

  final MathDifficulty difficulty;
  final List<MathOp> ops;
  final Random _random;
  MathQuestion? _last;

  int _between(int min, int max) => min + _random.nextInt(max - min + 1);

  MathOp _pickOp() => ops[_random.nextInt(ops.length)];

  /// A new question, never the same prompt twice in a row.
  MathQuestion next() {
    for (var attempt = 0; attempt < 8; attempt++) {
      final question = difficulty == MathDifficulty.extreme
          ? _twoStep()
          : _single(_pickOp(), difficulty);
      if (question.prompt != _last?.prompt) return _last = question;
    }
    return _last = _single(_pickOp(), difficulty);
  }

  MathQuestion _single(MathOp op, MathDifficulty level) {
    final (a, b) = switch ((op, level)) {
      (MathOp.add, MathDifficulty.easy) => (_between(2, 20), _between(2, 20)),
      (MathOp.add, MathDifficulty.medium) => (
        _between(12, 99),
        _between(12, 99),
      ),
      (MathOp.add, _) => (_between(120, 999), _between(120, 999)),
      (MathOp.subtract, MathDifficulty.easy) => _minus(6, 20, 2),
      (MathOp.subtract, MathDifficulty.medium) => _minus(30, 99, 11),
      (MathOp.subtract, _) => _minus(300, 999, 101),
      (MathOp.multiply, MathDifficulty.easy) => (
        _between(2, 9),
        _between(2, 9),
      ),
      (MathOp.multiply, MathDifficulty.medium) => (
        _between(3, 12),
        _between(11, 30),
      ),
      (MathOp.multiply, _) => (_between(12, 99), _between(3, 12)),
      (MathOp.divide, MathDifficulty.easy) => _divide(2, 9, 2, 9),
      (MathOp.divide, MathDifficulty.medium) => _divide(3, 12, 4, 20),
      (MathOp.divide, _) => _divide(6, 15, 12, 60),
    };
    return MathQuestion('$a ${op.symbol} $b', _apply(op, a, b));
  }

  (int, int) _minus(int minA, int maxA, int minB) {
    final a = _between(minA, maxA);
    return (a, _between(minB, a - 1));
  }

  (int, int) _divide(int minDivisor, int maxDivisor, int minQ, int maxQ) {
    final divisor = _between(minDivisor, maxDivisor);
    return (divisor * _between(minQ, maxQ), divisor);
  }

  static int _apply(MathOp op, int a, int b) => switch (op) {
    MathOp.add => a + b,
    MathOp.subtract => a - b,
    MathOp.multiply => a * b,
    MathOp.divide => a ~/ b,
  };

  /// Extreme: a medium question followed by a second operation, for example
  /// `(48 + 27) × 6` or `14 × 23 − 180`.
  MathQuestion _twoStep() {
    final first = _pickOp();
    final base = _single(first, MathDifficulty.medium);
    final x = base.answer;
    var second = _pickOp();
    int operand;
    switch (second) {
      case MathOp.add:
        operand = _between(100, 999);
      case MathOp.subtract:
        if (x < 2) {
          second = MathOp.add;
          operand = _between(100, 999);
        } else {
          operand = _between(1, x - 1);
        }
      case MathOp.multiply:
        operand = _between(3, 9);
      case MathOp.divide:
        final divisors = [
          for (var d = 2; d <= 12; d++)
            if (x % d == 0 && x ~/ d > 1) d,
        ];
        if (divisors.isEmpty) {
          second = MathOp.multiply;
          operand = _between(3, 9);
        } else {
          operand = divisors[_random.nextInt(divisors.length)];
        }
    }
    // Left to right is the true order unless an addition or subtraction is
    // followed by multiplication or division.
    final needsBrackets = first.isAdditive && !second.isAdditive;
    final left = needsBrackets ? '(${base.prompt})' : base.prompt;
    return MathQuestion(
      '$left ${second.symbol} $operand',
      _apply(second, x, operand),
    );
  }
}
