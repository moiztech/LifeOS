import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/utils/money.dart';

void main() {
  group('Money', () {
    test('parses decimal input into integer minor units', () {
      expect(Money.parseMinor('4,500.25'), 450025);
      expect(Money.parseMinor('2000'), 200000);
    });

    test('rejects zero, negative, and invalid amounts', () {
      expect(() => Money.parseMinor('0'), throwsFormatException);
      expect(() => Money.parseMinor('-1'), throwsFormatException);
      expect(() => Money.parseMinor('hello'), throwsFormatException);
    });

    test('formats PKR without using floating point storage', () {
      expect(Money.format(450000), contains('Rs.'));
      expect(Money.format(450000), contains('4,500.00'));
    });
  });
}
