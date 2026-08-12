import 'dart:async';

import '../../../core/app_locale_controller.dart';
import '../../../core/timezone_bootstrap.dart';
import '../../../models/jamaat_location.dart';
import '../../../models/location_config.dart';
import '../../../services/auto_vibration_service.dart';
import '../../../services/notifications/notification_ids.dart';
import '../../../services/notifications/notification_service.dart';
import '../../../services/notifications/reminders/jamaat_schedule_cache.dart';
import '../../../services/settings_service.dart';

typedef ScheduleAllNotifications =
    Future<bool> Function({
      required Map<String, DateTime?> todayPrayerTimes,
      Map<String, DateTime?>? tomorrowPrayerTimes,
      Map<String, dynamic>? todayJamaatTimes,
      Map<String, dynamic>? tomorrowJamaatTimes,
      List<Map<String, DateTime?>>? dailyPrayerTimes,
    });
typedef RescheduleAutoVibration =
    Future<void> Function(
      Map<String, dynamic>? jamaatTimes, {
      List<Map<String, dynamic>?>? dailyJamaatTimes,
    });
typedef ScheduleJamaatNotifications =
    Future<void> Function({
      Map<String, dynamic>? todayJamaatTimes,
      Map<String, dynamic>? tomorrowJamaatTimes,
    });

class HomeNotificationScheduler {
  HomeNotificationScheduler({
    required NotificationService notificationService,
    ScheduleAllNotifications? scheduleAllNotifications,
    ScheduleJamaatNotifications? scheduleJamaatNotifications,
    RescheduleAutoVibration? rescheduleAutoVibration,
  }) : _notificationService = notificationService,
       _scheduleAllNotifications = scheduleAllNotifications,
       _scheduleJamaatNotifications = scheduleJamaatNotifications,
       _rescheduleAutoVibration = rescheduleAutoVibration;

  final NotificationService _notificationService;
  final ScheduleAllNotifications? _scheduleAllNotifications;
  // Retained for constructor-injection / test wiring even though the
  // standalone jamaat re-arm call has been removed — `scheduleAllNotifications`
  // now drives the entire jamaat path through its `_runScheduleStep`.
  // ignore: unused_field
  final ScheduleJamaatNotifications? _scheduleJamaatNotifications;
  final RescheduleAutoVibration? _rescheduleAutoVibration;

  String? _lastScheduleKey;
  String? _activeScheduleKey;
  _PendingNotificationSchedule? _pendingSchedule;
  bool _isDrainingScheduleQueue = false;
  Completer<void>? _scheduleQueueCompleter;
  int _scheduleVersion = 0;
  DateTime _lastScheduledDate = DateTime.now().subtract(
    const Duration(days: 1),
  );

  void invalidate() {
    _lastScheduleKey = null;
    // Bump the version so the next scheduleKey is distinct from any in-flight
    // request — required now that jamaat data lives in the cache (not the
    // key). Without this, a fresh-from-fetch invalidate() would collide with
    // an in-progress schedule and be dropped by the active-key dedup.
    _scheduleVersion++;
  }

  Future<void> handleSettingsChange({
    required DateTime selectedDate,
    required Map<String, DateTime?> prayerTimes,
    required Map<String, DateTime?>? tomorrowPrayerTimes,
    required Map<String, dynamic>? jamaatTimes,
    Map<String, dynamic>? tomorrowJamaatTimes,
    List<Map<String, DateTime?>>? dailyPrayerTimes,
    required JamaatLocation jamaatLocation,
    required String? currentPlaceName,
    required LocationConfig? locationConfig,
  }) async {
    invalidate();
    await scheduleIfNeeded(
      selectedDate: selectedDate,
      prayerTimes: prayerTimes,
      tomorrowPrayerTimes: tomorrowPrayerTimes,
      dailyPrayerTimes: dailyPrayerTimes,
      jamaatTimes: jamaatTimes,
      tomorrowJamaatTimes: tomorrowJamaatTimes,
      jamaatLocation: jamaatLocation,
      currentPlaceName: currentPlaceName,
      locationConfig: locationConfig,
    );
  }

