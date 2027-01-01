import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../honor_power_service.dart';

class NotificationPermissionService {
  NotificationPermissionService(
    this._plugin, {
    Future<bool> Function() holdsExactAlarms =
        HonorPowerService.isAffectedDevice,
  }) : _holdsExactAlarms = holdsExactAlarms;

  static const MethodChannel _exactAlarmSettingsChannel = MethodChannel(
    'jamaat_time/exact_alarm_settings',
  );

  final FlutterLocalNotificationsPlugin _plugin;
  final Future<bool> Function() _holdsExactAlarms;
  bool _exactAlarmsAvailable = false;
  bool _useAlarmClock = false;

  bool get exactAlarmsAvailable => _exactAlarmsAvailable;

  AndroidScheduleMode get androidScheduleMode => scheduleModeFor(
    exactAlarmsAvailable: _exactAlarmsAvailable,
    useAlarmClock: _useAlarmClock,
  );

  /// `alarmClock` is the highest-priority alarm type Android has, and it puts
  /// an alarm icon in the status bar, so it is limited to phones that hold
  /// ordinary exact alarms. It needs the exact-alarm permission as well.
  @visibleForTesting
  static AndroidScheduleMode scheduleModeFor({
    required bool exactAlarmsAvailable,
    required bool useAlarmClock,
  }) {
    if (!exactAlarmsAvailable) return AndroidScheduleMode.inexactAllowWhileIdle;
    return useAlarmClock
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.exactAllowWhileIdle;
  }

  AndroidFlutterLocalNotificationsPlugin? _androidPlugin() => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> requestNotificationsPermission() async {
    if (!Platform.isAndroid) return;
    try {
      final androidImplementation = _androidPlugin();
      if (androidImplementation != null) {
        await androidImplementation.requestNotificationsPermission();
      }
    } catch (e) {
      // In a headless isolate there is no Activity behind the plugin, and the
      // native side NPEs. That must never propagate: it used to abort
      // NotificationService._initialize and disarm every background re-arm.
      developer.log(
        'requestNotificationsPermission failed: $e',
        name: 'NotificationService',
      );
    }
  }

  Future<bool> refreshExactAlarmsAvailable() async {
    if (!Platform.isAndroid) {
      _exactAlarmsAvailable = true;
      return true;
    }
    _useAlarmClock = await _holdsExactAlarms();
    try {
      final granted =
          await _androidPlugin()?.canScheduleExactNotifications() ?? false;
      _exactAlarmsAvailable = granted;
      return granted;
    } catch (e) {
      developer.log(
        'canScheduleExactNotifications failed: $e',
        name: 'NotificationService',
      );
      _exactAlarmsAvailable = false;
      return false;
    }
  }

  Future<bool> requestExactAlarmsPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final result =
          await _androidPlugin()?.requestExactAlarmsPermission() ?? false;
      _exactAlarmsAvailable = result;
      return result;
    } catch (e) {
      developer.log(
        'requestExactAlarmsPermission failed: $e',
        name: 'NotificationService',
      );
      return false;
    }
  }

  Future<void> openExactAlarmSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _exactAlarmSettingsChannel.invokeMethod<void>('openSettings');
    } catch (e) {
      developer.log(
        'openExactAlarmSettings failed: $e',
        name: 'NotificationService',
      );
      await requestExactAlarmsPermission();
    }
  }

  Future<bool> areNotificationsEnabled() async {
    try {
      final androidImplementation = _androidPlugin();
      if (androidImplementation != null) {
        return await androidImplementation.areNotificationsEnabled() ?? false;
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
