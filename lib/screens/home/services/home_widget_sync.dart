import 'dart:async';

import 'package:adhan_dart/adhan_dart.dart';

import '../../../core/app_locale_controller.dart';
import '../../../models/jamaat_location.dart';
import '../../../models/location_config.dart';
import '../../../services/notifications/notification_ids.dart';
import '../../../services/prayer_time_engine.dart';
import '../../../services/widget_service.dart';

class HomeWidgetSync {
  void update({
    required Map<String, DateTime?> times,
    required DateTime selectedDate,
    required LocationConfig? locationConfig,
    required JamaatLocation jamaatLocation,
    required CalculationParameters? calculationParameters,
    required Coordinates? coordinates,
    required String? currentPlaceName,
    required int bangladeshHijriOffsetDays,
    required Map<String, dynamic>? jamaatTimes,
  }) {
    if (times.isEmpty ||
        locationConfig == null ||
        calculationParameters == null) {
      return;
    }

    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);
    final selectedOnly = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );
    if (selectedOnly != todayOnly) {
      return;
    }

    final hijriOffset = locationConfig.country == Country.bangladesh
        ? bangladeshHijriOffsetDays
        : 0;
    final resolvedCoords =
        coordinates ??
        Coordinates(locationConfig.latitude, locationConfig.longitude);

    // Full horizon (plus one day for the last day's "tomorrow Fajr"), same
    // shape as the background re-arm writes. Passing only tomorrow/day-after
    // used to zero the widget's multi-day ring on every foreground open,
    // collapsing the native fallback to a single missed day.
    final daily = <Map<String, DateTime?>>[
      for (var day = 0; day <= NotificationIds.horizonDays; day++)
        PrayerTimeEngine.instance.createPrayerTimesMap(
          PrayerTimes(
            coordinates: resolvedCoords,
            date: todayOnly.add(Duration(days: day)),
            calculationParameters: PrayerTimeEngine.instance.parametersForDate(
              calculationParameters,
              todayOnly.add(Duration(days: day)),
            ),
            precision: true,
          ),
        ),
    ];
    final tomorrow = todayOnly.add(const Duration(days: 1));
    final tomorrowMap = daily[1];
    final dayAfterTomorrowMap = daily[2];

    unawaited(
      _updateWithNextDayPayload(
        times: times,
        date: selectedDate,
        today: todayOnly,
        locationConfig: locationConfig,
        jamaatLocation: jamaatLocation,
        locationName: currentPlaceName ?? locationConfig.cityName,
        hijriOffsetDays: hijriOffset,
        tomorrow: tomorrow,
        tomorrowTimes: tomorrowMap,
        dayAfterTomorrowFajr: dayAfterTomorrowMap['Fajr'],
        jamaatTimes: jamaatTimes,
        dailyPrayerTimes: daily,
      ),
    );
  }

  Future<void> _updateWithNextDayPayload({
    required Map<String, DateTime?> times,
    required DateTime date,
    required DateTime today,
    required LocationConfig locationConfig,
    required JamaatLocation jamaatLocation,
    required String locationName,
    required int hijriOffsetDays,
    required DateTime tomorrow,
    required Map<String, DateTime?> tomorrowTimes,
    required DateTime? dayAfterTomorrowFajr,
    required Map<String, dynamic>? jamaatTimes,
    required List<Map<String, DateTime?>> dailyPrayerTimes,
  }) async {
    final tomorrowJamaatTimes = await WidgetService.resolveWidgetJamaatTimes(
      jamaatLocation: jamaatLocation,
      date: tomorrow,
      prayerTimes: tomorrowTimes,
    );

    // Cache/local only — the controller's horizon prefetch owns the network
    // fill; this just mirrors whatever is already known into the ring.
    final dailyJamaat = await WidgetService.resolveHorizonJamaatTimes(
      jamaatLocation: jamaatLocation,
      startDate: today,
      dailyPrayerTimes: dailyPrayerTimes.sublist(
        0,
        NotificationIds.horizonDays,
      ),
    );

    await WidgetService.updateWidgetData(
      times: times,
      locale: AppLocaleController.instance.current,
      locationName: locationName,
      date: date,
      hijriOffsetDays: hijriOffsetDays,
      tomorrowFajr: tomorrowTimes['Fajr'],
      tomorrowTimes: tomorrowTimes,
      tomorrowJamaatTimes: tomorrowJamaatTimes,
      dayAfterTomorrowFajr: dayAfterTomorrowFajr,
      jamaatTimes: jamaatTimes,
      dailyPrayerTimes: dailyPrayerTimes,
      dailyJamaatTimes: dailyJamaat,
    );
  }
}