  Future<void> scheduleIfNeeded({
    required DateTime selectedDate,
    required Map<String, DateTime?> prayerTimes,
    required Map<String, DateTime?>? tomorrowPrayerTimes,
    required Map<String, dynamic>? jamaatTimes,
    Map<String, dynamic>? tomorrowJamaatTimes,
    List<Map<String, DateTime?>>? dailyPrayerTimes,
    required JamaatLocation jamaatLocation,
    required String? currentPlaceName,
    required LocationConfig? locationConfig,
  }) async {
    ensureTimeZonesInitialized();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDateOnly = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );

    if (selectedDateOnly != today) {
      return;
    }

    final scheduleKey = _buildScheduleKey(
      today: today,
      prayerTimes: prayerTimes,
      tomorrowPrayerTimes: tomorrowPrayerTimes,
      jamaatLocation: jamaatLocation,
      currentPlaceName: currentPlaceName,
      locationConfig: locationConfig,
    );
    if (_lastScheduleKey == scheduleKey &&
        !_lastScheduledDate.isBefore(today)) {
      return;
    }

    if (_activeScheduleKey == scheduleKey && _pendingSchedule == null) {
      return _scheduleQueueCompleter?.future ?? Future<void>.value();
    }
    if (_pendingSchedule?.scheduleKey == scheduleKey) {
      return _scheduleQueueCompleter?.future ?? Future<void>.value();
    }

    _pendingSchedule = _PendingNotificationSchedule(
      today: today,
      scheduleKey: scheduleKey,
      prayerTimes: Map<String, DateTime?>.from(prayerTimes),
      tomorrowPrayerTimes: tomorrowPrayerTimes == null
          ? null
          : Map<String, DateTime?>.from(tomorrowPrayerTimes),
      dailyPrayerTimes: dailyPrayerTimes == null
          ? null
          : [for (final day in dailyPrayerTimes) Map<String, DateTime?>.from(day)],
      jamaatTimes: jamaatTimes == null
          ? null
          : Map<String, dynamic>.from(jamaatTimes),
      tomorrowJamaatTimes: tomorrowJamaatTimes == null
          ? null
          : Map<String, dynamic>.from(tomorrowJamaatTimes),
      jamaatScope: jamaatLocation.scopeKey,
      locationConfig: locationConfig,
    );

    if (_isDrainingScheduleQueue) {
      return _scheduleQueueCompleter?.future ?? Future<void>.value();
    }

