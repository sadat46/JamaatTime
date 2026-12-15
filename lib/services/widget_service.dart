import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:adhan_dart/adhan_dart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import '../core/app_text.dart';
import '../core/crash_reporting.dart';
import '../core/intl_bootstrap.dart';
import '../core/locale_prefs.dart';
import '../core/timezone_bootstrap.dart';
import '../models/jamaat_location.dart';
import '../models/location_config.dart';
import '../models/prayer_location.dart';
import '../services/auto_vibration_service.dart';
import '../services/jamaat_service.dart';
import '../services/local_jamaat_service.dart';
import '../services/notifications/notification_ids.dart';
import '../services/notifications/notification_service.dart';
import '../services/notifications/reminders/jamaat_schedule_cache.dart';
import '../services/notifications/reminders/jamaat_schedule_cache_writer.dart';
import '../services/prayer_aux_calculator.dart';
import '../services/prayer_time_engine.dart';
import '../services/settings_service.dart';
import '../utils/bangla_calendar.dart';
import '../utils/locale_digits.dart';
import 'hijri_date_converter.dart';

/// Top-level background callback for home widget refresh and the daily re-arm.
/// Must be top-level (not inside a class) for home_widget background execution.
///
/// Runs inside home_widget's broadcast-started isolate, which Android grants
/// roughly ten seconds of allowlist — so this path never touches the network.
/// The owned RearmWorker runs the same body via `rearmEntrypoint` with network
/// allowed. Note the auto-vibration channel is not registered on home_widget's
/// engine, so only the RearmWorker/foreground paths can re-arm vibration.
@pragma('vm:entry-point')
Future<void> backgroundCallback(Uri? uri) async {
  await performBackgroundRearm(allowNetwork: false);
}

/// Shared background re-arm body.
///
/// This is what keeps the app alive when the user never opens it, so it
/// re-arms notifications and vibration as well as refreshing the widget. Work
/// is ordered strictly local-first — prayer math, cached jamaat, writing widget
/// prefs, arming alarms — and only then ([allowNetwork] permitting) touches
/// Firebase. If the isolate is frozen partway, the user-visible guarantees have
/// already been met.
///
/// The widget write goes before the alarm arming on purpose: nothing retries a
/// missed widget write, while alarm arming is idempotent and re-attempted by
/// both the periodic worker and the foreground.
Future<void> performBackgroundRearm({required bool allowNetwork}) async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  await ensureDateFormattingInitialized();

  try {
    final prefs = await SharedPreferences.getInstance();
    final locale = LocalePrefs.toLocale(LocalePrefs.readFromPrefs(prefs));
    final prayerLocation = await PrayerLocation.migrateUnsetZone(
      prefs,
      PrayerLocation.readFromPrefs(prefs),
      resolveDeviceTimeZone,
    );
    final jamaatLocation =
        JamaatLocation.readFromPrefs(prefs) ?? JamaatLocation.empty;

    // Phase 1: no implicit Savar fallback. Without a saved prayer location the
    // widget cannot compute times; bail and leave the previous widget content.
    if (prayerLocation == null) {
      return;
    }

    final madhabStr = prefs.getString('madhab') ?? 'hanafi';
    final hijriOffset =
        prefs.getInt('bangladesh_hijri_offset_days') ??
        SettingsService.defaultBangladeshHijriOffsetDays;

    final config = prayerLocation.toLocationConfig();
    final coords = Coordinates(
      prayerLocation.latitude,
      prayerLocation.longitude,
    );

    final calcService = PrayerTimeEngine.instance;
    final params = calcService.getCalculationParametersForConfig(config);

    params.madhab = madhabStr == 'hanafi' ? Madhab.hanafi : Madhab.shafi;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // One extra day so the last horizon day still has a "tomorrow Fajr".
    final daily = <Map<String, DateTime?>>[
      for (var day = 0; day <= NotificationIds.horizonDays; day++)
        calcService.createPrayerTimesMap(
          PrayerTimes(
            coordinates: coords,
            date: today.add(Duration(days: day)),
            calculationParameters: PrayerTimeEngine.instance.parametersForDate(
              params,
              today.add(Duration(days: day)),
            ),
            precision: true,
          ),
        ),
    ];
    final horizon = daily.sublist(0, NotificationIds.horizonDays);

    final effectiveHijriOffset = config.country == Country.bangladesh
        ? hijriOffset
        : 0;

    Future<void> armAndWrite(List<Map<String, dynamic>?> dailyJamaat) async {
      // Widget payload first: it is cheap, purely local, and nothing retries it
      // if the isolate is frozen or killed partway. Alarm arming is idempotent
      // (zonedSchedule replaces by id) and two independent chains re-attempt
      // it, so it is the safer half to leave until last.
      await WidgetService.updateWidgetData(
        times: daily[0],
        locale: locale,
        locationName: prayerLocation.locationName,
        date: now,
        hijriOffsetDays: effectiveHijriOffset,
        tomorrowFajr: daily[1]['Fajr'],
        tomorrowTimes: daily[1],
        tomorrowJamaatTimes: dailyJamaat.length > 1 ? dailyJamaat[1] : null,
        dayAfterTomorrowFajr: daily[2]['Fajr'],
        jamaatTimes: dailyJamaat.isNotEmpty ? dailyJamaat[0] : null,
        dailyPrayerTimes: daily,
        dailyJamaatTimes: dailyJamaat,
      );

      await _rearmFromBackground(
        config: config,
        jamaatLocation: jamaatLocation,
        dailyPrayerTimes: horizon,
        dailyJamaatTimes: dailyJamaat,
      );
    }

    // Cache/local only — never network. A stale-but-present schedule beats
    // being killed mid-fetch with nothing armed.
    final dailyJamaat = await WidgetService.resolveHorizonJamaatTimes(
      jamaatLocation: jamaatLocation,
      startDate: today,
      dailyPrayerTimes: horizon,
    );

    await armAndWrite(dailyJamaat);

    // Best-effort top-up of server-mosque jamaat days the cache is missing.
    // Runs strictly after the local work so a network stall or worker kill
    // can never cost an armed alarm; on success everything is re-armed with
    // the richer data (idempotent — zonedSchedule replaces by id).
    if (allowNetwork) {
      final added = await _topUpServerJamaatCache(
        jamaatLocation: jamaatLocation,
        startDate: today,
        dailyPrayerTimes: horizon,
        existing: dailyJamaat,
      );
      if (added) {
        final refreshed = await WidgetService.resolveHorizonJamaatTimes(
          jamaatLocation: jamaatLocation,
          startDate: today,
          dailyPrayerTimes: horizon,
        );
        await armAndWrite(refreshed);
      }
    }
  } catch (e, st) {
    // Background callback errors are non-fatal but must be visible in logcat
    // so we can diagnose stale-widget reports.
    debugPrint('widget bgcb error: $e\n$st');
    await reportNonFatal(e, st, reason: 'background: widget callback');
  }
}

