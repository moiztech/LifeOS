import 'package:intl/intl.dart';

class Money {
  const Money._();

  static int parseMinor(String input, {int fractionDigits = 2}) {
    final normalized = input.replaceAll(',', '').trim();
    if (normalized.isEmpty) {
      throw const FormatException('Enter an amount.');
    }
    final value = num.tryParse(normalized);
    if (value == null || !value.isFinite || value <= 0) {
      throw const FormatException('Enter a valid positive amount.');
    }
    final factor = _pow10(fractionDigits);
    return (value * factor).round();
  }

  static String format(
    int minor, {
    String currency = 'PKR',
    int fractionDigits = 2,
  }) {
    final factor = _pow10(fractionDigits);
    final value = minor / factor;
    final symbol = switch (currency.toUpperCase()) {
      'PKR' => 'Rs.',
      'USD' => r'$',
      'EUR' => 'EUR',
      'GBP' => 'GBP',
      _ => currency.toUpperCase(),
    };
    final formatted = NumberFormat.currency(
      symbol: '',
      decimalDigits: fractionDigits,
    ).format(value).trim();
    return '$symbol $formatted';
  }

  static int _pow10(int exponent) {
    var result = 1;
    for (var index = 0; index < exponent; index++) {
      result *= 10;
    }
    return result;
  }
}
