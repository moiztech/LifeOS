DateTime nextMonthlyOccurrence(DateTime anchor, DateTime after) {
  var year = after.year;
  var month = after.month;
  var candidate = _atAnchorDay(year, month, anchor.day, anchor);
  if (!candidate.isAfter(after)) {
    month += 1;
    if (month == 13) {
      month = 1;
      year += 1;
    }
    candidate = _atAnchorDay(year, month, anchor.day, anchor);
  }
  return candidate;
}

DateTime _atAnchorDay(int year, int month, int anchorDay, DateTime anchor) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(
    year,
    month,
    anchorDay.clamp(1, lastDay),
    anchor.hour,
    anchor.minute,
  );
}

/// Adds [months] to [date], landing on [anchorDay] or the last valid day of
/// the target month. The anchor is kept, so 31 Jan -> 28/29 Feb -> 31 Mar
/// instead of drifting to the 28th (spec 5.6).
DateTime addMonthsAnchored(DateTime date, int months, int anchorDay) {
  final totalMonths = date.year * 12 + (date.month - 1) + months;
  final year = totalMonths ~/ 12;
  final month = totalMonths % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(
    year,
    month,
    anchorDay.clamp(1, lastDay),
    date.hour,
    date.minute,
  );
}

/// The next expected renewal after [current] for a billing [cycle].
/// Returns null for cycles that do not repeat (`one-time`).
DateTime? advanceRenewal(DateTime current, String cycle, int anchorDay) {
  switch (cycle) {
    case 'weekly':
      return DateTime(
        current.year,
        current.month,
        current.day + 7,
        current.hour,
        current.minute,
      );
    case 'monthly':
      return addMonthsAnchored(current, 1, anchorDay);
    case 'quarterly':
      return addMonthsAnchored(current, 3, anchorDay);
    case 'annual':
      // An annual schedule anchored on 29 Feb uses 28 Feb in common years.
      return addMonthsAnchored(current, 12, anchorDay);
    default:
      return null;
  }
}

/// Approximate monthly cost of a fixed recurring price, for planning only.
double? monthlyEquivalent(int priceMinor, String cycle) => switch (cycle) {
  'weekly' => priceMinor * 52 / 12,
  'monthly' => priceMinor.toDouble(),
  'quarterly' => priceMinor / 3,
  'annual' => priceMinor / 12,
  _ => null,
};

/// Date-only key, `yyyy-mm-dd`, in local time. Used for habit and attendance
/// records that belong to a calendar day rather than an instant.
String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
