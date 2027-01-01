class NotificationIds {
  NotificationIds._();

  /// How many days ahead every reminder type pre-arms alarms for.
  ///
  /// The app can only re-arm from a Dart isolate, and OEM battery managers
  /// (Samsung especially) throttle background work for days at a time. Arming a
  /// week ahead means reminders keep firing even when no background re-arm ever
  /// runs — the horizon is the safety net, not the primary mechanism.
  static const int horizonDays = 7;

  /// Canonical prayer order. Index into this list is the last digit of every
  /// per-day reminder id, so ids stay stable as the horizon grows.
  static const List<String> prayerOrder = [
    'Fajr',
    'Dhuhr',
    'Asr',
    'Maghrib',
    'Isha',
  ];

  static const int _prayerEndBase = 1101;
  static const int _jamaatBase = 2101;
  static const int _fajrVoiceBase = 3101;
  static const int _dayStride = 100;

  /// Prayer-end reminder id for [dayOffset] days from today. Day 0 and day 1
  /// reproduce the historical 1101-1105 / 1201-1205 ids exactly.
  static int? prayerEndFor(int dayOffset, String prayer) =>
      _idFor(_prayerEndBase, dayOffset, prayer);

  /// Jamaat reminder id for [dayOffset] days from today. Day 0 and day 1
  /// reproduce the historical 2101-2105 / 2201-2205 ids exactly.
  static int? jamaatFor(int dayOffset, String prayer) =>
      _idFor(_jamaatBase, dayOffset, prayer);

  /// Fajr-voice id for the Fajr on [date] (3101-3107).
  ///
  /// Keyed by calendar date, not by distance from today, so a re-arm never
  /// reuses the id of an alarm that is due but still held by the phone. Any
  /// [horizonDays] consecutive dates map to distinct ids.
  static int fajrVoiceFor(DateTime date) {
    final dayNumber =
        DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return _fajrVoiceBase + dayNumber % horizonDays;
  }

  /// Every prayer-end id across the horizon — for targeted cancellation.
  static List<int> prayerEndIdsFor(String prayer) =>
      _idsAcrossHorizon(_prayerEndBase, prayer);

  /// Every jamaat id across the horizon — for targeted cancellation.
  /// Never use `cancelAll` for jamaat; see the wipe-race incident in CLAUDE.md.
  static List<int> jamaatIdsFor(String prayer) =>
      _idsAcrossHorizon(_jamaatBase, prayer);

  /// Every jamaat id for every prayer across the horizon.
  static List<int> get allJamaatIds => [
    for (final prayer in prayerOrder) ...jamaatIdsFor(prayer),
  ];

  /// Every fajr-voice id across the horizon.
  static List<int> get allFajrVoiceIds => [
    for (var day = 0; day < horizonDays; day++) _fajrVoiceBase + day,
  ];

  static bool _isValidDay(int dayOffset) =>
      dayOffset >= 0 && dayOffset < horizonDays;

  static int? _idFor(int base, int dayOffset, String prayer) {
    if (!_isValidDay(dayOffset)) return null;
    final index = prayerOrder.indexOf(prayer);
    if (index < 0) return null;
    return base + dayOffset * _dayStride + index;
  }

  static List<int> _idsAcrossHorizon(int base, String prayer) {
    final index = prayerOrder.indexOf(prayer);
    if (index < 0) return const [];
    return [
      for (var day = 0; day < horizonDays; day++)
        base + day * _dayStride + index,
    ];
  }

  static Map<String, int> _dayMap(int base, int dayOffset) => {
    for (final prayer in prayerOrder) prayer: _idFor(base, dayOffset, prayer)!,
  };

  /// Prayer → id map for a single day, in the shape the reminder schedulers'
  /// `idMap` parameter expects.
  static Map<String, int> prayerEndMapFor(int dayOffset) =>
      _dayMap(_prayerEndBase, dayOffset);

  /// Prayer → id map for a single day, in the shape the reminder schedulers'
  /// `idMap` parameter expects.
  static Map<String, int> jamaatMapFor(int dayOffset) =>
      _dayMap(_jamaatBase, dayOffset);

  /// Day-0 aliases, retained so existing call sites and tests keep working.
  static final Map<String, int> prayerEndReminders = _dayMap(_prayerEndBase, 0);

  /// Day-1 aliases, retained so existing call sites and tests keep working.
  static final Map<String, int> prayerEndRemindersTomorrow = _dayMap(
    _prayerEndBase,
    1,
  );

  /// Day-0 aliases, retained so existing call sites and tests keep working.
  static final Map<String, int> jamaatReminders = _dayMap(_jamaatBase, 0);

  /// Day-1 aliases, retained so existing call sites and tests keep working.
  static final Map<String, int> jamaatRemindersTomorrow = _dayMap(
    _jamaatBase,
    1,
  );

  // FCM broadcast notices share a single dynamic range, offset well clear of
  // the reminder ranges above (max 3107). The local id is derived
  // deterministically from the server notifId so a later data-only "tombstone"
  // push can cancel the exact notification it produced.
  static const int _broadcastBase = 4000000;

  static int broadcast(String notifId) {
    return _broadcastBase + (notifId.hashCode & 0x7FFFFF);
  }
}
