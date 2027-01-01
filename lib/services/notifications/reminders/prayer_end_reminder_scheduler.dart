import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/app_text.dart';
import '../notification_ids.dart';
import '../notification_localization.dart';
import '../notification_schedule_gateway.dart';
import 'notification_reminder_candidate.dart';

class PrayerEndReminderScheduler {
  PrayerEndReminderScheduler({
    required NotificationScheduleGateway scheduleGateway,
    required Future<Locale> Function() localeResolver,
    required tz.Location Function() locationResolver,
    Future<Set<String>> Function()? enabledPrayerKeysResolver,
  }) : _scheduleGateway = scheduleGateway,
       _localeResolver = localeResolver,
       _locationResolver = locationResolver,
       _enabledPrayerKeysResolver = enabledPrayerKeysResolver;

  final NotificationScheduleGateway _scheduleGateway;
  final Future<Locale> Function() _localeResolver;
  final tz.Location Function() _locationResolver;
  final Future<Set<String>> Function()? _enabledPrayerKeysResolver;

  static const Duration reminderOffset = Duration(minutes: 20);

  /// Arms prayer-end reminders across the whole horizon. [dailyPrayerTimes] is
  /// indexed by day offset from today; when omitted it degrades to the
  /// today/tomorrow pair so older call sites keep working.
  Future<void> schedule({
    required Map<String, DateTime?> todayPrayerTimes,
    Map<String, DateTime?>? tomorrowPrayerTimes,
    List<Map<String, DateTime?>>? dailyPrayerTimes,
  }) async {
    try {
      final locale = await _localeResolver();
      final strings = AppText.of(locale);
      final location = _locationResolver();
      final now = tz.TZDateTime.now(location);

      final days = resolveDailyPrayerTimes(
        todayPrayerTimes: todayPrayerTimes,
        tomorrowPrayerTimes: tomorrowPrayerTimes,
        dailyPrayerTimes: dailyPrayerTimes,
      );

      final plan = planPrayerEnd(days: days, now: now, location: location);
      final rawCandidates = plan.candidates;

      final enabled = await _enabledPrayerKeysResolver?.call();
      final candidates = filterByEnabledPrayerKeys(rawCandidates, enabled);

      developer.log(
        'JT_NOTIFY prayer_end candidates=${candidates.length} '
        'skipped=${rawCandidates.length - candidates.length}',
        name: 'NotificationService',
      );

      for (final candidate in candidates) {
        final prayerLabel = localizedPrayerName(locale, candidate.prayerKey);
        await _scheduleGateway.scheduleStandard(
          id: candidate.id,
          title: strings.notification_prayerTitle(prayerLabel),
          body: strings.notification_prayerBody(prayerLabel),
          scheduledTime: candidate.scheduledTime,
          notificationType: 'prayer',
        );
      }
      await _scheduleGateway.cancelWaiting(plan.stale);
    } catch (e) {
      developer.log(
        'Error in schedulePrayerNotifications: $e',
        name: 'NotificationService',
        error: e,
      );
    }
  }

  /// Builds every prayer-end reminder across the horizon.
  ///
  /// Isha ends at the next morning's Fajr, so its reminder takes the id of the
  /// day it rings on. Under the id of the evening before, a re-arm between
  /// midnight and Fajr overwrote the reminder still due that night.
  ///
  /// `stale` holds today's Isha id once that reminder is well past: builds that
  /// used the evening's id may have left tomorrow's reminder armed there.
  @visibleForTesting
  static ({List<NotificationReminderCandidate> candidates, Set<int> stale})
  planPrayerEnd({
    required List<Map<String, DateTime?>> days,
    required tz.TZDateTime now,
    required tz.Location location,
  }) {
    final candidates = <NotificationReminderCandidate>[];
    final stale = <int>{};

    void addIsha(int day, tz.TZDateTime fajr) {
      final id = NotificationIds.prayerEndFor(day, 'Isha');
      if (id == null) return;
      final notifyTime = fajr.subtract(reminderOffset);
      if (notifyTime.isAfter(now)) {
        candidates.add(
          NotificationReminderCandidate(
            prayerKey: 'Isha',
            id: id,
            scheduledTime: notifyTime,
          ),
        );
      } else if (now.difference(notifyTime) > heldAlarmGrace) {
        stale.add(id);
      }
    }

    tz.TZDateTime? lastFajr;
    for (var day = 0; day < days.length; day++) {
      candidates.addAll(
        buildCandidatesWithIds(
          days[day],
          idMap: NotificationIds.prayerEndMapFor(day),
          location: location,
          now: now,
        ).where((candidate) => candidate.prayerKey != 'Isha'),
      );
      final fajr = days[day]['Fajr'];
      lastFajr = fajr == null ? null : tz.TZDateTime.from(fajr, location);
      if (lastFajr != null) addIsha(day, lastFajr);
    }
    // Callers that supply less than the full horizon still get the last night,
    // estimated from that day's Fajr. Past the horizon there is no id for it.
    if (lastFajr != null) {
      addIsha(days.length, lastFajr.add(const Duration(days: 1)));
    }
    return (candidates: candidates, stale: stale);
  }