/// Re-arms every alarm the app owns from the background isolate.
///
/// Kept separate from the widget refresh so a failure here can never prevent
/// the widget from being written, and vice versa. Each step is isolated: the
/// vibration channel legitimately does not exist on home_widget's engine, and
/// its MissingPluginException must never abort the notification step's work.
Future<void> _rearmFromBackground({
  required LocationConfig config,
  required JamaatLocation jamaatLocation,
  required List<Map<String, DateTime?>> dailyPrayerTimes,
  required List<Map<String, dynamic>?> dailyJamaatTimes,
}) async {
  final notifications = NotificationService();
  // Without these the scheduler would fall back to Asia/Dhaka and a null
  // jamaat scope, silently arming nothing.
  notifications.setLocationConfig(config);
  notifications.setJamaatLocation(jamaatLocation);

  var notified = false;
  var notifyThrew = false;
  try {
    // Headless: no Activity exists here, and the standard init path's
    // permission prompt NPEs natively — which used to leave the service
    // uninitialized and silently disarm every background re-arm.
    await notifications.initializeHeadless();

    notified = await notifications.scheduleAllNotifications(
      todayPrayerTimes: dailyPrayerTimes.first,
      tomorrowPrayerTimes: dailyPrayerTimes.length > 1
          ? dailyPrayerTimes[1]
          : null,
      todayJamaatTimes: dailyJamaatTimes.isNotEmpty
          ? dailyJamaatTimes.first
          : null,
      tomorrowJamaatTimes: dailyJamaatTimes.length > 1
          ? dailyJamaatTimes[1]
          : null,
      dailyPrayerTimes: dailyPrayerTimes,
    );
  } catch (e, st) {
    debugPrint('JT_NOTIFY bgcb notification rearm failed: $e\n$st');
    notifyThrew = true;
    await reportNonFatal(e, st, reason: 'background: notification re-arm');
  }

  var vibrated = false;
  try {
    await AutoVibrationService().reschedule(
      dailyJamaatTimes.isNotEmpty ? dailyJamaatTimes.first : null,
      dailyJamaatTimes: dailyJamaatTimes,
    );
    vibrated = true;
  } catch (e) {
    debugPrint('JT_NOTIFY bgcb vibration rearm failed: $e');
  }

  debugPrint(
    'JT_NOTIFY bgcb rearm done notified=$notified vibrated=$vibrated '
    'days=${dailyPrayerTimes.length} '
    'jamaat_days=${dailyJamaatTimes.where((d) => d != null).length}',
  );

  // The vibration step fails by design on home_widget's engine, so only a
  // notification failure is worth a report.
  if (!notified && !notifyThrew) {
    await reportNonFatal(
      ReportedFailure('scheduleAllNotifications returned false'),
      StackTrace.current,
      reason: 'background: notification re-arm',
    );
  }

  try {
    final now = DateTime.now();
    await SettingsService().recordRearmOutcome(
      result: notified ? (vibrated ? 'ok' : 'partial') : 'failed',
      armedThrough: notified
          ? DateTime(
              now.year,
              now.month,
              now.day,
            ).add(Duration(days: dailyPrayerTimes.length))
          : null,
    );
  } catch (_) {
    // Telemetry only — never let it disturb the re-arm.
  }
}

