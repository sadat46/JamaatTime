import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'firebase_bootstrap.dart';

/// Crashlytics only exists on Android/iOS; the Windows build must not touch it.
bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Routes uncaught Flutter and platform errors to Crashlytics. Call once from
/// `main()` before `runApp` so errors during the first frame are captured.
void installCrashHandlers() {
  if (!_supported) return;

  final previousFlutterHandler = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    previousFlutterHandler?.call(details);
    unawaited(_withCrashlytics((c) => c.recordFlutterFatalError(details)));
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    unawaited(
      _withCrashlytics((c) => c.recordError(error, stack, fatal: true)),
    );
    return true;
  };

  unawaited(
    _withCrashlytics((c) => c.setCrashlyticsCollectionEnabled(!kDebugMode)),
  );
}

/// Records a non-fatal error. Safe from any isolate (background re-arm,
/// widget callback): it initializes Firebase on demand and never throws.
Future<void> reportNonFatal(
  Object error,
  StackTrace? stack, {
  required String reason,
}) async {
  debugPrint('JT_CRASH non-fatal [$reason]: $error');
  await _withCrashlytics(
    (c) => c.recordError(error, stack, reason: reason, fatal: false),
  );
}

Future<void> _withCrashlytics(
  Future<void> Function(FirebaseCrashlytics c) action,
) async {
  if (!_supported) return;
  try {
    final ready = await firebaseReady.timeout(const Duration(seconds: 10));
    if (!ready) return;
    await action(FirebaseCrashlytics.instance);
  } catch (e) {
    debugPrint('JT_CRASH report failed: $e');
  }
}

/// Exception type for outcomes that are failures but not thrown errors, so
/// they group cleanly in the Crashlytics console.
class ReportedFailure implements Exception {
  ReportedFailure(this.message);
  final String message;

  @override
  String toString() => 'ReportedFailure: $message';
}
