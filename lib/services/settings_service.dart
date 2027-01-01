import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';

import '../core/locale_prefs.dart';
import '../core/timezone_bootstrap.dart';
import '../models/jamaat_location.dart';
import '../models/prayer_location.dart';

class SettingsService {
  SettingsService._();
  static final SettingsService _instance = SettingsService._();
  factory SettingsService() => _instance;

  static const int defaultBangladeshHijriOffsetDays = -1;

  static const String _themeKey = 'theme_mode';
  static const String _madhabKey = 'madhab';
  static const String _localeKey = 'app_locale';
  static const String _themeIndexKey = 'theme_index';
  static const String _keyNotificationSoundMode = 'notification_sound_mode';
  static const String _keyPrayerNotificationSoundMode =
      'prayer_notification_sound_mode';
  static const String _keyJamaatNotificationSoundMode =
      'jamaat_notification_sound_mode';
  static const String _keyFajrVoiceNotificationEnabled =
      'fajr_voice_notification_enabled';
  static const Map<String, String> _keyPrayerReminderEnabled = {
    'Fajr': 'prayer_reminder_enabled_fajr',
    'Dhuhr': 'prayer_reminder_enabled_dhuhr',
    'Asr': 'prayer_reminder_enabled_asr',
    'Maghrib': 'prayer_reminder_enabled_maghrib',
    'Isha': 'prayer_reminder_enabled_isha',
  };
  static const List<String> prayerReminderKeys = [
    'Fajr',
    'Dhuhr',
    'Asr',
    'Maghrib',
    'Isha',
  ];
  static const String _keyNotificationSoundDefaultMigratedV2 =
      'notification_sound_default_migrated_v2';
  static const String _keyBangladeshHijriOffsetDays =
      'bangladesh_hijri_offset_days';
  static const String _keyAutoVibrationEnabled = 'auto_vibration_enabled';
  static const String _keyAutoVibrationMinutesBefore =
      'auto_vibration_minutes_before';
  static const String _keyAutoVibrationMinutesAfter =
      'auto_vibration_minutes_after';
  static const String _keySetupComplete = 'setup_complete';
  static const String _keyHonorAppLaunchPromptShown =
      'honor_app_launch_prompt_shown';
  static const String _keyBatteryOptimizationPromptShown =
      'battery_optimization_prompt_shown';
  static const String _keyLastRearmEpochMs = 'last_rearm_epoch_ms';
  static const String _keyLastRearmResult = 'last_rearm_result';
  static const String _keyArmedThroughEpochMs = 'armed_through_epoch_ms';
  static const String _keyLastWidgetWriteEpochMs = 'last_widget_write_epoch_ms';
  static const String _keyLastWidgetWriteResult = 'last_widget_write_result';
  static const String _keyUpdateLastCheckMs = 'app_update_last_check_ms';
  static const String _keyUpdateSnoozedCode = 'app_update_snoozed_code';
  static const String _keyUpdateSnoozedUntilMs = 'app_update_snoozed_until_ms';
  static const int defaultAutoVibrationMinutesBefore = 5;
  static const int defaultAutoVibrationMinutesAfter = 15;
  static const int maxAutoVibrationMinutesBefore = 20;
  static const int maxAutoVibrationMinutesAfter = 25;
  static const int _defaultNotificationSoundMode = 3; // Custom 2 sound
  final StreamController<void> _controller = StreamController.broadcast();

  // Cached SharedPreferences instance
  static SharedPreferences? _prefsInstance;

  Stream<void> get onSettingsChanged => _controller.stream;

  /// Get cached SharedPreferences instance (reduces disk I/O)
  Future<SharedPreferences> get _prefs async {
    _prefsInstance ??= await SharedPreferences.getInstance();
    return _prefsInstance!;
  }

  Future<bool> isDarkMode() async {
    final prefs = await _prefs;
    return prefs.getString(_themeKey) == 'dark';
  }

  Future<void> setDarkMode(bool dark) async {
    final prefs = await _prefs;
    await prefs.setString(_themeKey, dark ? 'dark' : 'light');
    _controller.add(null);
  }

  Future<String> getMadhab() async {
    final prefs = await _prefs;
    return prefs.getString(_madhabKey) ?? 'hanafi';
  }

