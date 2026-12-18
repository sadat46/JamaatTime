import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/services/widget_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regression guards for the stale-widget bug and the durability rules added
/// with its fix.
///
/// This file deliberately never calls `initializeDateFormatting`, so it runs in
/// exactly the state a background isolate is in: no MaterialApp, no
/// GlobalMaterialLocalizations, so `intl`'s locale symbols are uninitialized.
///
/// `updateWidgetData` used to throw `LocaleDataException` there — on
/// `DateFormat(pattern, 'en'|'bn')`, before its first `saveWidgetData` — and an
/// empty catch swallowed it. The widget payload was only ever written from the
/// foreground, so the native ring expired ~8 days after the last app open and
/// the widget froze. `flutter test` runs each file in its own isolate, which is
/// why this must stay a separate file from widget_service_test.dart.
void main() {
  late TestDefaultBinaryMessenger messenger;
  late Map<String, Object?> capturedSaves;
  late List<String> writeOrder;
  late Set<String> failingKeys;
  var updateWidgetCalled = false;

  Map<String, DateTime?> timesFor(DateTime day) => {
    'Fajr': DateTime(day.year, day.month, day.day, 5, 0),
    'Sunrise': DateTime(day.year, day.month, day.day, 6, 15),
    'Dhuhr': DateTime(day.year, day.month, day.day, 12, 10),
    'Asr': DateTime(day.year, day.month, day.day, 15, 40),
    'Maghrib': DateTime(day.year, day.month, day.day, 18, 20),
    'Isha': DateTime(day.year, day.month, day.day, 19, 45),
  };

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    capturedSaves = <String, Object?>{};
    writeOrder = <String>[];
    failingKeys = <String>{};
    updateWidgetCalled = false;
    messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (
      MethodCall call,
    ) async {
      if (call.method == 'saveWidgetData') {
        final args = call.arguments as Map?;
        final id = args?['id'] as String?;
        if (id != null && failingKeys.contains(id)) {
          throw PlatformException(code: 'boom', message: 'write refused');
        }
        if (id != null) {
          writeOrder.add(id);
          capturedSaves[id] = args?['data'];
        }
        return true;
      }
      if (call.method == 'updateWidget') {
        updateWidgetCalled = true;
        return true;
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      null,
    );
  });

  Future<void> writePayload([Locale locale = const Locale('en')]) async {
    final today = DateTime(2026, 4, 13);
    final daily = <Map<String, DateTime?>>[
      for (var day = 0; day <= 7; day++)
        timesFor(today.add(Duration(days: day))),
    ];
    await WidgetService.updateWidgetData(
      times: daily[0],
      locale: locale,
      locationName: 'Dhaka',
      date: DateTime(2026, 4, 13, 8, 30),
      hijriOffsetDays: 0,
      tomorrowFajr: daily[1]['Fajr'],
      tomorrowTimes: daily[1],
      dayAfterTomorrowFajr: daily[2]['Fajr'],
      dailyPrayerTimes: daily,
    );
  }

  for (final locale in const [Locale('en'), Locale('bn')]) {
    test('writes the payload with no pre-initialized intl locale data '
        '(${locale.languageCode})', () async {
      await writePayload(locale);

      expect(
        capturedSaves,
        isNotEmpty,
        reason:
            'updateWidgetData threw before its first saveWidgetData — the '
            'background isolate never wrote the widget payload.',
      );
      expect(
        capturedSaves['epoch_fajr_today'],
        DateTime(2026, 4, 13, 5, 0).millisecondsSinceEpoch,
      );
      expect(capturedSaves['horizon_day_count'], 8);
      expect(
        capturedSaves['last_compute_day_epoch'],
        DateTime(2026, 4, 13).millisecondsSinceEpoch,
      );
      expect(
        capturedSaves['day_7_midnight'],
        DateTime(2026, 4, 20).millisecondsSinceEpoch,
      );
      expect(updateWidgetCalled, isTrue);
    });
  }

  test('writes the compute-day stamp only after the ring and epochs', () async {
    await writePayload();

    // The stamp is the marker that says the ring and epochs are valid for
    // today; a truncated write must never advertise a torn payload as fresh.
    expect(
      writeOrder.indexOf('last_compute_day_epoch'),
      greaterThan(writeOrder.indexOf('day_0_midnight')),
    );
    expect(
      writeOrder.indexOf('last_compute_day_epoch'),
      greaterThan(writeOrder.indexOf('epoch_fajr_today')),
    );
  });

  test(
    'a failing cosmetic key does not discard the survival payload',
    () async {
      failingKeys = {'loc_prayer_fajr'};

      await writePayload();

      expect(capturedSaves['horizon_day_count'], 8);
      expect(capturedSaves['epoch_fajr_today'], isNotNull);
      expect(capturedSaves['last_compute_day_epoch'], isNotNull);
      expect(
        updateWidgetCalled,
        isTrue,
        reason: 'one bad cosmetic key used to skip the repaint entirely',
      );
    },
  );

  test('a failing ring key withholds the compute-day stamp', () async {
    failingKeys = {'day_3_epoch_dhuhr'};

    await writePayload();

    expect(
      capturedSaves.containsKey('last_compute_day_epoch'),
      isFalse,
      reason:
          'a torn ring must not be stamped as valid for today — the native '
          'side would render it instead of promoting from the previous ring.',
    );
    expect(updateWidgetCalled, isTrue);
  });
}
