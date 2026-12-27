import 'package:csv/csv.dart';

import '../services/local_jamaat_service.dart';
import 'jamaat_day_key.dart';

enum JamaatCsvError { tooShort, missingDateColumn }

enum JamaatCsvRowProblem { invalidDate, invalidTime }

class JamaatCsvRowFailure {
  const JamaatCsvRowFailure({
    required this.line,
    required this.problem,
    required this.value,
  });

  /// Line number as a spreadsheet shows it (the header is line 1).
  final int line;
  final JamaatCsvRowProblem problem;
  final String value;
}

class JamaatCsvResult {
  const JamaatCsvResult({
    this.error,
    this.timesByDay = const {},
    this.failures = const [],
    this.skippedRows = 0,
    this.duplicateRows = 0,
  });

  /// Set when the file as a whole is unusable; everything else is then empty.
  final JamaatCsvError? error;

  /// `MM-DD` → prayer → `HH:mm`.
  final Map<String, Map<String, String>> timesByDay;
  final List<JamaatCsvRowFailure> failures;

  /// Rows without a date or without any time.
  final int skippedRows;

  /// Rows for a day that already appeared; the last one wins.
  final int duplicateRows;

  /// Days of the year the file has no times for. 29 February is not counted
  /// because it falls back to the 28th.
  int get missingDays => allJamaatDayKeys()
      .where((day) => day != jamaatLeapDayKey && !timesByDay.containsKey(day))
      .length;
}

const int _sunsetToMaghribMinutes = 3;

/// Parses an admin timetable CSV. Any year in the Date column is ignored.
JamaatCsvResult parseJamaatCsv(String raw) {
  final rows = const CsvToListConverter(
    shouldParseNumbers: false,
    eol: '\n',
  ).convert(raw.replaceAll('\r\n', '\n'));
  if (rows.length < 2) {
    return const JamaatCsvResult(error: JamaatCsvError.tooShort);
  }

  final columns = <String, int>{};
  for (var i = 0; i < rows.first.length; i++) {
    final name = _columnName(rows.first[i].toString().toLowerCase());
    if (name != null) columns[name] = i;
  }
  if (!columns.containsKey('date')) {
    return const JamaatCsvResult(error: JamaatCsvError.missingDateColumn);
  }

  final timesByDay = <String, Map<String, String>>{};
  final failures = <JamaatCsvRowFailure>[];
  var skipped = 0;
  var duplicates = 0;

  for (var i = 1; i < rows.length; i++) {
    final row = rows[i];
    String cell(String column) {
      final index = columns[column];
      if (index == null || index >= row.length) return '';
      final value = row[index]?.toString().trim() ?? '';
      return value == '-' ? '' : value;
    }

    final date = cell('date');
    final rawTimes = {
      for (final prayer in const ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'])
        if (cell(prayer).isNotEmpty) prayer: cell(prayer),
    };
    final sunset = cell('sunset');
    if (sunset.isNotEmpty) rawTimes['maghrib'] = sunset;

    if (date.isEmpty || rawTimes.isEmpty) {
      skipped++;
      continue;
    }

    final dayKey = parseJamaatDayKey(date);
    if (dayKey == null) {
      failures.add(
        JamaatCsvRowFailure(
          line: i + 1,
          problem: JamaatCsvRowProblem.invalidDate,
          value: date,
        ),
      );
      continue;
    }

    final times = <String, String>{};
    String? badTime;
    for (final entry in rawTimes.entries) {
      final time = LocalJamaatService.parseTimeInput(entry.value);
      if (time == null) {
        badTime = entry.value;
        break;
      }
      times[entry.key] = entry.key == 'maghrib' && sunset.isNotEmpty
          ? _addMinutes(time, _sunsetToMaghribMinutes)
          : time;
    }
    if (badTime != null) {
      failures.add(
        JamaatCsvRowFailure(
          line: i + 1,
          problem: JamaatCsvRowProblem.invalidTime,
          value: badTime,
        ),
      );
      continue;
    }

    if (timesByDay.containsKey(dayKey)) duplicates++;
    timesByDay[dayKey] = times;
  }

  return JamaatCsvResult(
    timesByDay: timesByDay,
    failures: failures,
    skippedRows: skipped,
    duplicateRows: duplicates,
  );
}

String? _columnName(String header) {
  if (header.contains('date')) return 'date';
  if (header.contains('fajr')) return 'fajr';
  if (header.contains('dhuhr') || header.contains('zuhr')) return 'dhuhr';
  if (header.contains('asr')) return 'asr';
  if (header.contains('maghrib') || header.contains('magrib')) return 'maghrib';
  if (header.contains('sunset')) return 'sunset';
  if (header.contains('isha')) return 'isha';
  return null;
}

String _addMinutes(String time, int minutes) {
  final parts = time.split(':');
  final total =
      (int.parse(parts[0]) * 60 + int.parse(parts[1]) + minutes) % (24 * 60);
  return '${(total ~/ 60).toString().padLeft(2, '0')}:'
      '${(total % 60).toString().padLeft(2, '0')}';
}