/// Fetches server-mosque jamaat times for horizon days missing from the cache
/// and persists them. Returns true when at least one day was added.
///
/// Network path — only reachable from the owned RearmWorker, never from the
/// broadcast-started isolate. Mirrors `HomeController._prefetchHorizonJamaat`,
/// including baking the computed Maghrib jamaat into the cached entry.
Future<bool> _topUpServerJamaatCache({
  required JamaatLocation jamaatLocation,
  required DateTime startDate,
  required List<Map<String, DateTime?>> dailyPrayerTimes,
  required List<Map<String, dynamic>?> existing,
}) async {
  // Local-mosque times are computed on device; only server mosques need I/O.
  if (jamaatLocation.source != JamaatSource.serverMosque) return false;
  final scope = jamaatLocation.scopeKey;
  final city = jamaatLocation.city;
  if (scope == null || city == null || city.isEmpty) return false;

  final writer = JamaatScheduleCacheWriter();
  var added = false;
  for (var day = 0; day < dailyPrayerTimes.length; day++) {
    if (day < existing.length && existing[day] != null) continue;
    final date = startDate.add(Duration(days: day));
    try {
      final fetched = await JamaatService()
          .getJamaatTimes(city: city, date: date)
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      if (fetched == null) continue;

      final times = Map<String, dynamic>.from(fetched);
      final maghribJamaat = PrayerAuxCalculator.instance
          .calculateMaghribJamaatTime(
            maghribPrayerTime: dailyPrayerTimes[day]['Maghrib'],
            selectedCity: city,
          );
      if (maghribJamaat != '-') {
        times['maghrib'] = maghribJamaat;
      }

      final wrote = await writer.writeForDate(
        scope: scope,
        date: date,
        jamaatTimes: times,
      );
      added = added || wrote;
    } catch (e) {
      debugPrint('JT_NOTIFY rearm jamaat top-up failed day=$day: $e');
    }
  }
  if (added) {
    debugPrint('JT_NOTIFY rearm jamaat top-up wrote missing days');
  }
  return added;
}

class WidgetService {
  static const String _androidWidgetName = 'PrayerWidgetProvider';
  static const _fmt = 'HH:mm';
  static const Duration _jamaatOngoingWindow = Duration(minutes: 10);
  static const Map<String, String> _bnLocationPhraseMap = {
    'GPS Location': 'জিপিএস অবস্থান',
    'Barishal Cantt': 'বরিশাল ক্যান্ট',
    'Bogra Cantt': 'বগুড়া ক্যান্ট',
    'Chittagong Cantt': 'চট্টগ্রাম ক্যান্ট',
    'Dhaka Cantt': 'ঢাকা ক্যান্ট',
    'Ghatail Cantt': 'ঘাটাইল ক্যান্ট',
    'Jashore Cantt': 'যশোর ক্যান্ট',
    'Kumilla Cantt': 'কুমিল্লা ক্যান্ট',
    'Ramu Cantt': 'রামু ক্যান্ট',
    'Rangpur Cantt': 'রংপুর ক্যান্ট',
    'Savar Cantt': 'সাভার ক্যান্ট',
    'Sylhet Cantt': 'সিলেট ক্যান্ট',
    'Makkah': 'মক্কা',
    'Madinah': 'মদিনা',
    'Jeddah': 'জেদ্দা',
  };
  static const Map<String, String> _bnLocationWordMap = {
    'Savar': 'সাভার',
    'Dhaka': 'ঢাকা',
    'District': 'জেলা',
    'Division': 'বিভাগ',
    'Bangladesh': 'বাংলাদেশ',
    'Cantt': 'ক্যান্ট',
  };

  /// Rolling multi-day payload the native widget falls back on when no Dart
  /// refresh has run for days.
  ///
  /// The old scheme stored only today/tomorrow, so `WidgetState` could promote
  /// exactly one missed day and then froze permanently — the app looked dead
  /// after 48h untouched. Writing the whole horizon lets the native side pick
  /// the entry matching the current date with no Dart execution at all.
  ///
  /// Keys are mirrored in `WidgetState.selectDayForMidnight`; changing one
  /// without the other silently disables the fallback.
  static Map<String, Object> _ringPayload({
    required DateTime startDate,
    required int hijriOffsetDays,
    required Locale locale,
    List<Map<String, DateTime?>>? dailyPrayerTimes,
    List<Map<String, dynamic>?>? dailyJamaatTimes,
  }) {
    if (dailyPrayerTimes == null || dailyPrayerTimes.isEmpty) {
      // Preserve whatever ring is already stored. Writing horizon_day_count=0
      // here meant every horizon-less refresh collapsed the native fallback
      // to the one-day promotion — the widget then froze ~2 days after the
      // last full write.
      return const {};
    }

    final localeCode = locale.languageCode.toLowerCase();
    final payload = <String, Object>{
      'horizon_day_count': dailyPrayerTimes.length,
    };

    for (var day = 0; day < dailyPrayerTimes.length; day++) {
      final date = startDate.add(Duration(days: day));
      final times = dailyPrayerTimes[day];
      final jamaat = (dailyJamaatTimes != null && day < dailyJamaatTimes.length)
          ? dailyJamaatTimes[day]
          : null;

      final hijriDate = HijriDateConverter.formatHijriDate(
        date,
        dayOffset: hijriOffsetDays,
        languageCode: localeCode,
      );
      final banglaDate = BanglaCalendar.fromGregorian(date);
      final combined = '$hijriDate  |  $banglaDate';

      payload['day_${day}_midnight'] = date.millisecondsSinceEpoch;
      payload['day_${day}_islamic_date'] = localeCode == 'bn'
          ? LocaleDigits.localize(combined, locale)
          : combined;

      for (final prayer in const [
        'Fajr',
        'Sunrise',
        'Dhuhr',
        'Asr',
        'Maghrib',
        'Isha',
      ]) {
        payload['day_${day}_epoch_${prayer.toLowerCase()}'] =
            times[prayer]?.millisecondsSinceEpoch ?? 0;
      }
      for (final prayer in const ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha']) {
        payload['day_${day}_jamaat_${prayer.toLowerCase()}'] =
            resolveTodayJamaatTime(
              now: date,
              prayerName: prayer,
              jamaatTimes: jamaat,
            )?.millisecondsSinceEpoch ??
            0;
      }
    }

    return payload;
  }

