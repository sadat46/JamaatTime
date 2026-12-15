import 'package:shared_preferences/shared_preferences.dart';

/// Decides whether an FCM token row needs writing to Firestore.
///
/// Every cold start used to write the token (and signed-in users twice), which
/// cost one Firestore write per user per app open for data that rarely
/// changes. A write is now skipped unless the target doc, token or locale
/// changed, or the last write is older than [refreshAfter] (so the row's
/// `updatedAt` still shows the device as alive).
class FcmTokenWriteGate {
  FcmTokenWriteGate({
    Future<SharedPreferences> Function()? prefs,
    DateTime Function()? now,
    this.refreshAfter = const Duration(days: 7),
  }) : _prefs = prefs ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now;

  static const String _kSignature = 'fcm_token_last_write_signature';
  static const String _kWrittenAtMs = 'fcm_token_last_write_ms';

  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _now;
  final Duration refreshAfter;

  static String signature({
    required String target,
    required String token,
    required String locale,
  }) => '$target|$locale|$token';

  Future<bool> shouldWrite(String signature) async {
    try {
      final prefs = await _prefs();
      if (prefs.getString(_kSignature) != signature) return true;
      final writtenAt = prefs.getInt(_kWrittenAtMs);
      if (writtenAt == null) return true;
      final age = _now().difference(
        DateTime.fromMillisecondsSinceEpoch(writtenAt),
      );
      return age.isNegative || age >= refreshAfter;
    } catch (_) {
      return true;
    }
  }

  Future<void> markWritten(String signature) async {
    try {
      final prefs = await _prefs();
      await prefs.setString(_kSignature, signature);
      await prefs.setInt(_kWrittenAtMs, _now().millisecondsSinceEpoch);
    } catch (_) {
      // Worst case the next launch writes again.
    }
  }
}
