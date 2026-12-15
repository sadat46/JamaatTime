import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/core/timezone_bootstrap.dart';
import 'package:jamaat_time/models/location_config.dart';
import 'package:jamaat_time/models/prayer_location.dart';
import 'package:jamaat_time/services/hijri_date_converter.dart';
import 'package:jamaat_time/services/notifications/notification_ids.dart';
import 'package:jamaat_time/services/notifications/reminders/jamaat_reminder_scheduler.dart';
import 'package:jamaat_time/services/prayer_time_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(ensureTimeZonesInitialized);

  group('Saudi Ramadan Isha follows the calculated date', () {
    final engine = PrayerTimeEngine.instance;
    final makkah = LocationConfig.makkah();
    final coords = Coordinates(makkah.latitude, makkah.longitude);

    DateTime firstRamadanDay(int year) {
      var d = DateTime(year, 1, 1);
      while (!HijriDateConverter.isRamadan(d)) {
        d = d.add(const Duration(days: 1));
      }
      return d;
    }

    Duration ishaAfterMaghrib(DateTime date) {
      final base = engine.getCalculationParametersForConfig(makkah);
      final times = engine.calculatePrayerTimes(
        coordinates: coords,
        date: date,
        parameters: base,
      );
      return times.isha!.difference(times.maghrib!);
    }

    test('120 min on 1 Ramadan, 90 min the day before', () {
      final first = firstRamadanDay(2027);
      final eve = first.subtract(const Duration(days: 1));
      expect(ishaAfterMaghrib(first).inMinutes, closeTo(120, 1));
      expect(ishaAfterMaghrib(eve).inMinutes, closeTo(90, 1));
    });

    test('back to 90 min after Ramadan ends', () {
      var d = firstRamadanDay(2027);
      while (HijriDateConverter.isRamadan(d)) {
        d = d.add(const Duration(days: 1));
      }
      expect(ishaAfterMaghrib(d).inMinutes, closeTo(90, 1));
      expect(
        ishaAfterMaghrib(d.subtract(const Duration(days: 1))).inMinutes,
        closeTo(120, 1),
      );
    });

    test('keeps the Umm al-Qura isha interval and madhab', () {
      final base = engine.getCalculationParametersForConfig(makkah)
        ..madhab = Madhab.hanafi;
      final p = engine.parametersForDate(base, firstRamadanDay(2027));
      expect(p.ishaInterval, 90);
      expect(p.madhab, Madhab.hanafi);
      expect(base.adjustments['isha'] ?? 0, 0);
    });

    test('other methods are passed through untouched', () {
      final dhaka = LocationConfig.bangladeshCantt('Dhaka', 23.81, 90.41);
      final base = engine.getCalculationParametersForConfig(dhaka);
      expect(
        identical(engine.parametersForDate(base, firstRamadanDay(2027)), base),
        isTrue,
      );
    });
  });

  group('Madhab applies outside Bangladesh', () {
    test('Hanafi Asr is later than Shafi Asr in Kuala Lumpur', () {
      final engine = PrayerTimeEngine.instance;
      final kl = LocationConfig.world(
        'Kuala Lumpur',
        3.139,
        101.687,
        timezone: 'Asia/Kuala_Lumpur',
      );
      final coords = Coordinates(kl.latitude, kl.longitude);
      final date = DateTime(2026, 12, 15);
      final shafi = engine.getCalculationParametersForConfig(kl)
        ..madhab = Madhab.shafi;
      final hanafi = engine.getCalculationParametersForConfig(kl)
        ..madhab = Madhab.hanafi;
      final asrShafi = engine
          .calculatePrayerTimes(
            coordinates: coords,
            date: date,
            parameters: shafi,
          )
          .asr!;
      final asrHanafi = engine
          .calculatePrayerTimes(
            coordinates: coords,
            date: date,
            parameters: hanafi,
          )
          .asr!;
      expect(asrHanafi.difference(asrShafi).inMinutes, greaterThan(30));
    });
  });

  group('Saved "UTC" zone is migrated to the phone zone', () {
    PrayerLocation world(String zone, {Country country = Country.other}) =>
        PrayerLocation(
          mode: PrayerLocationMode.gps,
          latitude: 3.139,
          longitude: 101.687,
          locationName: 'Kuala Lumpur',
          timezone: zone,
          country: country,
          calculationMethodType: PrayerCalculationMethodType.muslimWorldLeague,
        );

    Future<SharedPreferences> prefsWith(PrayerLocation loc) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await loc.writeToPrefs(prefs);
      return prefs;
    }

    test('UTC becomes the device zone and is saved', () async {
      final prefs = await prefsWith(world('UTC'));
      final migrated = await PrayerLocation.migrateUnsetZone(
        prefs,
        PrayerLocation.readFromPrefs(prefs),
        () async => 'Asia/Kuala_Lumpur',
      );
      expect(migrated!.timezone, 'Asia/Kuala_Lumpur');
      expect(
        PrayerLocation.readFromPrefs(prefs)!.timezone,
        'Asia/Kuala_Lumpur',
      );
    });

    test('left alone when the phone zone is unknown too', () async {
      final prefs = await prefsWith(world('UTC'));
      final migrated = await PrayerLocation.migrateUnsetZone(
        prefs,
        PrayerLocation.readFromPrefs(prefs),
        () async => 'UTC',
      );
      expect(migrated!.timezone, 'UTC');
    });

    test('real zones and fixed-country locations are not touched', () async {
      var called = false;
      Future<String> resolver() async {
        called = true;
        return 'Asia/Kuala_Lumpur';
      }

      final prefs = await prefsWith(world('Asia/Dubai'));
      final a = await PrayerLocation.migrateUnsetZone(
        prefs,
        PrayerLocation.readFromPrefs(prefs),
        resolver,
      );
      expect(a!.timezone, 'Asia/Dubai');

      final prefs2 = await prefsWith(
        world('Asia/Dhaka', country: Country.bangladesh),
      );
      final b = await PrayerLocation.migrateUnsetZone(
        prefs2,
        PrayerLocation.readFromPrefs(prefs2),
        resolver,
      );
      expect(b!.timezone, 'Asia/Dhaka');
      expect(called, isFalse);
    });
  });

  group('Jamaat HH:mm is read in the location zone', () {
    test('13:30 in Kuala Lumpur is 8 hours earlier than 13:30 UTC', () {
      final kl = tz.getLocation('Asia/Kuala_Lumpur');
      final utc = tz.getLocation('UTC');
      final target = DateTime(2026, 12, 16);
      List<DateTime> build(tz.Location loc) =>
          JamaatReminderScheduler.buildCandidatesForDate(
            {'Dhuhr': '13:30'},
            location: loc,
            now: tz.TZDateTime(loc, 2026, 12, 15, 9),
            targetDate: target,
            idMap: NotificationIds.jamaatMapFor(1),
          ).map((c) => c.scheduledTime.toUtc()).toList();

      final inKl = build(kl);
      final inUtc = build(utc);
      expect(inKl, hasLength(1));
      expect(inUtc.single.difference(inKl.single), const Duration(hours: 8));
    });

    test('Riyadh and Dhaka keep their own offsets', () {
      final target = DateTime(2026, 12, 16);
      DateTime at(String zone) {
        final loc = tz.getLocation(zone);
        return JamaatReminderScheduler.buildCandidatesForDate(
          {'Asr': '15:30'},
          location: loc,
          now: tz.TZDateTime(loc, 2026, 12, 15, 9),
          targetDate: target,
          idMap: NotificationIds.jamaatMapFor(1),
        ).single.scheduledTime.toUtc();
      }

      expect(at('Asia/Riyadh').difference(at('Asia/Dhaka')).inHours, 3);
    });
  });
}