  Future<void> setMadhab(String madhab) async {
    final prefs = await _prefs;
    await prefs.setString(_madhabKey, madhab);
    _controller.add(null);
  }

  Future<String> getLocale() async {
    final prefs = await _prefs;
    return prefs.getString(_localeKey) ?? LocalePrefs.defaultCode;
  }

  Future<void> setLocale(String code) async {
    assert(_localeKey == LocalePrefs.key, 'locale key parity');
    final prefs = await _prefs;
    await prefs.setString(_localeKey, code);
    _controller.add(null);
  }

  Future<int> getThemeIndex() async {
    final prefs = await _prefs;
    return prefs.getInt(_themeIndexKey) ?? 2;
  }

  Future<void> setThemeIndex(int idx) async {
    final prefs = await _prefs;
    await prefs.setInt(_themeIndexKey, idx);
    _controller.add(null);
  }

  Future<int> getNotificationSoundMode() async {
    final prefs = await _prefs;
    return prefs.getInt(_keyNotificationSoundMode) ??
        _defaultNotificationSoundMode;
  }

  Future<void> setNotificationSoundMode(int mode) async {
    final prefs = await _prefs;
    await prefs.setInt(_keyNotificationSoundMode, mode);
    // Notify listeners that notification settings have changed
    _controller.add(null);
  }

  // Prayer notification sound mode methods
  Future<int> getPrayerNotificationSoundMode() async {
    final prefs = await _prefs;
    return prefs.getInt(_keyPrayerNotificationSoundMode) ??
        _defaultNotificationSoundMode;
  }

  Future<void> setPrayerNotificationSoundMode(int mode) async {
    final prefs = await _prefs;
    await prefs.setInt(_keyPrayerNotificationSoundMode, mode);
    // Notify listeners that notification settings have changed
    _controller.add(null);
  }

  // Jamaat notification sound mode methods
  Future<int> getJamaatNotificationSoundMode() async {
    final prefs = await _prefs;
    return prefs.getInt(_keyJamaatNotificationSoundMode) ??
        _defaultNotificationSoundMode;
  }

  Future<void> setJamaatNotificationSoundMode(int mode) async {
    final prefs = await _prefs;
    await prefs.setInt(_keyJamaatNotificationSoundMode, mode);
    // Notify listeners that notification settings have changed
    _controller.add(null);
  }

  Future<bool> getFajrVoiceNotificationEnabled() async {
    final prefs = await _prefs;
    return prefs.getBool(_keyFajrVoiceNotificationEnabled) ?? false;
  }

  Future<void> setFajrVoiceNotificationEnabled(bool enabled) async {
    final prefs = await _prefs;
    await prefs.setBool(_keyFajrVoiceNotificationEnabled, enabled);
    _controller.add(null);
  }

  Future<bool> getPrayerReminderEnabled(String prayerKey) async {
    final key = _keyPrayerReminderEnabled[prayerKey];
    if (key == null) return true;
    final prefs = await _prefs;
    return prefs.getBool(key) ?? true;
  }

  Future<void> setPrayerReminderEnabled(String prayerKey, bool enabled) async {
    final key = _keyPrayerReminderEnabled[prayerKey];
    if (key == null) return;
    final prefs = await _prefs;
    await prefs.setBool(key, enabled);
    _controller.add(null);
  }

  Future<Set<String>> getEnabledPrayerReminderKeys() async {
    final prefs = await _prefs;
    return {
      for (final entry in _keyPrayerReminderEnabled.entries)
        if (prefs.getBool(entry.value) ?? true) entry.key,
    };
  }

  /// One-time migration to switch default notification sound to Custom 2.
  Future<void> migrateNotificationSoundDefaultsToCustom2() async {
    final prefs = await _prefs;
    final hasMigrated =
        prefs.getBool(_keyNotificationSoundDefaultMigratedV2) ?? false;
    if (hasMigrated) {
      return;
    }

    await prefs.setInt(
      _keyPrayerNotificationSoundMode,
      _defaultNotificationSoundMode,
    );
    await prefs.setInt(
      _keyJamaatNotificationSoundMode,
      _defaultNotificationSoundMode,
    );
    await prefs.setInt(
      _keyNotificationSoundMode,
      _defaultNotificationSoundMode,
    );
    await prefs.setBool(_keyNotificationSoundDefaultMigratedV2, true);
    _controller.add(null);
  }

