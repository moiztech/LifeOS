import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/utils/recurrence.dart';

void main() {
  test('monthly recurrence keeps the original day after a short month', () {
    final anchor = DateTime(2027, 1, 31, 9);
    expect(
      nextMonthlyOccurrence(anchor, DateTime(2027, 1, 31, 10)),
      DateTime(2027, 2, 28, 9),
    );
    expect(
      nextMonthlyOccurrence(anchor, DateTime(2027, 2, 28, 10)),
      DateTime(2027, 3, 31, 9),
    );
  });

  test('monthly recurrence uses February 29 in a leap year', () {
    final anchor = DateTime(2028, 1, 31, 9);
    expect(
      nextMonthlyOccurrence(anchor, DateTime(2028, 1, 31, 10)),
      DateTime(2028, 2, 29, 9),
    );
  });
}
