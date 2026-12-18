import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/app_text.dart';
import '../../settings_service.dart';
import '../notification_ids.dart';
import '../notification_localization.dart';
import '../notification_schedule_gateway.dart';
import 'notification_reminder_candidate.dart';

class TahajjudEndFajrStartNotificationScheduler {
  TahajjudEndFajrStartNotificationScheduler({
    required NotificationScheduleGateway scheduleGateway,
    required SettingsService settingsService,
    required Future<Locale> Function() localeResolver,
    required tz.Location Function() locationResolver,
  }) : _scheduleGateway = scheduleGateway,
       _settingsService = settingsService,
       _localeResolver = localeResolver,
       _locationResolver = locationResolver;

  final NotificationScheduleGateway _scheduleGateway;
  final SettingsService _settingsService;
  final Future<Locale> Function() _localeResolver;
  final tz.Location Function() _locationResolver;

  /// Arms one fajr-voice notification per upcoming Fajr across the horizon.
  /// [dailyPrayerTimes] is indexed by day offset from today; when omitted it
  /// degrades to the today/tomorrow pair so older call sites keep working.
  Future<void> schedule({
    required Map<String, DateTime?> todayPrayerTimes,
    Map<String, DateTime?>? tomorrowPrayerTimes,
    List<Map<String, DateTime?>>? dailyPrayerTimes,
  }) async {
    try {
      final enabled = await _settingsService.getFajrVoiceNotificationEnabled();

      if (!enabled) {
        for (final id in NotificationIds.allFajrVoiceIds) {
          await _scheduleGateway.cancel(id);
        }
        developer.log(
          'JT_NOTIFY fajr_voice skipped reason=disabled',
          name: 'NotificationService',
        );
        return;
      }

      final location = _locationResolver();
      final now = tz.TZDateTime.now(location);
      final locale = await _localeResolver();
      final strings = AppText.of(locale);
      final prayerLabel = localizedPrayerName(locale, 'Fajr');

      final days = resolveDailyPrayerTimes(
        todayPrayerTimes: todayPrayerTimes,
        tomorrowPrayerTimes: tomorrowPrayerTimes,
        dailyPrayerTimes: dailyPrayerTimes,
      );

      // Slots are filled by chronological position among the *future* Fajrs, so
      // slot 0 is always the next one to fire regardless of how far into today
      // we are. Any slot left over is cancelled so a shrinking horizon can't
      // strand a stale alarm.
      final upcoming = <tz.TZDateTime>[];
      for (final day in days) {
        final fajr = day['Fajr'];
        if (fajr == null) continue;
        final local = tz.TZDateTime.from(fajr, location);
        if (local.isAfter(now)) upcoming.add(local);
      }
      upcoming.sort();

      for (var slot = 0; slot < NotificationIds.horizonDays; slot++) {
        final id = NotificationIds.fajrVoiceFor(slot)!;
        if (slot >= upcoming.length) {
          await _scheduleGateway.cancel(id);
          continue;
        }
        await _scheduleGateway.scheduleFajrVoice(
          id: id,
          title: strings.notification_prayerTitle(prayerLabel),
          body: strings.notification_fajrStartBody(prayerLabel),
          scheduledTime: upcoming[slot],
        );
      }

      if (upcoming.isEmpty) {
        developer.log(
          'JT_NOTIFY fajr_voice skipped reason=no_future_fajr',
          name: 'NotificationService',
        );
      }
    } catch (e) {
      developer.log(
        'JT_NOTIFY error fajr_voice $e',
        name: 'NotificationService',
        error: e,
      );
    }
  }

  static tz.TZDateTime nextTahajjudEndFajrStartNotificationTime({
    required DateTime fajrTime,
    required tz.TZDateTime now,
    required tz.Location location,
  }) {
    final fajrLocal = tz.TZDateTime.from(fajrTime, location);
    return fajrLocal.isAfter(now)
        ? fajrLocal
        : fajrLocal.add(const Duration(days: 1));
  }
}