  /// Writes one payload group, isolating its failure from the other groups.
  ///
  /// Groups are awaited in order so a write cut short by a freeze or an OOM
  /// kill leaves a consistent payload. A single failing key can no longer
  /// discard the whole batch — and with it [HomeWidget.updateWidget] — the way
  /// one flat `Future.wait` did.
  static Future<bool> _writeGroup(String name, Map<String, Object> data) async {
    if (data.isEmpty) {
      return true;
    }
    try {
      await Future.wait([
        for (final entry in data.entries)
          HomeWidget.saveWidgetData(entry.key, entry.value),
      ]);
      return true;
    } catch (e) {
      debugPrint(
        'JT_WIDGET group=$name write failed (${data.length} keys): $e',
      );
      return false;
    }
  }

  static Future<void> updateWidgetData({
    required Map<String, DateTime?> times,
    required Locale locale,
    required String locationName,
    required DateTime date,
    required int hijriOffsetDays,
    DateTime? tomorrowFajr,
    Map<String, DateTime?>? tomorrowTimes,
    Map<String, dynamic>? tomorrowJamaatTimes,
    DateTime? dayAfterTomorrowFajr,
    Map<String, dynamic>? jamaatTimes,
    List<Map<String, DateTime?>>? dailyPrayerTimes,
    List<Map<String, dynamic>?>? dailyJamaatTimes,
  }) async {
    try {
      await ensureDateFormattingInitialized();
      final sw = Stopwatch()..start();
      final now = DateTime.now();
      final localeCode = locale.languageCode.toLowerCase();
      final timeFormat = widgetTimeFormatForLocale(locale);
      final widgetData = computeWidgetPreviewData(
        times: times,
        locale: locale,
        now: now,
        timeFormat: timeFormat,
        tomorrowFajr: tomorrowFajr,
        jamaatTimes: jamaatTimes,
      );

      String buildIslamicDate(DateTime d) {
        final hijriDate = HijriDateConverter.formatHijriDate(
          d,
          dayOffset: hijriOffsetDays,
          languageCode: localeCode,
        );
        final banglaDate = BanglaCalendar.fromGregorian(d);
        return localeCode == 'bn'
            ? LocaleDigits.localize('$hijriDate  |  $banglaDate', locale)
            : '$hijriDate  |  $banglaDate';
      }

      final islamicDate = buildIslamicDate(date);
      // Tomorrow's date string lets the native widget advance the date on a day
      // rollover without waiting for a background Dart refresh (see
      // WidgetState.promoteNextDayIfAvailable).
      final islamicDateTomorrow = buildIslamicDate(
        DateTime(date.year, date.month, date.day).add(const Duration(days: 1)),
      );
      final localizedLocation = _localizedLocationName(locationName, locale);

      final strings = AppText.of(locale);
      final localMidnight = DateTime(date.year, date.month, date.day);
      final nextLocalMidnight = localMidnight.add(const Duration(days: 1));
      final resolvedTomorrowFajr = tomorrowTimes?['Fajr'] ?? tomorrowFajr;
      final tomorrowFajrMillis =
          resolvedTomorrowFajr?.millisecondsSinceEpoch ?? 0;
      final dayAfterTomorrowFajrMillis =
          dayAfterTomorrowFajr?.millisecondsSinceEpoch ?? 0;

      int epochOf(String key) => times[key]?.millisecondsSinceEpoch ?? 0;

      int tomorrowEpochOf(String key) =>
          tomorrowTimes?[key]?.millisecondsSinceEpoch ??
          (key == 'Fajr' ? tomorrowFajrMillis : 0);

      int jamaatEpochOf(String prayerName) =>
          resolveTodayJamaatTime(
            now: date,
            prayerName: prayerName,
            jamaatTimes: jamaatTimes,
          )?.millisecondsSinceEpoch ??
          0;

      int tomorrowJamaatEpochOf(String prayerName) =>
          resolveTodayJamaatTime(
            now: nextLocalMidnight,
            prayerName: prayerName,
            jamaatTimes: tomorrowJamaatTimes,
          )?.millisecondsSinceEpoch ??
          0;

      // Written in survival order. The ring and the raw epochs are what lets
      // the native widget render a correct day with no Dart running, and the
      // compute-day stamp is the marker that says they are valid for today —
      // so it is written only once both landed. A write truncated by a freeze
      // or an OOM kill can then never advertise a torn payload as fresh.
      // Cosmetic keys go last: losing one costs a label, not a day.
      final ringOk = await _writeGroup(
        'ring',
        _ringPayload(
          startDate: localMidnight,
          hijriOffsetDays: hijriOffsetDays,
          locale: locale,
          dailyPrayerTimes: dailyPrayerTimes,
          dailyJamaatTimes: dailyJamaatTimes,
        ),
      );

      // Raw epoch keys consumed by the native Kotlin state machine. The two
      // date strings ride along because WidgetState's pre-ring fallback
      // promotes `islamic_date` from `islamic_date_tomorrow`, and that fallback
      // is exactly the path taken when the ring is absent.
      final scheduleOk = await _writeGroup('schedule', <String, Object>{
        'epoch_fajr_today': epochOf('Fajr'),
        'epoch_sunrise_today': epochOf('Sunrise'),
        'epoch_dhuhr_today': epochOf('Dhuhr'),
        'epoch_asr_today': epochOf('Asr'),
        'epoch_maghrib_today': epochOf('Maghrib'),
        'epoch_isha_today': epochOf('Isha'),
        'epoch_fajr_tomorrow': tomorrowFajrMillis,
        'epoch_sunrise_tomorrow': tomorrowEpochOf('Sunrise'),
        'epoch_dhuhr_tomorrow': tomorrowEpochOf('Dhuhr'),
        'epoch_asr_tomorrow': tomorrowEpochOf('Asr'),
        'epoch_maghrib_tomorrow': tomorrowEpochOf('Maghrib'),
        'epoch_isha_tomorrow': tomorrowEpochOf('Isha'),
        'epoch_fajr_day_after_tomorrow': dayAfterTomorrowFajrMillis,
        'jamaat_epoch_fajr_today': jamaatEpochOf('Fajr'),
        'jamaat_epoch_dhuhr_today': jamaatEpochOf('Dhuhr'),
        'jamaat_epoch_asr_today': jamaatEpochOf('Asr'),
        'jamaat_epoch_maghrib_today': jamaatEpochOf('Maghrib'),
        'jamaat_epoch_isha_today': jamaatEpochOf('Isha'),
        'jamaat_epoch_fajr_tomorrow': tomorrowJamaatEpochOf('Fajr'),
        'jamaat_epoch_dhuhr_tomorrow': tomorrowJamaatEpochOf('Dhuhr'),
        'jamaat_epoch_asr_tomorrow': tomorrowJamaatEpochOf('Asr'),
        'jamaat_epoch_maghrib_tomorrow': tomorrowJamaatEpochOf('Maghrib'),
        'jamaat_epoch_isha_tomorrow': tomorrowJamaatEpochOf('Isha'),
        'islamic_date': islamicDate,
        'islamic_date_tomorrow': islamicDateTomorrow,
      });

      if (ringOk && scheduleOk) {
        await _writeGroup('stamp', <String, Object>{
          'last_compute_day_epoch': localMidnight.millisecondsSinceEpoch,
          'next_compute_day_epoch': nextLocalMidnight.millisecondsSinceEpoch,
        });
      }

      await _writeGroup('cosmetic', <String, Object>{
        'prayer_name': widgetData.prayerName,
        'prayer_time': widgetData.prayerTime,
        'remaining_label': widgetData.remainingLabel,
        'next_prayer_epoch_millis': widgetData.nextPrayerEpochMillis,
        'countdown_running': widgetData.countdownRunning,
        'jamaat_label': widgetData.jamaatLabel,
        'jamaat_epoch_millis': widgetData.jamaatEpochMillis,
        'jamaat_countdown_running': widgetData.jamaatCountdownRunning,
        'jamaat_time_style': widgetData.jamaatTextUsesTimeStyle,
        'jamaat_over_epoch_millis': widgetData.jamaatOverEpochMillis,
        'jamaat_value_text': widgetData.jamaatValueText,
        // 4 dynamic prayer row slots
        'row_label_1': widgetData.rowLabels[0],
        'row_time_1': widgetData.rowTimes[0],
        'row_label_2': widgetData.rowLabels[1],
        'row_time_2': widgetData.rowTimes[1],
        'row_label_3': widgetData.rowLabels[2],
        'row_time_3': widgetData.rowTimes[2],
        'row_label_4': widgetData.rowLabels[3],
        'row_time_4': widgetData.rowTimes[3],
        'location': localizedLocation,
        'locale_code': localeCode,
        // Localization payload consumed by the native Kotlin state machine.
        'loc_prayer_fajr': strings.prayer_fajr,
        'loc_prayer_sunrise': strings.prayer_sunrise,
        'loc_prayer_dhuhr': strings.prayer_dhuhr,
        'loc_prayer_asr': strings.prayer_asr,
        'loc_prayer_maghrib': strings.prayer_maghrib,
        'loc_prayer_isha': strings.prayer_isha,
        'loc_jamaat_in_suffix': strings.widget_jamaatInSuffix,
        'loc_jamaat_ongoing': strings.widget_jamaatOngoing,
        'loc_jamaat_over': strings.widget_jamaatOver,
        'loc_jamaat_na': strings.widget_jamaatNA,
        'loc_prayer_ends_in': strings.widget_prayerEndsIn,
        'loc_next_prayer_in_template': strings.widget_nextPrayerIn('{0}'),
        'loc_next_prayer_jamaat_template': strings.widget_nextPrayerJamaatAt(
          '{0}',
          '{1}',
        ),
        'time_format_pattern': _fmt,
      });

      await HomeWidget.updateWidget(androidName: _androidWidgetName);
      debugPrint(
        'JT_WIDGET write ok ringDays=${dailyPrayerTimes?.length ?? 0} '
        'ms=${sw.elapsedMilliseconds}',
      );
      try {
        await SettingsService().recordWidgetWriteOutcome(result: 'ok');
      } catch (_) {
        // Telemetry only — a prefs failure is not a write failure.
      }
    } catch (e, st) {
      // This used to be swallowed silently, which hid a LocaleDataException
      // that made every background write a no-op for months.
      debugPrint('JT_WIDGET updateWidgetData failed: $e\n$st');
      await reportNonFatal(e, st, reason: 'widget: payload write');
      try {
        await SettingsService().recordWidgetWriteOutcome(result: 'failed');
      } catch (_) {
        // Telemetry only — never mask the original failure.
      }
    }
  }

