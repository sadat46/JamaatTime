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

      final plan = planFajrVoice(days: days, now: now, location: location);

      for (final entry in plan.arm.entries) {
        await _scheduleGateway.scheduleFajrVoice(
          id: entry.key,
          title: strings.notification_prayerTitle(prayerLabel),
          body: strings.notification_fajrStartBody(prayerLabel),
          scheduledTime: entry.value,
        );
      }

      if (plan.stale.isNotEmpty) {
        // cancel() also dismisses a notification already on screen, so only
        // touch ids that still have an alarm waiting.
        final pending = await _scheduleGateway.pendingNotificationRequests();
        for (final request in pending) {
          if (plan.stale.contains(request.id)) {
            await _scheduleGateway.cancel(request.id);
          }
        }
      }

      if (plan.arm.isEmpty) {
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

  /// How long after Fajr its alarm may still be waiting to be delivered.
  /// Honor phones were seen releasing alarms about 40 minutes late.
  static const Duration heldAlarmGrace = Duration(hours: 2);

  /// Splits the fajr-voice ids into those to [arm] and those that are [stale].
  /// The id of a Fajr that passed within [heldAlarmGrace] is in neither: its
  /// alarm may be due but not delivered yet, and replacing or cancelling it
  /// would lose that day's reminder.
  @visibleForTesting
  static ({Map<int, tz.TZDateTime> arm, Set<int> stale}) planFajrVoice({
    required List<Map<String, DateTime?>> days,
    required tz.TZDateTime now,
    required tz.Location location,
  }) {
    final arm = <int, tz.TZDateTime>{};
    final stale = NotificationIds.allFajrVoiceIds.toSet();
    for (final day in days) {
      final fajr = day['Fajr'];
      if (fajr == null) continue;
      final local = tz.TZDateTime.from(fajr, location);
      final id = NotificationIds.fajrVoiceFor(local);
      if (local.isAfter(now)) {
        arm[id] = local;
        stale.remove(id);
      } else if (now.difference(local) <= heldAlarmGrace) {
        stale.remove(id);
      }
    }
    return (arm: arm, stale: stale);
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
