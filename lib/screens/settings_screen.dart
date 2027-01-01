import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../core/app_locale_controller.dart';
import '../core/app_version.dart';
import '../core/feature_flags.dart';
import '../features/family_safety/presentation/family_safety_page.dart';
import '../features/family_safety/presentation/privacy_explanation_page.dart';
import '../l10n/app_localizations.dart';
import '../services/auto_vibration_service.dart';
import '../services/battery_optimization_service.dart';
import '../services/honor_power_service.dart';
import '../services/notifications/notification_service.dart';
import '../services/settings_service.dart';
import '../widgets/honor_app_launch_guide.dart';
import 'local_jamaat_edit_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  static const Color _brandGreen = Color(0xFF388E3C);

  final SettingsService _settingsService = SettingsService();
  final NotificationService _notificationService = NotificationService();
  final AutoVibrationService _autoVibrationService = AutoVibrationService();

  String _madhab = 'hanafi';
  String _locale = 'bn';
  int _bangladeshHijriOffsetDays =
      SettingsService.defaultBangladeshHijriOffsetDays;
  int _prayerNotificationSoundMode =
      0; // 0: Custom1, 1: System, 2: None, 3: Custom2, 4: Custom3
  int _jamaatNotificationSoundMode =
      0; // 0: Custom1, 1: System, 2: None, 3: Custom2, 4: Custom3
  bool _fajrVoiceNotificationEnabled = false;
  Map<String, bool> _prayerReminderEnabled = {
    for (final k in SettingsService.prayerReminderKeys) k: true,
  };
  bool _exactAlarmsGranted = true;
  bool _batteryOptimizationIgnored = true;
  bool _isHonorDevice = false;
  ({DateTime? lastRearm, String? result, DateTime? armedThrough})
  _rearmHealth = (lastRearm: null, result: null, armedThrough: null);
  bool _autoVibrationEnabled = false;
  int _autoVibrationMinutesBefore =
      SettingsService.defaultAutoVibrationMinutesBefore;
  int _autoVibrationMinutesAfter =
      SettingsService.defaultAutoVibrationMinutesAfter;
  bool _autoVibrationDndAccessGranted = false;
  bool _autoVibrationPendingEnable = false;
  bool _loading = true;
  String _appVersion = '';
  VoidCallback? _activeSubpageRefresh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSettings();
    _loadAppVersion();
  }

  @override
  void dispose() {
    _activeSubpageRefresh = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // After the user returns from Android permission pages, sync the displayed
    // statuses with the OS-level state.
    if (state == AppLifecycleState.resumed) {
      _refreshExactAlarmsStatus();
      _refreshBatteryOptimizationStatus();
      _refreshAutoVibrationDndAccess();
      _resolvePendingAutoVibrationEnable();
      _refreshRearmHealth();
    }
  }

  Future<void> _refreshRearmHealth() async {
    final health = await _settingsService.getRearmHealth();
    if (!mounted) return;
    setState(() => _rearmHealth = health);
    _refreshOpenSubpage();
  }

  Future<void> _resolvePendingAutoVibrationEnable() async {
    if (!_autoVibrationPendingEnable || !Platform.isAndroid) return;
    final granted = await _autoVibrationService.hasDndAccess();
    if (!mounted) return;
    setState(() => _autoVibrationDndAccessGranted = granted);
    _refreshOpenSubpage();
    if (!granted) return;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    await _settingsService.setAutoVibrationEnabled(true);
    if (!mounted) return;
    setState(() {
      _autoVibrationEnabled = true;
      _autoVibrationPendingEnable = false;
    });
    _refreshOpenSubpage();
    _showAutoVibrationSnackBar(scaffoldMessenger, enabled: true);
  }

  void _showAutoVibrationSnackBar(
    ScaffoldMessengerState scaffoldMessenger, {
    required bool enabled,
  }) {
    final message = enabled
        ? _tr('অটো ভাইব্রেশন চালু করা হয়েছে।', 'Auto vibration turned on.')
        : _tr('অটো ভাইব্রেশন বন্ধ করা হয়েছে।', 'Auto vibration turned off.');
    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _loadSettings() async {
    final madhab = await _settingsService.getMadhab();
    final locale = await _settingsService.getLocale();
    final bangladeshHijriOffset = await _settingsService
        .getBangladeshHijriOffsetDays();
    final prayerSoundMode = await _settingsService
        .getPrayerNotificationSoundMode();
    final jamaatSoundMode = await _settingsService
        .getJamaatNotificationSoundMode();
    final fajrVoiceEnabled = await _settingsService
        .getFajrVoiceNotificationEnabled();
    final enabledPrayerKeys = await _settingsService
        .getEnabledPrayerReminderKeys();
    final exactAlarms = Platform.isAndroid
        ? await _notificationService.refreshExactAlarmsAvailable()
        : true;
    final batteryIgnored = Platform.isAndroid
        ? await BatteryOptimizationService.isIgnoring()
        : true;
    final isHonorDevice = await HonorPowerService.isAffectedDevice();
    final autoVibrationEnabled = await _settingsService
        .getAutoVibrationEnabled();
    final autoVibrationBefore = await _settingsService
        .getAutoVibrationMinutesBefore();
    final autoVibrationAfter = await _settingsService
        .getAutoVibrationMinutesAfter();
    final autoVibrationDndAccess = Platform.isAndroid
        ? await _autoVibrationService.hasDndAccess()
        : false;
    final rearmHealth = await _settingsService.getRearmHealth();

    if (!mounted) return;
    setState(() {
      _madhab = madhab;
      _locale = locale;
      _bangladeshHijriOffsetDays = bangladeshHijriOffset;
      _prayerNotificationSoundMode = prayerSoundMode;
      _jamaatNotificationSoundMode = jamaatSoundMode;
      _fajrVoiceNotificationEnabled = fajrVoiceEnabled;
      _prayerReminderEnabled = {
        for (final k in SettingsService.prayerReminderKeys)
          k: enabledPrayerKeys.contains(k),
      };
      _exactAlarmsGranted = exactAlarms;
      _batteryOptimizationIgnored = batteryIgnored;
      _isHonorDevice = isHonorDevice;
      _rearmHealth = rearmHealth;
      _autoVibrationEnabled = autoVibrationEnabled;
      _autoVibrationMinutesBefore = autoVibrationBefore;
      _autoVibrationMinutesAfter = autoVibrationAfter;
      _autoVibrationDndAccessGranted = autoVibrationDndAccess;
      _loading = false;
    });
    _refreshOpenSubpage();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _appVersion = AppVersion.label(
          version: info.version,
          buildNumber: info.buildNumber,
        );
      });
      _refreshOpenSubpage();
    } catch (_) {
      // Version is supplemental; keep the About page usable if unavailable.
    }
  }

  Future<void> _refreshExactAlarmsStatus() async {
    if (!Platform.isAndroid) return;
    final granted = await _notificationService.refreshExactAlarmsAvailable();
    if (!mounted) return;
    setState(() => _exactAlarmsGranted = granted);
    _refreshOpenSubpage();
  }

  Future<void> _refreshBatteryOptimizationStatus() async {
    if (!Platform.isAndroid) return;
    final ignored = await BatteryOptimizationService.isIgnoring();
    if (!mounted) return;
    setState(() => _batteryOptimizationIgnored = ignored);
    _refreshOpenSubpage();
  }

  Future<void> _openBatteryOptimizationSettings() async {
    if (!Platform.isAndroid) return;
    await BatteryOptimizationService.openSettings();
    await _refreshBatteryOptimizationStatus();
  }

  Future<void> _refreshAutoVibrationDndAccess() async {
    if (!Platform.isAndroid) return;
    final granted = await _autoVibrationService.hasDndAccess();
    if (!mounted) return;
    setState(() => _autoVibrationDndAccessGranted = granted);
    _refreshOpenSubpage();
  }

  Future<void> _openExactAlarmsSettings() async {
    if (!Platform.isAndroid) return;
    if (_exactAlarmsGranted) {
      await _notificationService.openExactAlarmSettings();
    } else {
      await _notificationService.requestExactAlarmsPermission();
    }
    // The grant flow opens the system settings page; user returns to the app
    // afterward. Re-check on next frame to reflect their choice.
    await _refreshExactAlarmsStatus();
  }

  Future<void> _openAutoVibrationDndSettings() async {
    if (!Platform.isAndroid) return;
    await _autoVibrationService.openDndSettings();
    await _refreshAutoVibrationDndAccess();
  }

  Future<void> _updateLocale(String code) async {
    await _settingsService.setLocale(code);
    await AppLocaleController.instance.set(code);
    if (!mounted) return;
    setState(() => _locale = code);
    _refreshOpenSubpage();
  }

  void _refreshOpenSubpage() {
    _activeSubpageRefresh?.call();
  }

  Future<void> _updateMadhab(String value) async {
    await _settingsService.setMadhab(value);
    if (!mounted) return;
    setState(() => _madhab = value);
    _refreshOpenSubpage();
  }

  Future<void> _updateBangladeshHijriOffset(int value) async {
    await _settingsService.setBangladeshHijriOffsetDays(value);
    if (!mounted) return;
    setState(() => _bangladeshHijriOffsetDays = value);
    _refreshOpenSubpage();
  }

  String _tr(String bn, String en) => _locale == 'en' ? en : bn;

  String _soundModeLabel(int value) {
    switch (value) {
      case 1:
        return _tr('সিস্টেম সাউন্ড', 'System sound');
      case 2:
        return _tr('নিঃশব্দ', 'No sound');
      case 3:
        return _tr('কল সাউন্ড শর্ট ১', 'Call Sound Short 1');
      case 4:
        return _tr('কল সাউন্ড শর্ট ২', 'Call Sound short 2');
      default:
        return _tr('আযান সাউন্ড', 'Adhan sound');
    }
  }

  String _hijriOffsetLabel(int value) {
    final dayWord = _tr('দিন', 'day');
    final dayWordPlural = _tr('দিন', 'days');
    final suffix = value.abs() == 1 ? dayWord : dayWordPlural;
    if (value == 0) {
      return '0 $suffix';
    }
    if (value > 0) {
      return '+$value $suffix';
    }
    return '$value $suffix';
  }

  String _madhabLabel(String value) {
    return value == 'shafi' ? _tr('শাফেয়ী', 'Shafi') : _tr('হানাফি', 'Hanafi');
  }

  String _localeLabel(String value) {
    return value == 'en'
        ? AppLocalizations.of(context).settings_languageEnglish
        : AppLocalizations.of(context).settings_languageBangla;
  }

  String _autoVibrationWindowLabel() {
    return _tr(
      '$_autoVibrationMinutesBefore মিনিট আগে, $_autoVibrationMinutesAfter মিনিট পরে',
      '${_autoVibrationMinutesBefore}m before, ${_autoVibrationMinutesAfter}m after',
    );
  }

  String _prayerLabel(String key) {
    switch (key) {
      case 'Fajr':
        return _tr('ফজর', 'Fajr');
      case 'Dhuhr':
        return _tr('যোহর', 'Dhuhr');
      case 'Asr':
        return _tr('আসর', 'Asr');
      case 'Maghrib':
        return _tr('মাগরিব', 'Maghrib');
      case 'Isha':
        return _tr('এশা', 'Isha');
      default:
        return key;
    }
  }

  Future<void> _updatePrayerReminderEnabled(
    String prayerKey,
    bool enabled,
  ) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    await _settingsService.setPrayerReminderEnabled(prayerKey, enabled);
    if (!enabled) {
      await _notificationService.cancelPrayerEndReminder(prayerKey);
    }
    if (!mounted) return;
    setState(() => _prayerReminderEnabled[prayerKey] = enabled);
    _refreshOpenSubpage();
    final prayerName = _prayerLabel(prayerKey);
    final message = enabled
        ? _tr(
            '$prayerName রিমাইন্ডার চালু করা হয়েছে।',
            '$prayerName reminder turned on.',
          )
        : _tr(
            '$prayerName রিমাইন্ডার বন্ধ করা হয়েছে।',
            '$prayerName reminder turned off.',
          );
    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _updatePrayerSoundMode(int value) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    await _settingsService.setPrayerNotificationSoundMode(value);
    if (!mounted) return;
    setState(() => _prayerNotificationSoundMode = value);
    _refreshOpenSubpage();
    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text(
          _tr(
            'নামাজ রিমাইন্ডার সাউন্ড আপডেট হয়েছে।',
            'Prayer reminder sound updated.',
          ),
        ),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _updateJamaatSoundMode(int value) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    await _settingsService.setJamaatNotificationSoundMode(value);
    if (!mounted) return;
    setState(() => _jamaatNotificationSoundMode = value);
    _refreshOpenSubpage();
    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text(
          _tr(
            'জামাত রিমাইন্ডার সাউন্ড আপডেট হয়েছে।',
            'Jamaat reminder sound updated.',
          ),
        ),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _updateFajrVoiceNotification(bool value) async {
    await _settingsService.setFajrVoiceNotificationEnabled(value);
    if (!mounted) return;
    setState(() => _fajrVoiceNotificationEnabled = value);
    _refreshOpenSubpage();
  }

  Future<void> _updateAutoVibrationEnabled(bool value) async {
    if (!Platform.isAndroid) return;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    if (!value) {
      await _settingsService.setAutoVibrationEnabled(false);
      if (!mounted) return;
      setState(() {
        _autoVibrationEnabled = false;
        _autoVibrationPendingEnable = false;
      });
      _refreshOpenSubpage();
      _showAutoVibrationSnackBar(scaffoldMessenger, enabled: false);
      return;
    }
    final granted = await _autoVibrationService.hasDndAccess();
    if (granted) {
      await _settingsService.setAutoVibrationEnabled(true);
      if (!mounted) return;
      setState(() {
        _autoVibrationEnabled = true;
        _autoVibrationDndAccessGranted = true;
      });
      _refreshOpenSubpage();
      _showAutoVibrationSnackBar(scaffoldMessenger, enabled: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _autoVibrationDndAccessGranted = false;
      _autoVibrationPendingEnable = true;
    });
    _refreshOpenSubpage();
    final shouldOpen = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('অনুমতি প্রয়োজন', 'Permission required')),
        content: Text(
          _tr(
            'জামাতের সময় ফোন অটো ভাইব্রেট করতে "Do Not Disturb" এক্সেস প্রয়োজন। সেটিংস খুলে অনুমতি দিন।',
            'To switch your phone to vibrate around jamaat time, allow Do Not Disturb access in system settings.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr('পরে', 'Later')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_tr('সেটিংস খুলুন', 'Open settings')),
          ),
        ],
      ),
    );
    if (shouldOpen == true) {
      await _autoVibrationService.openDndSettings();
    } else {
      if (!mounted) return;
      setState(() => _autoVibrationPendingEnable = false);
      _refreshOpenSubpage();
    }
  }

  Future<void> _updateAutoVibrationMinutesBefore(int value) async {
    final clamped = value.clamp(
      0,
      SettingsService.maxAutoVibrationMinutesBefore,
    );
    await _settingsService.setAutoVibrationMinutesBefore(clamped);
    if (!mounted) return;
    setState(() => _autoVibrationMinutesBefore = clamped);
    _refreshOpenSubpage();
  }

  Future<void> _updateAutoVibrationMinutesAfter(int value) async {
    final clamped = value.clamp(
      0,
      SettingsService.maxAutoVibrationMinutesAfter,
    );
    await _settingsService.setAutoVibrationMinutesAfter(clamped);
    if (!mounted) return;
    setState(() => _autoVibrationMinutesAfter = clamped);
    _refreshOpenSubpage();
  }

  Widget _buildSectionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return SettingsSectionCard(
      icon: icon,
      color: color,
      title: title,
      subtitle: subtitle,
      children: children,
    );
  }

  Widget _buildMenuCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? chip,
  }) {
    return SettingsMenuCard(
      icon: icon,
      color: color,
      title: title,
      subtitle: subtitle,
      chip: chip,
      onTap: onTap,
    );
  }

  Widget _buildBatteryOptimizationTile({bool showTitle = true}) {
    final exempt = _batteryOptimizationIgnored;
    final accent = exempt ? _brandGreen : const Color(0xFFD84315);
    final statusLabel = exempt
        ? _tr('সীমাবদ্ধতা নেই', 'Unrestricted')
        : _tr('সীমাবদ্ধ', 'Restricted');
    final descriptionLabel = exempt
        ? _tr(
            'ব্যাকগ্রাউন্ডে অ্যাপ চলতে পারছে, তাই রিমাইন্ডার ঠিকভাবে আসবে।',
            'The app can run in the background, so reminders stay on schedule.',
          )
        : _tr(
            'ব্যাটারি সেভার চালু থাকলে কয়েক দিন অ্যাপ না খুললে জামাতের রিমাইন্ডার ও ভাইব্রেশন বন্ধ হয়ে যেতে পারে।',
            'With battery saving on, jamaat reminders and vibration can stop if you do not open the app for a few days.',
          );

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            exempt ? Icons.battery_charging_full : Icons.battery_alert,
            size: 20,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (showTitle) ...[
                      Flexible(
                        child: Text(
                          _tr(
                            'ব্যাকগ্রাউন্ড অ্যাক্টিভিটি',
                            'Background activity',
                          ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withAlpha(26),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  descriptionLabel,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _openBatteryOptimizationSettings,
            style: TextButton.styleFrom(
              foregroundColor: accent,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(
              exempt ? _tr('পরিচালনা করুন', 'Manage') : _tr('অনুমতি দিন', 'Allow'),
            ),
          ),
        ],
      ),
    );
  }

  /// Health readout for the background re-arm chain, fed by
  /// [SettingsService.recordRearmOutcome]. This is what lets a user (or a
  /// remote tester) confirm reminders are alive without adb.
  Widget _buildRearmHealthTile() {
    final health = _rearmHealth;
    final now = DateTime.now();
    final lastRearm = health.lastRearm;
    final armedThrough = health.armedThrough;

    // Healthy: a re-arm succeeded recently enough that the armed horizon
    // still extends comfortably past now. The 12h worker means anything
    // older than ~26h signals the chain is being throttled.
    final recentRearm =
        lastRearm != null && now.difference(lastRearm).inHours <= 26;
    final horizonOk =
        armedThrough != null &&
        armedThrough.isAfter(now.add(const Duration(days: 1)));
    final healthy = recentRearm && horizonOk && health.result != 'failed';

    final accent = healthy ? _brandGreen : const Color(0xFFD84315);
    final statusLabel = healthy
        ? _tr('সচল', 'Healthy')
        : _tr('নজর দিন', 'Attention');

    final dateFmt = DateFormat('d MMM, h:mm a', _locale == 'bn' ? 'bn' : 'en');
    final String descriptionLabel;
    if (lastRearm == null) {
      descriptionLabel = _tr(
        'এখনও কোনো স্বয়ংক্রিয় রি-আর্ম রেকর্ড হয়নি। অ্যাপটি একবার খুললে এটি চালু হবে।',
        'No automatic re-arm recorded yet. Opening the app once starts it.',
      );
    } else {
      final lastLabel = dateFmt.format(lastRearm);
      final throughLabel = armedThrough == null
          ? '-'
          : dateFmt.format(armedThrough);
      descriptionLabel = _tr(
        'সর্বশেষ রি-আর্ম: $lastLabel। রিমাইন্ডার প্রস্তুত আছে $throughLabel পর্যন্ত।',
        'Last re-arm: $lastLabel. Reminders armed until $throughLabel.',
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            healthy ? Icons.health_and_safety : Icons.report_problem_outlined,
            size: 20,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _tr('রিমাইন্ডার স্ট্যাটাস', 'Reminder status'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withAlpha(26),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  descriptionLabel,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExactAlarmTile({bool showTitle = true}) {
    final granted = _exactAlarmsGranted;
    final accent = granted ? _brandGreen : const Color(0xFFD84315);
    final statusLabel = granted
        ? _tr('অনুমোদিত', 'Granted')
        : _tr('অনুমতি দেওয়া নেই', 'Not granted');
    final descriptionLabel = granted
        ? _tr(
            'অ্যালার্ম ও রিমাইন্ডার অনুমতি চালু আছে। চাইলে Android সেটিংস থেকে এটি পরিচালনা করতে পারেন।',
            'Alarms & reminders permission is on. You can manage it from Android settings.',
          )
        : _tr(
            'অনুমতি বন্ধ থাকলে নোটিফিকেশন ১০ মিনিট পর্যন্ত দেরিতে আসতে পারে।',
            'Without this permission notifications may arrive up to ~10 minutes late.',
          );

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            granted ? Icons.alarm_on : Icons.alarm_off,
            size: 20,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (showTitle) ...[
                      Flexible(
                        child: Text(
                          _tr(
                            'সঠিক সময়ের নোটিফিকেশন',
                            'Exact-time notifications',
                          ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withAlpha(26),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  descriptionLabel,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _openExactAlarmsSettings,
            style: TextButton.styleFrom(
              foregroundColor: accent,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(
              granted
                  ? _tr('পরিচালনা করুন', 'Manage')
                  : _tr('অনুমতি দিন', 'Grant'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAutoVibrationDndAccessTile() {
    final granted = _autoVibrationDndAccessGranted;
    final accent = granted ? _brandGreen : const Color(0xFFD84315);
    final statusLabel = granted
        ? _tr('অনুমোদিত', 'Allowed')
        : _tr('প্রয়োজন', 'Required');
    final descriptionLabel = granted
        ? _tr(
            'DND এক্সেস চালু আছে। অটো ভাইব্রেশন ফোনকে ভাইব্রেট মোডে নিতে পারবে।',
            'DND access is allowed. Auto vibration can switch the phone to vibrate.',
          )
        : _tr(
            'অটো ভাইব্রেশন যেন রিংগার মোড বদলাতে পারে, Android সেটিংস থেকে DND এক্সেস দিন।',
            'Allow DND access in Android settings so auto vibration can change ringer mode.',
          );

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            granted ? Icons.do_not_disturb_off : Icons.do_not_disturb_on,
            size: 20,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _tr('DND এক্সেস', 'DND access'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withAlpha(26),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  descriptionLabel,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _openAutoVibrationDndSettings,
            style: TextButton.styleFrom(
              foregroundColor: accent,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(_tr('পরিচালনা করুন', 'Manage')),
          ),
        ],
      ),
    );
  }

  Widget _buildAutoVibrationDndWarning() {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 20,
            color: Color(0xFFD84315),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _tr(
                'অটো ভাইব্রেশনের সময়সূচি চালু আছে, কিন্তু DND এক্সেস না দিলে ফোন ভাইব্রেট মোডে যেতে পারবে না।',
                'Auto vibration schedules are active, but the phone cannot switch to vibrate until DND access is allowed.',
              ),
              style: const TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Color(0xFFD84315),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepperRow({
    required String label,
    required int value,
    required int min,
    required int max,
    required ValueChanged<int> onChanged,
    required bool enabled,
  }) {
    final canDec = enabled && value > min;
    final canInc = enabled && value < max;
    final accent = enabled ? _brandGreen : Colors.grey;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: enabled ? null : Colors.grey,
              ),
            ),
          ),
          IconButton(
            onPressed: canDec ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
            color: accent,
            iconSize: 26,
            visualDensity: VisualDensity.compact,
          ),
          SizedBox(
            width: 56,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: enabled ? null : Colors.grey,
              ),
            ),
          ),
          IconButton(
            onPressed: canInc ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
            color: accent,
            iconSize: 26,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildAutoVibrationCard() {
    return _buildSectionCard(
      icon: Icons.vibration,
      color: const Color(0xFF6D4C41),
      title: _tr('অটো ভাইব্রেশন মোড', 'Auto vibration mode'),
      subtitle: _tr(
        'জামাতের সময় ফোন স্বয়ংক্রিয়ভাবে ভাইব্রেট মোডে যাবে এবং পরে আগের অবস্থায় ফিরবে।',
        'Switches the phone to vibrate around jamaat and restores it afterward.',
      ),
      children: [
        SwitchListTile(
          value: _autoVibrationEnabled,
          onChanged: _updateAutoVibrationEnabled,
          activeTrackColor: _brandGreen,
          contentPadding: EdgeInsets.zero,
          title: Text(
            _tr('চালু করুন', 'Enable'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            _tr(
              'প্রতিটি জামাতের আগে ও পরে নির্ধারিত সময়ের জন্য সক্রিয় থাকবে।',
              'Active for the configured window around each jamaat.',
            ),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        _buildAutoVibrationDndAccessTile(),
        if (_autoVibrationEnabled && !_autoVibrationDndAccessGranted)
          _buildAutoVibrationDndWarning(),
        _buildStepperRow(
          label: _tr('জামাতের আগে (মিনিট)', 'Minutes before jamaat'),
          value: _autoVibrationMinutesBefore,
          min: 0,
          max: SettingsService.maxAutoVibrationMinutesBefore,
          enabled: _autoVibrationEnabled,
          onChanged: _updateAutoVibrationMinutesBefore,
        ),
        _buildStepperRow(
          label: _tr('জামাতের পরে (মিনিট)', 'Minutes after jamaat'),
          value: _autoVibrationMinutesAfter,
          min: 0,
          max: SettingsService.maxAutoVibrationMinutesAfter,
          enabled: _autoVibrationEnabled,
          onChanged: _updateAutoVibrationMinutesAfter,
        ),
      ],
    );
  }

  Widget _buildDropdownField<T>({
    required String label,
    required T initialValue,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<T>(
          initialValue: initialValue,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
          borderRadius: BorderRadius.circular(12),
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _brandGreen, width: 1.4),
            ),
            filled: true,
            fillColor: Colors.grey.shade50,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openSettingsSubpage(
    Widget Function(BuildContext context) builder,
  ) async {
    final previousRefresh = _activeSubpageRefresh;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (routeContext, setRouteState) {
            _activeSubpageRefresh = () {
              if (routeContext.mounted) {
                setRouteState(() {});
              }
            };
            return builder(routeContext);
          },
        ),
      ),
    );
    _activeSubpageRefresh = previousRefresh;
    if (!mounted) return;
    await _loadSettings();
  }

  Widget _buildSubpageScaffold({
    required String title,
    required List<Widget> children,
  }) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        centerTitle: true,
        backgroundColor: _brandGreen,
        foregroundColor: Colors.white,
      ),
      backgroundColor: const Color(0xFFFFFCF7),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: children,
        ),
      ),
    );
  }

  List<DropdownMenuItem<int>> _soundModeItems() {
    return [
      DropdownMenuItem(value: 0, child: Text(_soundModeLabel(0))),
      DropdownMenuItem(value: 3, child: Text(_soundModeLabel(3))),
      DropdownMenuItem(value: 4, child: Text(_soundModeLabel(4))),
      DropdownMenuItem(value: 1, child: Text(_soundModeLabel(1))),
      DropdownMenuItem(value: 2, child: Text(_soundModeLabel(2))),
    ];
  }

  Widget _buildPrayerDatePage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('নামাজ ও তারিখ', 'Prayer & Date'),
      children: [
        _buildSectionCard(
          icon: Icons.schedule,
          color: const Color(0xFF2E7D32),
          title: _tr('নামাজ ও তারিখ', 'Prayer & Date'),
          subtitle: _tr(
            'মাযহাব এবং বাংলাদেশের হিজরি তারিখ সমন্বয়।',
            'Madhab and Bangladesh Hijri date offset.',
          ),
          children: [
            _buildDropdownField<String>(
              label: _tr('নামাজের মাযহাব', 'Prayer time school'),
              initialValue: _madhab,
              items: [
                DropdownMenuItem(
                  value: 'hanafi',
                  child: Text(_madhabLabel('hanafi')),
                ),
                DropdownMenuItem(
                  value: 'shafi',
                  child: Text(_madhabLabel('shafi')),
                ),
              ],
              onChanged: (val) async {
                if (val == null) return;
                await _updateMadhab(val);
              },
            ),
            const SizedBox(height: 14),
            _buildDropdownField<int>(
              label: _tr(
                'বাংলাদেশ হিজরি তারিখ সমন্বয়',
                'Bangladesh Hijri date offset',
              ),
              initialValue: _bangladeshHijriOffsetDays,
              items: [
                DropdownMenuItem(value: -2, child: Text(_hijriOffsetLabel(-2))),
                DropdownMenuItem(value: -1, child: Text(_hijriOffsetLabel(-1))),
                DropdownMenuItem(value: 0, child: Text(_hijriOffsetLabel(0))),
                DropdownMenuItem(value: 1, child: Text(_hijriOffsetLabel(1))),
                DropdownMenuItem(value: 2, child: Text(_hijriOffsetLabel(2))),
              ],
              onChanged: (val) async {
                if (val == null) return;
                await _updateBangladeshHijriOffset(val);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLanguagePage(BuildContext context) {
    final strings = AppLocalizations.of(context);

    return _buildSubpageScaffold(
      title: strings.settings_languageSection,
      children: [
        _buildSectionCard(
          icon: Icons.language,
          color: const Color(0xFF6A1B9A),
          title: strings.settings_languageSection,
          subtitle: strings.settings_languageSubtitle,
          children: [
            _buildDropdownField<String>(
              label: strings.settings_languageLabel,
              initialValue: _locale,
              items: [
                DropdownMenuItem(
                  value: 'bn',
                  child: Text(strings.settings_languageBangla),
                ),
                DropdownMenuItem(
                  value: 'en',
                  child: Text(strings.settings_languageEnglish),
                ),
              ],
              onChanged: (val) async {
                if (val == null) return;
                await _updateLocale(val);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNotificationsPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('নোটিফিকেশন', 'Notifications'),
      children: [
        _buildMenuCard(
          icon: Icons.notifications_active,
          color: _brandGreen,
          title: _tr('নামাজ রিমাইন্ডার সাউন্ড', 'Prayer reminder sound'),
          subtitle: _tr(
            'নামাজের রিমাইন্ডারে কোন সাউন্ড বাজবে তা নির্বাচন করুন।',
            'Choose the sound used for prayer reminders.',
          ),
          chip: _soundModeLabel(_prayerNotificationSoundMode),
          onTap: () => _openSettingsSubpage(_buildPrayerSoundPage),
        ),
        const SizedBox(height: 12),
        _buildMenuCard(
          icon: Icons.groups,
          color: const Color(0xFF1565C0),
          title: _tr('জামাত রিমাইন্ডার সাউন্ড', 'Jamaat reminder sound'),
          subtitle: _tr(
            'জামাতের রিমাইন্ডারে কোন সাউন্ড বাজবে তা নির্বাচন করুন।',
            'Choose the sound used for jamaat reminders.',
          ),
          chip: _soundModeLabel(_jamaatNotificationSoundMode),
          onTap: () => _openSettingsSubpage(_buildJamaatSoundPage),
        ),
        const SizedBox(height: 12),
        _buildMenuCard(
          icon: Icons.record_voice_over,
          color: const Color(0xFF00695C),
          title: _tr(
            'তাহাজ্জুদ শেষ ও ফজর শুরু ভয়েস নোটিফিকেশন',
            'Tahajjud end and Fajr start voice notification',
          ),
          subtitle: _tr(
            'তাহাজ্জুদ শেষ ও ফজর শুরু হলে রিমাইন্ডার বাজবে।',
            'Play reminder when Tahajjud ends and Fajr starts.',
          ),
          chip: _fajrVoiceNotificationEnabled
              ? _tr('চালু', 'On')
              : _tr('বন্ধ', 'Off'),
          onTap: () => _openSettingsSubpage(_buildFajrVoicePage),
        ),
        if (Platform.isAndroid) ...[
          const SizedBox(height: 12),
          _buildMenuCard(
            icon: _exactAlarmsGranted ? Icons.alarm_on : Icons.alarm_off,
            color: _exactAlarmsGranted ? _brandGreen : const Color(0xFFD84315),
            title: _tr('সঠিক সময়ের নোটিফিকেশন', 'Exact-time notifications'),
            subtitle: _tr(
              'সময়মতো নোটিফিকেশন পাঠাতে অ্যালার্ম অনুমতি দরকার।',
              'Controls the alarm permission used for exact notification delivery.',
            ),
            chip: _exactAlarmsGranted
                ? _tr('অনুমোদিত', 'Granted')
                : _tr('অনুমতি নেই', 'Not granted'),
            onTap: () => _openSettingsSubpage(_buildExactAlarmsPage),
          ),
          const SizedBox(height: 12),
          _buildMenuCard(
            icon: _batteryOptimizationIgnored
                ? Icons.battery_charging_full
                : Icons.battery_alert,
            color: _batteryOptimizationIgnored
                ? _brandGreen
                : const Color(0xFFD84315),
            title: _tr('ব্যাকগ্রাউন্ড অ্যাক্টিভিটি', 'Background activity'),
            subtitle: _tr(
              'অ্যাপ না খুললেও রিমাইন্ডার চালু রাখতে ব্যাটারি সীমাবদ্ধতা বন্ধ করুন।',
              'Turn off battery restrictions so reminders keep working when the app is not opened.',
            ),
            chip: _batteryOptimizationIgnored
                ? _tr('সীমাবদ্ধতা নেই', 'Unrestricted')
                : _tr('সীমাবদ্ধ', 'Restricted'),
            onTap: () => _openSettingsSubpage(_buildBatteryOptimizationPage),
          ),
        ],
        if (_isHonorDevice) ...[
          const SizedBox(height: 12),
          _buildMenuCard(
            icon: Icons.rocket_launch,
            color: const Color(0xFFD84315),
            title: 'Honor/Huawei App launch',
            subtitle: _tr(
              'রিমাইন্ডার দেরিতে এলে এই সেটিংটি বদলে নিন।',
              'Change this setting if reminders arrive late.',
            ),
            chip: _tr('গুরুত্বপূর্ণ', 'Important'),
            onTap: () => _openSettingsSubpage(_buildHonorAppLaunchPage),
          ),
        ],
      ],
    );
  }

  Widget _buildPrayerSoundPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('নামাজ রিমাইন্ডার সাউন্ড', 'Prayer reminder sound'),
      children: [
        _buildSectionCard(
          icon: Icons.notifications_active,
          color: _brandGreen,
          title: _tr('নামাজ রিমাইন্ডার সাউন্ড', 'Prayer reminder sound'),
          subtitle: _tr(
            'নামাজের রিমাইন্ডারে কোন সাউন্ড বাজবে তা নির্বাচন করুন।',
            'Choose the sound used for prayer reminders.',
          ),
          children: [
            _buildDropdownField<int>(
              label: _tr('সাউন্ড অপশন', 'Sound option'),
              initialValue: _prayerNotificationSoundMode,
              items: _soundModeItems(),
              onChanged: (val) async {
                if (val == null) return;
                await _updatePrayerSoundMode(val);
              },
            ),
          ],
        ),
        _buildSectionCard(
          icon: Icons.alarm,
          color: _brandGreen,
          title: _tr('নামাজের রিমাইন্ডার', 'Prayer reminders'),
          subtitle: _tr(
            'প্রতিটি নামাজের জন্য আলাদাভাবে রিমাইন্ডার চালু বা বন্ধ করুন।',
            'Turn each prayer reminder on or off individually.',
          ),
          children: [
            for (final key in SettingsService.prayerReminderKeys)
              SwitchListTile(
                value: _prayerReminderEnabled[key] ?? true,
                onChanged: (val) => _updatePrayerReminderEnabled(key, val),
                activeTrackColor: _brandGreen,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _prayerLabel(key),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildJamaatSoundPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('জামাত রিমাইন্ডার সাউন্ড', 'Jamaat reminder sound'),
      children: [
        _buildSectionCard(
          icon: Icons.groups,
          color: const Color(0xFF1565C0),
          title: _tr('জামাত রিমাইন্ডার সাউন্ড', 'Jamaat reminder sound'),
          subtitle: _tr(
            'জামাতের রিমাইন্ডারে কোন সাউন্ড বাজবে তা নির্বাচন করুন।',
            'Choose the sound used for jamaat reminders.',
          ),
          children: [
            _buildDropdownField<int>(
              label: _tr('সাউন্ড অপশন', 'Sound option'),
              initialValue: _jamaatNotificationSoundMode,
              items: _soundModeItems(),
              onChanged: (val) async {
                if (val == null) return;
                await _updateJamaatSoundMode(val);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFajrVoicePage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('ভয়েস নোটিফিকেশন', 'Voice notification'),
      children: [
        _buildSectionCard(
          icon: Icons.record_voice_over,
          color: const Color(0xFF00695C),
          title: _tr(
            'তাহাজ্জুদ শেষ ও ফজর শুরু ভয়েস নোটিফিকেশন',
            'Tahajjud end and Fajr start voice notification',
          ),
          subtitle: _tr(
            'তাহাজ্জুদ শেষ ও ফজর শুরু হলে রিমাইন্ডার বাজবে।',
            'Play reminder when Tahajjud ends and Fajr starts.',
          ),
          children: [
            SwitchListTile(
              value: _fajrVoiceNotificationEnabled,
              onChanged: _updateFajrVoiceNotification,
              activeTrackColor: _brandGreen,
              contentPadding: EdgeInsets.zero,
              title: Text(
                _tr('ভয়েস নোটিফিকেশন চালু করুন', 'Enable voice notification'),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                _tr(
                  'বন্ধ থাকলে এই ভয়েস রিমাইন্ডার বাজবে না।',
                  'Turn off to stop this voice reminder.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExactAlarmsPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('সঠিক সময়ের নোটিফিকেশন', 'Exact-time notifications'),
      children: [
        if (Platform.isAndroid)
          _buildSectionCard(
            icon: _exactAlarmsGranted ? Icons.alarm_on : Icons.alarm_off,
            color: _exactAlarmsGranted ? _brandGreen : const Color(0xFFD84315),
            title: _tr('সঠিক সময়ের নোটিফিকেশন', 'Exact-time notifications'),
            subtitle: _tr(
              'সময়মতো নোটিফিকেশন পাঠাতে অ্যালার্ম অনুমতি দরকার।',
              'Controls the alarm permission used for exact notification delivery.',
            ),
            children: [_buildExactAlarmTile(showTitle: false)],
          ),
      ],
    );
  }

  Widget _buildBatteryOptimizationPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('ব্যাকগ্রাউন্ড অ্যাক্টিভিটি', 'Background activity'),
      children: [
        if (Platform.isAndroid)
          _buildSectionCard(
            icon: _batteryOptimizationIgnored
                ? Icons.battery_charging_full
                : Icons.battery_alert,
            color: _batteryOptimizationIgnored
                ? _brandGreen
                : const Color(0xFFD84315),
            title: _tr('ব্যাকগ্রাউন্ড অ্যাক্টিভিটি', 'Background activity'),
            subtitle: _tr(
              'তালিকা থেকে JamaatTime বেছে নিয়ে "অপ্টিমাইজ করবেন না" নির্বাচন করুন।',
              'Pick JamaatTime from the list, then choose "Don\'t optimize".',
            ),
            children: [
              _buildBatteryOptimizationTile(showTitle: false),
              const SizedBox(height: 8),
              _buildRearmHealthTile(),
            ],
          ),
      ],
    );
  }

  Widget _buildHonorAppLaunchPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: 'Honor/Huawei App launch',
      children: [
        _buildSectionCard(
          icon: Icons.rocket_launch,
          color: const Color(0xFFD84315),
          title: _tr('সময়মতো রিমাইন্ডার পেতে', 'Get reminders on time'),
          subtitle: _tr(
            'চার্জে না থাকলে এই ফোন রিমাইন্ডার দেরিতে দিতে পারে। এই সেটিংটি একবার বদলে নিন।',
            'When it is not charging, this phone can delay reminders. Change this setting once.',
          ),
          children: [
            const HonorAppLaunchSteps(),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _brandGreen),
                onPressed: HonorPowerService.openAppLaunchSettings,
                child: Text(_tr('সেটিং খুলুন', 'Open settings')),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAutoVibrationPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('অটো ভাইব্রেশন', 'Auto Vibration'),
      children: [_buildAutoVibrationCard()],
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, color: _brandGreen, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: Color(0xFF8A8F88)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAboutHelpPage(BuildContext context) {
    return _buildSubpageScaffold(
      title: _tr('পরিচিতি ও সহায়তা', 'About & Help'),
      children: [
        _buildSectionCard(
          icon: Icons.help_outline,
          color: const Color(0xFF455A64),
          title: _tr('পরিচিতি ও সহায়তা', 'About & Help'),
          subtitle: _tr(
            'অ্যাপের তথ্য, সহায়তা এবং প্রাইভেসি।',
            'App information, support, and privacy.',
          ),
          children: [
            _buildInfoRow(
              icon: Icons.info_outline,
              title: _tr('ভার্সন', 'Version'),
              subtitle: _appVersion.isEmpty
                  ? _tr('ভার্সন পাওয়া যায়নি', 'Version unavailable')
                  : _appVersion,
            ),
            const Divider(height: 20),
            _buildInfoRow(
              icon: Icons.support_agent,
              title: _tr('সহায়তা / যোগাযোগ', 'Help / Contact'),
              subtitle: _tr(
                'সহায়তার জন্য অ্যাপ মেইনটেইনার বা আপনার স্থানীয় অ্যাডমিনের সঙ্গে যোগাযোগ করুন।',
                'For support, contact the app maintainer or your local admin.',
              ),
            ),
            const Divider(height: 20),
            _buildInfoRow(
              icon: Icons.privacy_tip_outlined,
              title: _tr('প্রাইভেসি', 'Privacy'),
              subtitle: _tr(
                'ফ্যামিলি সেফটি প্রাইভেসি তথ্য দেখুন।',
                'View Family Safety privacy details.',
              ),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PrivacyExplanationPage(),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_tr('সেটিংস', 'Settings')),
        centerTitle: true,
        backgroundColor: _brandGreen,
        foregroundColor: Colors.white,
      ),
      backgroundColor: const Color(0xFFFFFCF7),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                _buildMenuCard(
                  icon: Icons.schedule,
                  color: const Color(0xFF2E7D32),
                  title: _tr('নামাজ ও তারিখ', 'Prayer & Date'),
                  subtitle: _tr(
                    'মাযহাব, হিজরি সমন্বয়',
                    'Madhab, Hijri offset',
                  ),
                  chip:
                      '${_madhabLabel(_madhab)} · ${_hijriOffsetLabel(_bangladeshHijriOffsetDays)}',
                  onTap: () => _openSettingsSubpage(_buildPrayerDatePage),
                ),
                const SizedBox(height: 12),
                if (kLanguageSwitchEnabled) ...[
                  _buildMenuCard(
                    icon: Icons.language,
                    color: const Color(0xFF6A1B9A),
                    title: strings.settings_languageSection,
                    subtitle: _tr(
                      'অ্যাপের ভাষা: English/বাংলা',
                      'App language: English/Bangla',
                    ),
                    chip: _localeLabel(_locale),
                    onTap: () => _openSettingsSubpage(_buildLanguagePage),
                  ),
                  const SizedBox(height: 12),
                ],
                _buildMenuCard(
                  icon: Icons.notifications_active,
                  color: const Color(0xFF1565C0),
                  title: _tr('নোটিফিকেশন', 'Notifications'),
                  subtitle: _tr(
                    'নামাজ সাউন্ড, জামাত সাউন্ড, তাহাজ্জুদ/ফজর শুরু',
                    'Prayer sound, Jamaat sound, Tahajjud/Fajr start',
                  ),
                  onTap: () => _openSettingsSubpage(_buildNotificationsPage),
                ),
                const SizedBox(height: 12),
                _buildMenuCard(
                  icon: Icons.home_work_outlined,
                  color: const Color(0xFF00695C),
                  title: _tr('লোকাল জামাত সময়', 'Local Mosque Times'),
                  subtitle: _tr(
                    'তারিখ অনুযায়ী জামাত সময় সম্পাদনা',
                    'Edit Jamaat times by date',
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const LocalJamaatEditScreen(),
                      ),
                    );
                  },
                ),
                if (Platform.isAndroid) ...[
                  const SizedBox(height: 12),
                  _buildMenuCard(
                    icon: Icons.vibration,
                    color: const Color(0xFF6D4C41),
                    title: _tr('অটো ভাইব্রেশন মোড', 'Auto Vibration Mode'),
                    subtitle: _tr(
                      'জামাতের সময়ের আশেপাশে',
                      'Around Jamaat times',
                    ),
                    chip: _autoVibrationEnabled
                        ? _autoVibrationWindowLabel()
                        : _tr('বন্ধ', 'Off'),
                    onTap: () => _openSettingsSubpage(_buildAutoVibrationPage),
                  ),
                ],
                const SizedBox(height: 12),
                _buildMenuCard(
                  icon: Icons.family_restroom_outlined,
                  color: const Color(0xFF00897B),
                  title: strings.familySafetyTitle,
                  subtitle: _tr(
                    'নিরাপদ ডিএনএস ও সেফসার্চ গাইড',
                    'Safe DNS & SafeSearch guides',
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const FamilySafetyPage(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                _buildMenuCard(
                  icon: Icons.help_outline,
                  color: const Color(0xFF455A64),
                  title: _tr('পরিচিতি ও সহায়তা', 'About & Help'),
                  subtitle: _tr(
                    'ভার্সন, প্রাইভেসি, সাপোর্ট',
                    'Version, privacy, support',
                  ),
                  chip: _appVersion.isEmpty ? null : _appVersion,
                  onTap: () => _openSettingsSubpage(_buildAboutHelpPage),
                ),
              ],
            ),
    );
  }
}

class SettingsMenuCard extends StatelessWidget {
  const SettingsMenuCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.chip,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? chip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 2.5,
      shadowColor: Colors.black.withAlpha(18),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFEAF0E7)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withAlpha(24),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1D251E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.25,
                        color: Color(0xFF667067),
                      ),
                    ),
                    if (chip != null && chip!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 190),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color.withAlpha(18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: color.withAlpha(36)),
                          ),
                          child: Text(
                            chip!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: Color(0xFF8A8F88)),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsSectionCard extends StatelessWidget {
  const SettingsSectionCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black.withAlpha(16),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFEAF0E7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withAlpha(24),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1D251E),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.3,
                          color: Color(0xFF667067),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      ),
    );
  }
}