  @visibleForTesting
  static DateFormat widgetTimeFormatForLocale(Locale locale) {
    final localeCode = locale.languageCode.toLowerCase();
    return DateFormat(_fmt, localeCode == 'bn' ? 'bn' : 'en');
  }

  /// Jamaat times for a whole horizon **without touching the network**, indexed
  /// by day offset from [startDate].
  ///
  /// Server-mosque times come from [JamaatScheduleCache] (filled by the app on
  /// its last foreground run); local-mosque times are computed on device. The
  /// background isolate uses this instead of [resolveWidgetJamaatTimes] because
  /// a Firestore round-trip per day would blow past the ~10s window Android
  /// allows a broadcast-started isolate.
  static Future<List<Map<String, dynamic>?>> resolveHorizonJamaatTimes({
    required JamaatLocation jamaatLocation,
    required DateTime startDate,
    required List<Map<String, DateTime?>> dailyPrayerTimes,
  }) async {
    final days = dailyPrayerTimes.length;
    if (jamaatLocation.source == JamaatSource.none) {
      return List<Map<String, dynamic>?>.filled(days, null);
    }

    List<Map<String, String>?> cached = List.filled(days, null);
    final scope = jamaatLocation.scopeKey;
    if (scope != null) {
      try {
        cached = await JamaatScheduleCache.instance.readHorizon(
          scope: scope,
          startDate: startDate,
          days: days,
        );
      } catch (e) {
        debugPrint('widget bgcb jamaat cache read failed: $e');
      }
    }

    final resolved = <Map<String, dynamic>?>[];
    for (var day = 0; day < days; day++) {
      final date = startDate.add(Duration(days: day));
      Map<String, dynamic>? times = day < cached.length && cached[day] != null
          ? Map<String, dynamic>.from(cached[day]!)
          : null;

      if (times == null && jamaatLocation.source == JamaatSource.local) {
        try {
          final localTimes = await LocalJamaatService()
              .getEffectiveTimesForDate(date);
          times = localTimes?.toJamaatMap();
        } catch (e) {
          debugPrint('widget bgcb local jamaat failed day=$day: $e');
        }
      }

      if (times != null) {
        final maghribJamaat = PrayerAuxCalculator.instance
            .calculateMaghribJamaatTime(
              maghribPrayerTime: dailyPrayerTimes[day]['Maghrib'],
              selectedCity: jamaatLocation.city,
            );
        if (maghribJamaat != '-') {
          times['maghrib'] = maghribJamaat;
        }
      }
      resolved.add(times);
    }
    return resolved;
  }