  Future<int> getBangladeshHijriOffsetDays() async {
    final prefs = await _prefs;
    return prefs.getInt(_keyBangladeshHijriOffsetDays) ??
        defaultBangladeshHijriOffsetDays;
  }

  Future<void> setBangladeshHijriOffsetDays(int days) async {
    final prefs = await _prefs;
    await prefs.setInt(_keyBangladeshHijriOffsetDays, days);
    _controller.add(null);
  }

  /// Whether the one-time "allow background activity" explainer has been shown.
  /// Asked once only — the same status is always reachable from Settings.
  Future<bool> getBatteryOptimizationPromptShown() async {
    final prefs = await _prefs;
    return prefs.getBool(_keyBatteryOptimizationPromptShown) ?? false;
  }

  Future<void> setBatteryOptimizationPromptShown(bool shown) async {
    final prefs = await _prefs;
    await prefs.setBool(_keyBatteryOptimizationPromptShown, shown);
  }

  /// Whether the one-time Honor/Huawei "App launch" guide has been shown. The
  /// phone does not expose that setting's state, so it cannot be re-checked.
  Future<bool> getHonorAppLaunchPromptShown() async {
    final prefs = await _prefs;
    return prefs.getBool(_keyHonorAppLaunchPromptShown) ?? false;
  }

  Future<void> setHonorAppLaunchPromptShown(bool shown) async {
    final prefs = await _prefs;
    await prefs.setBool(_keyHonorAppLaunchPromptShown, shown);
  }

  /// Records the outcome of a re-arm pass (background worker or foreground
  /// scheduler) so the settings screen can show reminder health without adb.
  ///
  /// Deliberately does NOT fire [onSettingsChanged]: the settings listener
  /// itself triggers a re-arm, and recording from inside a re-arm would loop.
  Future<void> recordRearmOutcome({
    required String result,
    DateTime? armedThrough,
  }) async {
    final prefs = await _prefs;
    await prefs.setInt(
      _keyLastRearmEpochMs,
      DateTime.now().millisecondsSinceEpoch,
    );
    await prefs.setString(_keyLastRearmResult, result);
    if (armedThrough != null) {
      await prefs.setInt(
        _keyArmedThroughEpochMs,
        armedThrough.millisecondsSinceEpoch,
      );
    }
  }

