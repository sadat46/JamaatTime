import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool _initialized = false;
String? _deviceZone;

void ensureTimeZonesInitialized() {
  if (_initialized) {
    return;
  }
  tzdata.initializeTimeZones();
  _initialized = true;
}

/// IANA name of the phone's own time zone, e.g. `Asia/Kuala_Lumpur`.
///
/// The timezone package starts with `tz.local` = UTC and nothing else sets
/// it, so without this every GPS location outside Bangladesh and Saudi Arabia
/// was saved as "UTC" and jamaat `HH:mm` times were read hours off. This also
/// sets `tz.local`. Returns `tz.local.name` when the platform can't answer;
/// that failure is not cached, so a later call retries.
Future<String> resolveDeviceTimeZone() async {
  ensureTimeZonesInitialized();
  final cached = _deviceZone;
  if (cached != null) return cached;
  try {
    final info = await FlutterTimezone.getLocalTimezone().timeout(
      const Duration(seconds: 3),
    );
    final location = tz.getLocation(info.identifier);
    tz.setLocalLocation(location);
    _deviceZone = location.name;
    return location.name;
  } catch (e) {
    debugPrint('JT_TZ device zone lookup failed: $e');
    return tz.local.name;
  }
}

/// Zone names the app saved before [resolveDeviceTimeZone] existed, when
/// `tz.local` was never set.
bool isUnsetZoneName(String name) => name == 'UTC' || name == 'Etc/UTC';

@visibleForTesting
void debugSetDeviceTimeZone(String? name) {
  _deviceZone = name;
  if (name != null) {
    ensureTimeZonesInitialized();
    tz.setLocalLocation(tz.getLocation(name));
  }
}