  static Future<Map<String, dynamic>?> resolveWidgetJamaatTimes({
    required JamaatLocation jamaatLocation,
    required DateTime date,
    required Map<String, DateTime?> prayerTimes,
  }) async {
    switch (jamaatLocation.source) {
      case JamaatSource.serverMosque:
        final city = jamaatLocation.city;
        if (city == null || city.isEmpty) return null;
        final serverTimes = await JamaatService()
            .getJamaatTimes(city: city, date: date)
            .timeout(const Duration(seconds: 5), onTimeout: () => null);
        if (serverTimes == null) return null;
        final resolved = Map<String, dynamic>.from(serverTimes);
        final maghribJamaat = PrayerAuxCalculator.instance
            .calculateMaghribJamaatTime(
              maghribPrayerTime: prayerTimes['Maghrib'],
              selectedCity: city,
            );
        if (maghribJamaat != '-') {
          resolved['maghrib'] = maghribJamaat;
        }
        return resolved;
      case JamaatSource.local:
        final localTimes = await LocalJamaatService().getEffectiveTimesForDate(
          date,
        );
        if (localTimes == null) return null;
        final resolved = localTimes.toJamaatMap();
        // Local mode has no mosque city — the calculator uses the default
        // offset so Maghrib stays derived from prayer Maghrib.
        final maghribJamaat = PrayerAuxCalculator.instance
            .calculateMaghribJamaatTime(
              maghribPrayerTime: prayerTimes['Maghrib'],
              selectedCity: jamaatLocation.city,
            );
        if (maghribJamaat != '-') {
          resolved['maghrib'] = maghribJamaat;
        }
        return resolved;
      case JamaatSource.none:
        return null;
    }
  }

