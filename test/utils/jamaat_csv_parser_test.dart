import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/utils/jamaat_csv_parser.dart';

void main() {
  test('reads rows without a year and normalizes times', () {
    final result = parseJamaatCsv(
      'Date,Fajr,Dhuhr,Asr,Maghrib,Isha\r\n'
      '15-Jan,5:50,13:15,4:25 PM,17:40,19:45\r\n',
    );
    expect(result.error, isNull);
    expect(result.failures, isEmpty);
    expect(result.timesByDay, {
      '01-15': {
        'fajr': '05:50',
        'dhuhr': '13:15',
        'asr': '16:25',
        'maghrib': '17:40',
        'isha': '19:45',
      },
    });
    expect(result.missingDays, 364);
  });

  test('ignores the year and keeps the last row for a repeated day', () {
    final result = parseJamaatCsv(
      'Date,Fajr\n15-01-2025,5:40\n15-01-2026,5:50\n',
    );
    expect(result.timesByDay, {
      '01-15': {'fajr': '05:50'},
    });
    expect(result.duplicateRows, 1);
  });

  test('sunset becomes Maghrib three minutes later', () {
    final result = parseJamaatCsv('Date,Sunset\n15-01,17:58\n');
    expect(result.timesByDay['01-15'], {'maghrib': '18:01'});
  });

  test('reports bad rows with their line number and imports the rest', () {
    final result = parseJamaatCsv(
      'Date,Fajr,Isha\n31-02,5:50,19:45\n15-01,5:50,25:00\n16-01,5:50,-\n17-01,,\n',
    );
    expect(result.timesByDay, {
      '01-16': {'fajr': '05:50'},
    });
    expect(result.skippedRows, 1);
    expect(result.failures.map((f) => (f.line, f.problem, f.value)), [
      (2, JamaatCsvRowProblem.invalidDate, '31-02'),
      (3, JamaatCsvRowProblem.invalidTime, '25:00'),
    ]);
  });

  test('rejects unusable files', () {
    expect(parseJamaatCsv('Date,Fajr').error, JamaatCsvError.tooShort);
    expect(
      parseJamaatCsv('Day,Fajr\n15-01,5:50\n').error,
      JamaatCsvError.missingDateColumn,
    );
  });
}
