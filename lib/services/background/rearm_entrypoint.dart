import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../widget_service.dart';

/// Signals RearmWorker that the Dart side finished; the worker suspends on
/// this and returns Result.retry() if it never arrives.
const MethodChannel _rearmChannel = MethodChannel('jamaat_time/rearm');

/// Entrypoint executed by the native RearmWorker inside a FlutterEngine it
/// owns. Unlike home_widget's engine, that engine registers the
/// auto-vibration channel and is not racing a broadcast allowlist, so this is
/// the one background path that can re-arm *everything* — including a
/// best-effort network top-up of the jamaat cache.
///
/// The pragma is mandatory: without it AOT tree-shaking strips the symbol and
/// DartExecutor.DartEntrypoint fails at runtime in release builds only.
@pragma('vm:entry-point')
Future<void> rearmEntrypoint() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await performBackgroundRearm(allowNetwork: true);
  } finally {
    try {
      await _rearmChannel.invokeMethod<void>('done');
    } catch (e) {
      // Without the signal the worker times out and schedules a retry.
      debugPrint('JT_NOTIFY rearm done-signal failed: $e');
    }
  }
}