  @visibleForTesting
  static WidgetPreviewData computeWidgetPreviewData({
    required Map<String, DateTime?> times,
    required Locale locale,
    required DateTime now,
    required DateFormat timeFormat,
    DateTime? tomorrowFajr,
    Map<String, dynamic>? jamaatTimes,
  }) {
    final strings = AppText.of(locale);
    final engine = PrayerTimeEngine.instance;
    final currentPeriod = engine.getCurrentPrayerPeriod(times: times, now: now);
    final nextPeriod = engine.getNextPrayerForWidget(times: times, now: now);
    final currentMainPrayer = engine.getCurrentPrayerForWidget(
      times: times,
      now: now,
    );
    final isSunriseState = currentPeriod == 'Sunrise';
    final currentPeriodTime = times[currentPeriod];
    final todayNextTime = times[nextPeriod];

    // After Isha, next period falls back to "Fajr" but today's Fajr is in the
    // past. Use tomorrow's Fajr so the countdown remains valid.
    final effectiveNextTime =
        (todayNextTime != null && now.isBefore(todayNextTime))
        ? todayNextTime
        : tomorrowFajr;
    final countdownRunning =
        effectiveNextTime != null && now.isBefore(effectiveNextTime);
    final nextEpochMillis = countdownRunning
        ? effectiveNextTime.millisecondsSinceEpoch
        : 0;

    // Row 2 remains main-prayer focused and excludes the current main prayer.
    final rowPrayers = PrayerTimeEngine.mainPrayerOrder
        .where((p) => p != currentMainPrayer)
        .take(4)
        .toList();
    while (rowPrayers.length < 4) {
      rowPrayers.add('-');
    }
    final rowLabels = rowPrayers
        .map((name) => name == '-' ? '-' : _localizedPrayerName(locale, name))
        .toList(growable: false);
    final rowTimes = rowPrayers
        .map((name) => _formatPrayerTime(times[name], timeFormat, locale))
        .toList(growable: false);

    final remainingLabel = isSunriseState
        ? strings.widget_nextPrayerIn(_localizedPrayerName(locale, nextPeriod))
        : strings.widget_prayerEndsIn;
    final jamaatStatus = _computeJamaatWidgetState(
      now: now,
      locale: locale,
      timeFormat: timeFormat,
      currentPeriod: currentPeriod,
      currentMainPrayer: currentMainPrayer,
      nextPeriod: nextPeriod,
      times: times,
      jamaatTimes: jamaatTimes,
    );

    return WidgetPreviewData(
      prayerName: _localizedPrayerName(locale, currentPeriod),
      prayerTime: _formatPrayerTime(currentPeriodTime, timeFormat, locale),
      remainingLabel: remainingLabel,
      nextPrayerEpochMillis: nextEpochMillis,
      countdownRunning: countdownRunning,
      jamaatLabel: jamaatStatus.label,
      jamaatValueText: jamaatStatus.valueText,
      jamaatEpochMillis: jamaatStatus.epochMillis,
      jamaatCountdownRunning: jamaatStatus.countdownRunning,
      jamaatTextUsesTimeStyle: jamaatStatus.textUsesTimeStyle,
      jamaatOverEpochMillis: jamaatStatus.overEpochMillis,
      rowLabels: rowLabels,
      rowTimes: rowTimes,
    );
  }

  static String _localizedPrayerName(Locale locale, String prayerKey) {
    final strings = AppText.of(locale);
    switch (prayerKey) {
      case 'Fajr':
        return strings.prayer_fajr;
      case 'Sunrise':
        return strings.prayer_sunrise;
      case 'Dhuhr':
        return strings.prayer_dhuhr;
      case 'Asr':
        return strings.prayer_asr;
      case 'Maghrib':
        return strings.prayer_maghrib;
      case 'Isha':
        return strings.prayer_isha;
      default:
        return prayerKey;
    }
  }

  static String _formatPrayerTime(
    DateTime? time,
    DateFormat fmt,
    Locale locale,
  ) {
    final pattern = fmt.pattern ?? _fmt;
    return PrayerTimeEngine.instance.formatDisplayTime(
      time,
      pattern: pattern,
      languageCode: locale.languageCode,
    );
  }

  static String _localizedLocationName(String locationName, Locale locale) {
    var localized = locationName.trim();
    if (locale.languageCode.toLowerCase() != 'bn') {
      return localized;
    }

    for (final entry in _bnLocationPhraseMap.entries) {
      localized = localized.replaceAll(
        RegExp(RegExp.escape(entry.key), caseSensitive: false),
        entry.value,
      );
    }

    for (final entry in _bnLocationWordMap.entries) {
      localized = localized.replaceAll(
        RegExp('\\b${RegExp.escape(entry.key)}\\b', caseSensitive: false),
        entry.value,
      );
    }

    return LocaleDigits.localize(localized, locale);
  }

  static _JamaatWidgetState _computeJamaatWidgetState({
    required DateTime now,
    required Locale locale,
    required DateFormat timeFormat,
    required String currentPeriod,
    required String currentMainPrayer,
    required String nextPeriod,
    required Map<String, DateTime?> times,
    required Map<String, dynamic>? jamaatTimes,
  }) {
    if (currentPeriod == 'Sunrise') {
      return _computeSunriseJamaatWidgetState(
        now: now,
        locale: locale,
        timeFormat: timeFormat,
        nextPeriod: nextPeriod,
        jamaatTimes: jamaatTimes,
      );
    }

    final fajrTime = times['Fajr'];
    final isOvernightIsha =
        currentPeriod == 'Isha' && fajrTime != null && now.isBefore(fajrTime);
    if (isOvernightIsha) {
      return _JamaatWidgetState.over(locale);
    }

    final jamaatTime = _resolveTodayJamaatTime(
      now: now,
      prayerName: currentMainPrayer,
      jamaatTimes: jamaatTimes,
    );
    if (jamaatTime == null) {
      return _JamaatWidgetState.na(locale);
    }

    if (now.isBefore(jamaatTime)) {
      final strings = AppText.of(locale);
      return _JamaatWidgetState(
        label: strings.widget_jamaatInSuffix,
        valueText: '',
        epochMillis: jamaatTime.millisecondsSinceEpoch,
        countdownRunning: true,
        textUsesTimeStyle: false,
        overEpochMillis: jamaatTime
            .add(_jamaatOngoingWindow)
            .millisecondsSinceEpoch,
      );
    }

    if (now.isBefore(jamaatTime.add(_jamaatOngoingWindow))) {
      return _JamaatWidgetState.ongoing(locale);
    }
    return _JamaatWidgetState.over(locale);
  }

