import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

import '../../../core/firebase_bootstrap.dart';
import 'fcm_token_write_gate.dart';

// Writes FCM tokens to Firestore.
// - Logged-in users → user_tokens/{uid}
// - Guest users    → device_tokens/{installationId}
//
// Writes go through [FcmTokenWriteGate], so an unchanged token is written at
// most once a week.
class FcmTokenRepository {
  FcmTokenRepository({FirebaseFirestore? firestore, FcmTokenWriteGate? gate})
    : _db = firestore,
      _gate = gate ?? FcmTokenWriteGate();

  final FirebaseFirestore? _db;
  final FcmTokenWriteGate _gate;

  FirebaseFirestore get _firestore => _db ?? FirebaseFirestore.instance;

  /// Key for a device's entry in `user_tokens/{uid}.tokens`. One entry per
  /// installation (updated in place when its token rotates), so the map is
  /// bounded by the user's device count. The old array grew on every launch
  /// because each element carried a fresh timestamp.
  static String userTokenKey({required String token, String? installationId}) {
    final source = installationId ?? token;
    return sha256.convert(utf8.encode(source)).toString().substring(0, 20);
  }

  Future<void> saveForUser({
    required String uid,
    required String token,
    required String locale,
    String? installationId,
  }) async {
    final sig = FcmTokenWriteGate.signature(
      target: 'user:$uid',
      token: token,
      locale: locale,
    );
    if (!await _gate.shouldWrite(sig)) return;
    if (!await firebaseReady) return;
    final ref = _firestore.collection('user_tokens').doc(uid);
    final key = userTokenKey(token: token, installationId: installationId);
    final entry = {
      'token': token,
      'platform': 'android',
      'updatedAt': FieldValue.serverTimestamp(),
      if (installationId != null) 'installationId': installationId,
    };
    // A map written with merge replaces the legacy `tokens` array in place.
    await ref.set({
      'tokens': {key: entry},
      'topics': FieldValue.arrayUnion(['all_users']),
      'locale': locale,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _gate.markWritten(sig);
  }

  Future<void> saveForDevice({
    required String installationId,
    required String token,
    required String locale,
  }) async {
    final sig = FcmTokenWriteGate.signature(
      target: 'device:$installationId',
      token: token,
      locale: locale,
    );
    if (!await _gate.shouldWrite(sig)) return;
    if (!await firebaseReady) return;
    final ref = _firestore.collection('device_tokens').doc(installationId);
    await ref.set({
      'token': token,
      'platform': 'android',
      'topics': ['all_users'],
      'locale': locale,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _gate.markWritten(sig);
  }

  Future<void> migrateGuestToUser({
    required String installationId,
    required String uid,
    required String token,
    required String locale,
  }) async {
    await saveForUser(
      uid: uid,
      token: token,
      locale: locale,
      installationId: installationId,
    );
    // Keep the device_tokens row — user may log out and become a guest again.
  }
}
