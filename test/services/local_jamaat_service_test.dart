import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/services/local_jamaat_service.dart';
import 'package:jamaat_time/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sampleCsv = '''Date,Fajr,Dhuhr,Asr,Isha
1/1/2026,5:50,13:15,16:25,19:45
13-01-2026,5:50,13:15,16:25,19:45
24-05-2026,4:50,13:15,16:35,8:30 PM
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // SettingsService holds on to its first preferences instance, so resetting
    // the mock alone leaks overrides from one test into the next.
    await SettingsService().setLocalJamaatOverridesRaw(null);
  });

  LocalJamaatService buildService(String csv) {
    return LocalJamaatService.forTesting(
      assetLoader: () async => csv,
    );
  }

  group('CSV parsing', () {
    test('parses slash-formatted date (D/M/YYYY)', () async {
      final service = buildService(_sampleCsv);
      final times = await service.getCsvDefaultForDate(DateTime(2026, 1, 1));
      expect(times, isNotNull);
      expect(times!.fajr, '05:50');
      expect(times.dhuhr, '13:15');
      expect(times.asr, '16:25');
      expect(times.isha, '19:45');
    });

    test('parses dash-formatted date (DD-MM-YYYY)', () async {
      final service = buildService(_sampleCsv);
      final times = await service.getCsvDefaultForDate(DateTime(2026, 1, 13));
      expect(times, isNotNull);
      expect(times!.fajr, '05:50');
    });

    test('accepts 12-hour AM/PM input in CSV cells', () async {
      final service = buildService(_sampleCsv);
      final times = await service.getCsvDefaultForDate(DateTime(2026, 5, 24));
      expect(times, isNotNull);
      expect(times!.isha, '20:30',
          reason: '8:30 PM should normalize to 24-hour 20:30');
    });

    test('returns null for dates not in the CSV', () async {
      final service = buildService(_sampleCsv);
      final times = await service.getCsvDefaultForDate(DateTime(2099, 1, 2));
      expect(times, isNull);
    });

    test('a CSV day applies in every year', () async {
      final service = buildService(_sampleCsv);
      for (final year in [2026, 2027, 2099]) {
        final times = await service.getCsvDefaultForDate(DateTime(year, 1, 13));
        expect(times?.isha, '19:45', reason: 'year $year');
      }
    });

    test('accepts dates without a year', () async {
      final service = buildService(
        'Date,Fajr,Dhuhr,Asr,Isha\n15-Jan,5:50,13:15,16:25,19:45\n',
      );
      final times = await service.getCsvDefaultForDate(DateTime(2027, 1, 15));
      expect(times?.fajr, '05:50');
    });

    test('the bundled timetable covers every day of a leap year', () async {
      final service = LocalJamaatService();
      for (
        var date = DateTime(2028);
        date.year == 2028;
        date = DateTime(date.year, date.month, date.day + 1)
      ) {
        expect(
          await service.getEffectiveTimesForDate(date),
          isNotNull,
          reason: '$date',
        );
      }
    });
  });

  group('Effective time resolution', () {
    test('falls back to CSV default when no override exists', () async {
      final service = buildService(_sampleCsv);
      final times =
          await service.getEffectiveTimesForDate(DateTime(2026, 1, 1));
      expect(times!.fajr, '05:50');
    });

    test('override wins over CSV default for the same date', () async {
      final service = buildService(_sampleCsv);
      await service.setOverrideForDate(
        DateTime(2026, 1, 1),
        const LocalJamaatTimes(
          fajr: '06:00',
          dhuhr: '13:30',
          asr: '17:00',
          isha: '20:00',
        ),
      );
      final times =
          await service.getEffectiveTimesForDate(DateTime(2026, 1, 1));
      expect(times!.fajr, '06:00');
      expect(times.dhuhr, '13:30');
      expect(times.asr, '17:00');
      expect(times.isha, '20:00');
    });

    test('clearing an override restores the CSV default', () async {
      final service = buildService(_sampleCsv);
      await service.setOverrideForDate(
        DateTime(2026, 1, 1),
        const LocalJamaatTimes(
          fajr: '06:00',
          dhuhr: '13:30',
          asr: '17:00',
          isha: '20:00',
        ),
      );
      await service.clearOverrideForDate(DateTime(2026, 1, 1));
      final times =
          await service.getEffectiveTimesForDate(DateTime(2026, 1, 1));
      expect(times!.fajr, '05:50');
    });

    test('override on a date without a CSV default still resolves', () async {
      final service = buildService(_sampleCsv);
      await service.setOverrideForDate(
        DateTime(2099, 6, 15),
        const LocalJamaatTimes(
          fajr: '04:30',
          dhuhr: '12:30',
          asr: '15:30',
          isha: '20:30',
        ),
      );
      final times =
          await service.getEffectiveTimesForDate(DateTime(2099, 6, 15));
      expect(times!.fajr, '04:30');
    });
  });

  group('Every-year overrides', () {
    LocalJamaatTimes withFajr(String fajr) => LocalJamaatTimes(
      fajr: fajr,
      dhuhr: '13:30',
      asr: '17:00',
      isha: '20:00',
    );

    Future<void> storeOverrides(Map<String, String> fajrByKey) {
      return SettingsService().setLocalJamaatOverridesRaw(
        jsonEncode({
          for (final entry in fajrByKey.entries)
            entry.key: withFajr(entry.value).toJson(),
        }),
      );
    }

    test('an override applies in later years', () async {
      final service = buildService(_sampleCsv);
      await service.setOverrideForDate(DateTime(2026, 1, 1), withFajr('06:00'));
      final times =
          await service.getEffectiveTimesForDate(DateTime(2027, 1, 1));
      expect(times!.fajr, '06:00');
    });

    test('old dated overrides still load and the newest year wins', () async {
      await storeOverrides({'2027-01-01': '06:27', '2026-01-01': '06:26'});
      final service = buildService(_sampleCsv);
      final times =
          await service.getEffectiveTimesForDate(DateTime(2028, 1, 1));
      expect(times!.fajr, '06:27');
    });

    test('a yearless override beats an old dated one', () async {
      await storeOverrides({'01-01': '06:00', '2027-01-01': '06:27'});
      final service = buildService(_sampleCsv);
      final times =
          await service.getEffectiveTimesForDate(DateTime(2028, 1, 1));
      expect(times!.fajr, '06:00');
    });

    test('clearing removes old dated overrides for that day', () async {
      await storeOverrides({'2027-01-01': '06:27', '2026-01-01': '06:26'});
      final service = buildService(_sampleCsv);
      await service.clearOverrideForDate(DateTime(2028, 1, 1));
      final times =
          await service.getEffectiveTimesForDate(DateTime(2026, 1, 1));
      expect(times!.fajr, '05:50');
    });

    test('29 February follows the 28th, including its override', () async {
      final service = buildService(
        'Date,Fajr,Dhuhr,Asr,Isha\n28-02,5:40,13:15,16:40,19:45\n',
      );
      final leapDay = DateTime(2028, 2, 29);
      expect(
        (await service.getEffectiveTimesForDate(leapDay))!.fajr,
        '05:40',
      );
      await service.setOverrideForDate(DateTime(2028, 2, 28), withFajr('05:30'));
      expect(
        (await service.getEffectiveTimesForDate(leapDay))!.fajr,
        '05:30',
      );
    });
  });

  group('Time input parser', () {
    test('accepts 24-hour HH:mm and H:mm', () {
      expect(LocalJamaatService.parseTimeInput('05:50'), '05:50');
      expect(LocalJamaatService.parseTimeInput('5:50'), '05:50');
      expect(LocalJamaatService.parseTimeInput('13:15'), '13:15');
      expect(LocalJamaatService.parseTimeInput('23:59'), '23:59');
    });

    test('accepts 12-hour with AM/PM markers in either case', () {
      expect(LocalJamaatService.parseTimeInput('5:50 AM'), '05:50');
      expect(LocalJamaatService.parseTimeInput('5:50 am'), '05:50');
      expect(LocalJamaatService.parseTimeInput('1:15 PM'), '13:15');
      expect(LocalJamaatService.parseTimeInput('12:00 AM'), '00:00');
      expect(LocalJamaatService.parseTimeInput('12:00 PM'), '12:00');
    });

    test('rejects out-of-range and garbage inputs', () {
      expect(LocalJamaatService.parseTimeInput(''), isNull);
      expect(LocalJamaatService.parseTimeInput('24:00'), isNull);
      expect(LocalJamaatService.parseTimeInput('12:60'), isNull);
      expect(LocalJamaatService.parseTimeInput('13:15 PM'), isNull,
          reason: '12-hour marker with 13 is invalid');
      expect(LocalJamaatService.parseTimeInput('abc'), isNull);
    });
  });
}