  static _JamaatWidgetState _computeSunriseJamaatWidgetState({
    required DateTime now,
    required Locale locale,
    required DateFormat timeFormat,
    required String nextPeriod,
    required Map<String, dynamic>? jamaatTimes,
  }) {
    final sunriseNextPrayer =
        PrayerTimeEngine.mainPrayerOrder.contains(nextPeriod)
        ? nextPeriod
        : 'Dhuhr';
    final jamaatTime = _resolveTodayJamaatTime(
      now: now,
      prayerName: sunriseNextPrayer,
      jamaatTimes: jamaatTimes,
    );
    if (jamaatTime == null) {
      return _JamaatWidgetState.na(locale);
    }

    final strings = AppText.of(locale);
    final prayerLabel = _localizedPrayerName(locale, sunriseNextPrayer);
    final jamaatTimeLabel = _formatPrayerTime(jamaatTime, timeFormat, locale);
    return _JamaatWidgetState(
      label: strings.widget_nextPrayerJamaatAt(prayerLabel, jamaatTimeLabel),
      valueText: '',
      epochMillis: 0,
      countdownRunning: false,
      textUsesTimeStyle: false,
      overEpochMillis: 0,
    );
  }

  static DateTime? _resolveTodayJamaatTime({
    required DateTime now,
    required String prayerName,
    required Map<String, dynamic>? jamaatTimes,
  }) {
    return resolveTodayJamaatTime(
      now: now,
      prayerName: prayerName,
      jamaatTimes: jamaatTimes,
    );
  }

  @visibleForTesting
  static DateTime? resolveTodayJamaatTime({
    required DateTime now,
    required String prayerName,
    required Map<String, dynamic>? jamaatTimes,
  }) {
    if (jamaatTimes == null || jamaatTimes.isEmpty) {
      return null;
    }

    final jamaatKey = PrayerAuxCalculator.instance.getJamaatTimeKey(prayerName);
    final raw = jamaatTimes[jamaatKey];
    if (raw == null || raw.toString().trim().isEmpty) {
      return null;
    }

    final normalized = PrayerAuxCalculator.instance.formatJamaatTime(
      raw.toString(),
    );
    return _parseTodayJamaatTime(now, normalized);
  }

  static DateTime? _parseTodayJamaatTime(DateTime now, String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return DateTime(now.year, now.month, now.day, hour, minute);
  }
}

@immutable
class WidgetPreviewData {
  final String prayerName;
  final String prayerTime;
  final String remainingLabel;
  final int nextPrayerEpochMillis;
  final bool countdownRunning;
  final String jamaatLabel;
  final String jamaatValueText;
  final int jamaatEpochMillis;
  final bool jamaatCountdownRunning;
  final bool jamaatTextUsesTimeStyle;
  final int jamaatOverEpochMillis;
  final List<String> rowLabels;
  final List<String> rowTimes;

  const WidgetPreviewData({
    required this.prayerName,
    required this.prayerTime,
    required this.remainingLabel,
    required this.nextPrayerEpochMillis,
    required this.countdownRunning,
    required this.jamaatLabel,
    required this.jamaatValueText,
    required this.jamaatEpochMillis,
    required this.jamaatCountdownRunning,
    required this.jamaatTextUsesTimeStyle,
    required this.jamaatOverEpochMillis,
    required this.rowLabels,
    required this.rowTimes,
  });
}

@immutable
class _JamaatWidgetState {
  final String label;
  final String valueText;
  final int epochMillis;
  final bool countdownRunning;
  final bool textUsesTimeStyle;
  final int overEpochMillis;

  const _JamaatWidgetState({
    required this.label,
    required this.valueText,
    required this.epochMillis,
    required this.countdownRunning,
    required this.textUsesTimeStyle,
    required this.overEpochMillis,
  });

  factory _JamaatWidgetState.na(Locale locale) {
    final strings = AppText.of(locale);
    return _JamaatWidgetState(
      label: strings.widget_jamaatNA,
      valueText: '',
      epochMillis: 0,
      countdownRunning: false,
      textUsesTimeStyle: false,
      overEpochMillis: 0,
    );
  }

  factory _JamaatWidgetState.over(Locale locale) {
    final strings = AppText.of(locale);
    final baseLabel = _baseLabel(locale);
    return _JamaatWidgetState(
      label: baseLabel,
      valueText: _statusValue(
        fullLabel: strings.widget_jamaatOver,
        baseLabel: baseLabel,
      ),
      epochMillis: 0,
      countdownRunning: false,
      textUsesTimeStyle: true,
      overEpochMillis: 0,
    );
  }

  factory _JamaatWidgetState.ongoing(Locale locale) {
    final strings = AppText.of(locale);
    final baseLabel = _baseLabel(locale);
    return _JamaatWidgetState(
      label: baseLabel,
      valueText: _statusValue(
        fullLabel: strings.widget_jamaatOngoing,
        baseLabel: baseLabel,
      ),
      epochMillis: 0,
      countdownRunning: false,
      textUsesTimeStyle: true,
      overEpochMillis: 0,
    );
  }

  static String _baseLabel(Locale locale) {
    final seed = AppText.of(locale).widget_jamaatInSuffix.trim();
    final firstSpace = seed.indexOf(' ');
    if (firstSpace > 0) {
      return seed.substring(0, firstSpace).trim();
    }
    return seed;
  }

  static String _statusValue({
    required String fullLabel,
    required String baseLabel,
  }) {
    final full = fullLabel.trim();
    final base = baseLabel.trim();
    if (base.isNotEmpty && full.startsWith(base)) {
      final remainder = full.substring(base.length).trimLeft();
      if (remainder.isNotEmpty) {
        return remainder;
      }
    }
    final firstSpace = full.indexOf(' ');
    if (firstSpace > 0 && firstSpace < full.length - 1) {
      return full.substring(firstSpace + 1).trimLeft();
    }
    return full;
  }
}
