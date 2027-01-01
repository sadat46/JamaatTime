import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('jamaat_time/alarm_clock_tap');

/// Points the "next alarm" label of an already-armed alarm-clock notification
/// at the app.
///
/// flutter_local_notifications passes the notification broadcast itself as the
/// label's tap action, so tapping it would show the reminder early. This is a
/// plugin package, not a hand-rolled channel in MainActivity, because alarms
/// are also re-armed from background engines that only get registered plugins.
///
/// Returns false when no alarm with [id] is armed.
Future<bool> openAppOnAlarmClockTap({
  required int id,
  required DateTime at,
}) async {
  final updated = await _channel.invokeMethod<bool>('openAppOnTap', {
    'id': id,
    'at': at.millisecondsSinceEpoch,
  });
  return updated ?? false;
}