    return _drainScheduleQueue();
  }

  Future<void> _drainScheduleQueue() async {
    _isDrainingScheduleQueue = true;
    final completer = Completer<void>();
    _scheduleQueueCompleter = completer;

    try {
      while (_pendingSchedule != null) {
        final schedule = _pendingSchedule!;
        _pendingSchedule = null;
        _activeScheduleKey = schedule.scheduleKey;

        try {
          await _executeSchedule(schedule);
        } catch (_) {
          // Notification scheduling is best-effort from the home screen.
        }
      }

      completer.complete();
    } catch (_) {
      // Notification scheduling is best-effort from the home screen.
    } finally {
      if (!completer.isCompleted) {
        completer.complete();
      }
      _activeScheduleKey = null;
      _isDrainingScheduleQueue = false;
      _scheduleQueueCompleter = null;
    }
  }

  Future<void> _executeSchedule(_PendingNotificationSchedule schedule) async {
    final scheduleAll =
        _scheduleAllNotifications ??
        _notificationService.scheduleAllNotifications;
    final scheduled = await scheduleAll(
      todayPrayerTimes: schedule.prayerTimes,
      tomorrowPrayerTimes: schedule.tomorrowPrayerTimes,
      todayJamaatTimes: schedule.jamaatTimes,
      tomorrowJamaatTimes: schedule.tomorrowJamaatTimes,
      dailyPrayerTimes: schedule.dailyPrayerTimes,
    );

    final isLatestRequest = _pendingSchedule == null;

    if (scheduled && isLatestRequest) {
      _lastScheduleKey = schedule.scheduleKey;
      _lastScheduledDate = schedule.today;
    }

    if (isLatestRequest) {
      await (_rescheduleAutoVibration ?? AutoVibrationService().reschedule)
          .call(
            schedule.jamaatTimes,
            dailyJamaatTimes: await _resolveDailyJamaat(schedule),
          );
    }

    if (scheduled) {
      try {
        await SettingsService().recordRearmOutcome(
          result: 'ok',
          armedThrough: schedule.today.add(
            Duration(days: schedule.dailyPrayerTimes?.length ?? 2),
          ),
        );
      } catch (_) {
        // Telemetry only — never let it disturb the schedule path.
      }
    }
  }

  /// Jamaat times for the whole horizon, from the same persistent cache the
  /// jamaat reminder scheduler reads, so vibration windows and reminders can
  /// never disagree about which days are covered.
  Future<List<Map<String, dynamic>?>?> _resolveDailyJamaat(
    _PendingNotificationSchedule schedule,
  ) async {
    final scope = schedule.jamaatScope;
    if (scope == null) return null;
    try {
      final cached = await JamaatScheduleCache.instance.readHorizon(
        scope: scope,
        startDate: schedule.today,
        days: NotificationIds.horizonDays,
      );
      return [
        for (var day = 0; day < cached.length; day++)
          switch (day) {
            0 when schedule.jamaatTimes?.isNotEmpty ?? false =>
              schedule.jamaatTimes,
            1 when schedule.tomorrowJamaatTimes?.isNotEmpty ?? false =>
              schedule.tomorrowJamaatTimes,
            _ => cached[day],
          },
      ];
    } catch (_) {
      // Vibration falls back to the single-day path below.
      return null;
    }
  }

  String _buildScheduleKey({
    required DateTime today,
    required Map<String, DateTime?> prayerTimes,
    required Map<String, DateTime?>? tomorrowPrayerTimes,
    required JamaatLocation jamaatLocation,
    required String? currentPlaceName,
    required LocationConfig? locationConfig,
  }) {
    final prayerPart = ['Fajr', 'Sunrise', 'Dhuhr', 'Asr', 'Maghrib', 'Isha']
        .map(
          (name) => '$name:${prayerTimes[name]?.millisecondsSinceEpoch ?? 0}',
        )
        .join('|');
    final tomorrowPart = tomorrowPrayerTimes == null
        ? 'no-tomorrow'
        : ['Fajr', 'Sunrise', 'Dhuhr', 'Asr', 'Maghrib', 'Isha']
              .map(
                (name) =>
                    '$name:${tomorrowPrayerTimes[name]?.millisecondsSinceEpoch ?? 0}',
              )
              .join('|');
    final configPart = locationConfig == null
        ? 'no-config'
        : [
            locationConfig.country.name,
            locationConfig.cityName,
            locationConfig.latitude,
            locationConfig.longitude,
            locationConfig.timezone,
          ].join(':');
    final jamaatPart = [
      jamaatLocation.source.name,
      jamaatLocation.city ?? '',
    ].join(':');
    return [
      today.millisecondsSinceEpoch,
      jamaatPart,
      currentPlaceName ?? '',
      AppLocaleController.instance.current.languageCode,
      _scheduleVersion,
      configPart,
      prayerPart,
      tomorrowPart,
    ].join('::');
  }
}

class _PendingNotificationSchedule {
  const _PendingNotificationSchedule({
    required this.today,
    required this.scheduleKey,
    required this.prayerTimes,
    required this.tomorrowPrayerTimes,
    required this.dailyPrayerTimes,
    required this.jamaatTimes,
    required this.tomorrowJamaatTimes,
    required this.jamaatScope,
    required this.locationConfig,
  });

  final DateTime today;
  final String scheduleKey;
  final Map<String, DateTime?> prayerTimes;
  final Map<String, DateTime?>? tomorrowPrayerTimes;
  final List<Map<String, DateTime?>>? dailyPrayerTimes;
  final Map<String, dynamic>? jamaatTimes;
  final Map<String, dynamic>? tomorrowJamaatTimes;
  final String? jamaatScope;
  final LocationConfig? locationConfig;
}
