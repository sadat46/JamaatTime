/// Jamaat timetables repeat every year, so they are keyed by `MM-DD` alone.
library;

const String jamaatLeapDayKey = '02-29';

/// Most timetables have no 29 February row; that day follows the 28th.
const String jamaatLeapDayFallbackKey = '02-28';

const List<String> _monthNames = [
  'jan',
  'feb',
  'mar',
  'apr',
  'may',
  'jun',
  'jul',
  'aug',
  'sep',
  'oct',
  'nov',
  'dec',
];

String jamaatDayKey(DateTime date) => _key(date.month, date.day);

/// Every day key of the year in order, 29 February included.
List<String> allJamaatDayKeys() => [
  for (var month = 1; month <= 12; month++)
    for (var day = 1; day <= _daysInMonth(month); day++) _key(month, day),
];

/// Parses a timetable date to its day key, ignoring any year.
///
/// Numeric dates are day-first (`15-01`, `15/1`, `15-01-2026`) unless they
/// start with a four-digit year (`2026-01-15`). Named months (`15-Jan`,
/// `Jan-15`) are accepted because Excel rewrites yearless dates that way.
/// Returns null for anything else, including impossible dates like `31-02`.
String? parseJamaatDayKey(String raw) {
  final parts = raw
      .trim()
      .split(RegExp(r'[/\-\s]+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.length != 2 && parts.length != 3) return null;

  final String dayPart;
  final String monthPart;
  if (parts.length == 3 && RegExp(r'^\d{4}$').hasMatch(parts[0])) {
    monthPart = parts[1];
    dayPart = parts[2];
  } else {
    if (parts.length == 3 && !RegExp(r'^(\d{2}|\d{4})$').hasMatch(parts[2])) {
      return null;
    }
    final monthFirst = _parseMonthName(parts[0]) != null;
    dayPart = monthFirst ? parts[1] : parts[0];
    monthPart = monthFirst ? parts[0] : parts[1];
  }

  final month = _parseMonthName(monthPart) ?? _parseShortInt(monthPart);
  final day = _parseShortInt(dayPart);
  if (month == null || day == null) return null;
  if (month < 1 || month > 12) return null;
  if (day < 1 || day > _daysInMonth(month)) return null;
  return _key(month, day);
}

int? _parseShortInt(String value) =>
    RegExp(r'^\d{1,2}$').hasMatch(value) ? int.parse(value) : null;

int? _parseMonthName(String value) {
  if (!RegExp(r'^[A-Za-z]{3,9}$').hasMatch(value)) return null;
  final index = _monthNames.indexOf(value.substring(0, 3).toLowerCase());
  return index < 0 ? null : index + 1;
}

// 2000 is a leap year, so 29 February counts as a valid day.
int _daysInMonth(int month) => DateTime(2000, month + 1, 0).day;

String _key(int month, int day) =>
    '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