  static Map<String, DateTime?> calculateNotificationTimes(
    Map<String, DateTime?> prayerTimes, {
    required tz.Location location,
  }) {
    try {
      final localPrayerTimes = _localPrayerTimes(prayerTimes, location);
      return _calculateFromLocalPrayerTimes(localPrayerTimes);
    } catch (_) {
      return {};
    }
  }

  static List<NotificationReminderCandidate> buildFutureReminderCandidates(
    Map<String, DateTime?> prayerTimes, {
    required tz.Location location,
    required tz.TZDateTime now,
  }) {
    return buildCandidatesWithIds(
      prayerTimes,
      idMap: NotificationIds.prayerEndReminders,
      location: location,
      now: now,
    );
  }

  static List<NotificationReminderCandidate> filterByEnabledPrayerKeys(
    List<NotificationReminderCandidate> candidates,
    Set<String>? enabledKeys,
  ) {
    if (enabledKeys == null) return candidates;
    return candidates
        .where((c) => enabledKeys.contains(c.prayerKey))
        .toList();
  }

  static List<NotificationReminderCandidate> buildCandidatesWithIds(
    Map<String, DateTime?> prayerTimes, {
    required Map<String, int> idMap,
    required tz.Location location,
    required tz.TZDateTime now,
  }) {
    final notificationTimes = calculateNotificationTimes(
      prayerTimes,
      location: location,
    );
    final candidates = <NotificationReminderCandidate>[];

    for (final prayerKey in const ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha']) {
      final notifyTime = notificationTimes[prayerKey];
      final id = idMap[prayerKey];
      if (notifyTime == null || id == null || !notifyTime.isAfter(now)) {
        continue;
      }
      candidates.add(
        NotificationReminderCandidate(
          prayerKey: prayerKey,
          id: id,
          scheduledTime: notifyTime,
        ),
      );
    }

    return candidates;
  }

  static Map<String, tz.TZDateTime> _localPrayerTimes(
    Map<String, DateTime?> prayerTimes,
    tz.Location location,
  ) {
    final localPrayerTimes = <String, tz.TZDateTime>{};
    for (final entry in prayerTimes.entries) {
      if (entry.value != null) {
        localPrayerTimes[entry.key] = tz.TZDateTime.from(
          entry.value!,
          location,
        );
      }
    }
    return localPrayerTimes;
  }

  static Map<String, DateTime?> _calculateFromLocalPrayerTimes(
    Map<String, tz.TZDateTime> localPrayerTimes,
  ) {
    final notificationTimes = <String, DateTime?>{};

    if (localPrayerTimes.containsKey('Fajr') &&
        localPrayerTimes.containsKey('Sunrise')) {
      notificationTimes['Fajr'] = localPrayerTimes['Sunrise']!.subtract(
        reminderOffset,
      );
    }

    if (localPrayerTimes.containsKey('Dhuhr') &&
        localPrayerTimes.containsKey('Asr')) {
      notificationTimes['Dhuhr'] = localPrayerTimes['Asr']!.subtract(
        reminderOffset,
      );
    }

    if (localPrayerTimes.containsKey('Asr') &&
        localPrayerTimes.containsKey('Maghrib')) {
      notificationTimes['Asr'] = localPrayerTimes['Maghrib']!.subtract(
        reminderOffset,
      );
    }

    if (localPrayerTimes.containsKey('Maghrib') &&
        localPrayerTimes.containsKey('Isha')) {
      notificationTimes['Maghrib'] = localPrayerTimes['Isha']!.subtract(
        reminderOffset,
      );
    }

    if (localPrayerTimes.containsKey('Isha') &&
        localPrayerTimes.containsKey('Fajr')) {
      final nextDayFajr = localPrayerTimes['Fajr']!.add(
        const Duration(days: 1),
      );
      notificationTimes['Isha'] = nextDayFajr.subtract(reminderOffset);
    }

    return notificationTimes;
  }
}
