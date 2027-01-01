import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Honor and Huawei ship a power manager (PowerGenie) that holds another app's
/// exact alarms while the phone is on battery, even with the exact-alarm
/// permission and the battery-optimization exemption granted. Reminders were
/// measured 6-40 minutes late because of it.
class HonorPowerService {
  HonorPowerService._();

  static const MethodChannel _channel = MethodChannel(
    'jamaat_time/battery_optimization',
  );

  static bool? _isAffected;

  /// device_info_plus is auto-registered in every engine, so this also answers
  /// correctly in the background re-arm isolate, where MainActivity's
  /// hand-rolled channels do not exist.
  static Future<bool> isAffectedDevice() async {
    final cached = _isAffected;
    if (cached != null) return cached;
    if (!Platform.isAndroid) return false;
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      return _isAffected = isAffectedVendor(
        manufacturer: info.manufacturer,
        brand: info.brand,
      );
    } catch (e) {
      debugPrint('JT_NOTIFY vendor lookup failed $e');
      return false;
    }
  }

  @visibleForTesting
  static bool isAffectedVendor({
    required String manufacturer,
    required String brand,
  }) {
    const vendors = {'honor', 'huawei'};
    return vendors.contains(manufacturer.trim().toLowerCase()) ||
        vendors.contains(brand.trim().toLowerCase());
  }

  /// Opens the vendor's "App launch" page, or this app's system settings page
  /// when the vendor page is missing.
  static Future<void> openAppLaunchSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openAppLaunchSettings');
    } on MissingPluginException {
      // No-op on unsupported platforms.
    } on PlatformException {
      // The guide lists the manual path as well.
    }
  }
}
