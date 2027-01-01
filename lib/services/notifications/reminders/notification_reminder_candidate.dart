import '../notification_ids.dart';

/// How long after its due time an alarm may still be waiting to be delivered.
/// Honor phones were seen releasing alarms about 40 minutes late.
const Duration heldAlarmGrace = Duration(hours: 2);

class NotificationReminderCandidate {
  const NotificationReminderCandidate({
    required this.prayerKey,
    required this.id,
    required this.scheduledTime,
  });

  final String prayerKey;
  final int id;
  final DateTime scheduledTime;
}

/// Normalises the two ways callers supply prayer times into one list indexed by
/// day offset from today. [dailyPrayerTimes] wins when supplied; otherwise the
/// today/tomorrow pair is used, which is what call sites and tests predating the
/// multi-day horizon still pass. Trimmed to [NotificationIds.horizonDays] so a
/// caller cannot arm ids outside the declared range.
List<Map<String, DateTime?>> resolveDailyPrayerTimes({
  required Map<String, DateTime?> todayPrayerTimes,
  Map<String, DateTime?>? tomorrowPrayerTimes,
  List<Map<String, DateTime?>>? dailyPrayerTimes,
}) {
  final days = (dailyPrayerTimes != null && dailyPrayerTimes.isNotEmpty)
      ? dailyPrayerTimes
      : <Map<String, DateTime?>>[
          todayPrayerTimes,
          if (tomorrowPrayerTimes != null) tomorrowPrayerTimes,
        ];
  return days.length > NotificationIds.horizonDays
      ? days.sublist(0, NotificationIds.horizonDays)
      : days;
}