  Future<({DateTime? lastRearm, String? result, DateTime? armedThrough})>
  getRearmHealth() async {
    final prefs = await _prefs;
    final last = prefs.getInt(_keyLastRearmEpochMs);
    final through = prefs.getInt(_keyArmedThroughEpochMs);
    return (
      lastRearm: last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last),
      result: prefs.getString(_keyLastRearmResult),
      armedThrough: through == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(through),
    );
  }

  /// Records whether the widget payload write landed. On a release build
  /// `run-as` cannot read HomeWidgetPreferences, so this is the only way a
  /// stale-widget report is diagnosable without a debug install.
  ///
  /// Like [recordRearmOutcome], deliberately does not fire [onSettingsChanged].
  Future<void> recordWidgetWriteOutcome({required String result}) async {
    final prefs = await _prefs;
    await prefs.setInt(
      _keyLastWidgetWriteEpochMs,
      DateTime.now().millisecondsSinceEpoch,
    );
    await prefs.setString(_keyLastWidgetWriteResult, result);
  }

  Future<({DateTime? lastWrite, String? result})> getWidgetWriteHealth() async {
    final prefs = await _prefs;
    final last = prefs.getInt(_keyLastWidgetWriteEpochMs);
    return (
      lastWrite: last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last),
      result: prefs.getString(_keyLastWidgetWriteResult),
    );
  }

  Future<bool> getAutoVibrationEnabled() async {
    final prefs = await _prefs;
    return prefs.getBool(_keyAutoVibrationEnabled) ?? false;
  }

  Future<void> setAutoVibrationEnabled(bool enabled) async {
    final prefs = await _prefs;
    await prefs.setBool(_keyAutoVibrationEnabled, enabled);
    _controller.add(null);
  }

  Future<int> getAutoVibrationMinutesBefore() async {
    final prefs = await _prefs;
    return prefs.getInt(_keyAutoVibrationMinutesBefore) ??
        defaultAutoVibrationMinutesBefore;
  }

  Future<void> setAutoVibrationMinutesBefore(int minutes) async {
    final clamped = minutes.clamp(0, maxAutoVibrationMinutesBefore);
    final prefs = await _prefs;
    await prefs.setInt(_keyAutoVibrationMinutesBefore, clamped);
    _controller.add(null);
  }

  Future<int> getAutoVibrationMinutesAfter() async {
    final prefs = await _prefs;
    return prefs.getInt(_keyAutoVibrationMinutesAfter) ??
        defaultAutoVibrationMinutesAfter;
  }

  Future<void> setAutoVibrationMinutesAfter(int minutes) async {
    final clamped = minutes.clamp(0, maxAutoVibrationMinutesAfter);
    final prefs = await _prefs;
    await prefs.setInt(_keyAutoVibrationMinutesAfter, clamped);
    _controller.add(null);
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Split prayer / Jamaat location state (Phase 1 of PRAYER_LOCATION_FIX_PLAN).
  // Old keys (selected_city, is_gps_mode, last_latitude/longitude) are
  // intentionally not read here — Phase 1 ships a fresh-start migration.
  // ──────────────────────────────────────────────────────────────────────────

  Future<PrayerLocation?> getPrayerLocation() async {
    final prefs = await _prefs;
    return PrayerLocation.migrateUnsetZone(
      prefs,
      PrayerLocation.readFromPrefs(prefs),
      resolveDeviceTimeZone,
    );
  }

  Future<void> setPrayerLocation(PrayerLocation location) async {
    final prefs = await _prefs;
    await location.writeToPrefs(prefs);
    _controller.add(null);
  }

  Future<JamaatLocation> getJamaatLocation() async {
    final prefs = await _prefs;
    return JamaatLocation.readFromPrefs(prefs) ?? JamaatLocation.empty;
  }

  Future<void> setJamaatLocation(JamaatLocation location) async {
    final prefs = await _prefs;
    await location.writeToPrefs(prefs);
    _controller.add(null);
  }

  /// First-run welcome screen has been dismissed at least once.
  Future<bool> getSetupComplete() async {
    final prefs = await _prefs;
    return prefs.getBool(_keySetupComplete) ?? false;
  }

  Future<void> setSetupComplete(bool value) async {
    final prefs = await _prefs;
    await prefs.setBool(_keySetupComplete, value);
    _controller.add(null);
  }

  // In-app updater bookkeeping. Deliberately silent on [onSettingsChanged]:
  // nothing in the UI or the reminder schedule depends on it.

  Future<int?> getUpdateLastCheckMs() async =>
      (await _prefs).getInt(_keyUpdateLastCheckMs);

  Future<void> setUpdateLastCheckMs(int? value) async {
    final prefs = await _prefs;
    if (value == null) {
      await prefs.remove(_keyUpdateLastCheckMs);
    } else {
      await prefs.setInt(_keyUpdateLastCheckMs, value);
    }
  }

  Future<int?> getUpdateSnoozedCode() async =>
      (await _prefs).getInt(_keyUpdateSnoozedCode);

  Future<int?> getUpdateSnoozedUntilMs() async =>
      (await _prefs).getInt(_keyUpdateSnoozedUntilMs);

  Future<void> setUpdateSnooze({
    required int versionCode,
    required int untilMs,
  }) async {
    final prefs = await _prefs;
    await prefs.setInt(_keyUpdateSnoozedCode, versionCode);
    await prefs.setInt(_keyUpdateSnoozedUntilMs, untilMs);
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Local Mosque Jamaat overrides (Phase 4). Stored as a single JSON string
  // keyed by day of the year (MM-DD); device-local only, never uploaded.
  // ──────────────────────────────────────────────────────────────────────────

  static const String _keyLocalJamaatOverrides = 'local_jamaat_overrides';

  Future<String?> getLocalJamaatOverridesRaw() async {
    final prefs = await _prefs;
    return prefs.getString(_keyLocalJamaatOverrides);
  }

  Future<void> setLocalJamaatOverridesRaw(String? value) async {
    final prefs = await _prefs;
    if (value == null || value.isEmpty) {
      await prefs.remove(_keyLocalJamaatOverrides);
    } else {
      await prefs.setString(_keyLocalJamaatOverrides, value);
    }
    _controller.add(null);
  }
}
