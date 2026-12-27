import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/utils/jamaat_day_key.dart';

void main() {
  test('day key ignores the year', () {
    expect(jamaatDayKey(DateTime(2026, 1, 5)), '01-05');
    expect(jamaatDayKey(DateTime(2027, 1, 5)), '01-05');
  });

  test('accepts yearless and dated formats, day first', () {
    const expected = {
      '15-01': '01-15',
      '15/1': '01-15',
      '1/2': '02-01',
      '15-Jan': '01-15',
      '15 January': '01-15',
      'Jan-15': '01-15',
      '15-Jan-26': '01-15',
      '15-01-2026': '01-15',
      '8/1/2025': '01-08',
      '2026-01-15': '01-15',
      ' 29-02 ': '02-29',
    };
    expected.forEach((raw, key) {
      expect(parseJamaatDayKey(raw), key, reason: raw);
    });
  });

  test('rejects impossible and malformed dates', () {
    for (final raw in [
      '',
      '15',
      '31-02',
      '31/4',
      '0-5',
      '01-15',
      '1/13/2025',
      '2026-13-01',
      '15-Foo',
      '15-01-2026-1',
      'abc',
    ]) {
      expect(parseJamaatDayKey(raw), isNull, reason: raw);
    }
  });

  test('lists all 366 days once', () {
    final keys = allJamaatDayKeys();
    expect(keys, hasLength(366));
    expect(keys.toSet(), hasLength(366));
    expect(keys.first, '01-01');
    expect(keys.last, '12-31');
  });
}
