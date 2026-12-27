import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:developer' as developer;
import '../core/firebase_bootstrap.dart';
import '../utils/jamaat_day_key.dart';

class JamaatService {
  static final JamaatService _instance = JamaatService._internal();
  factory JamaatService() => _instance;
  JamaatService._internal();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  // P9: every jamaat write stamps identity into the doc body so the
  // onJamaatChange Firestore trigger can verify the caller (triggers run as
  // the service account and cannot read context.auth). P11 rules enforce
  // updatedBy == request.auth.uid and writeSource == 'admin_panel'.
  Map<String, dynamic> _identityStamp() {
    final user = FirebaseAuth.instance.currentUser;
    return {
      'updatedBy': user?.uid,
      'updatedByEmail': user?.email,
      'writeSource': 'admin_panel',
    };
  }

  // In-memory cache for jamaat times (reduces network calls)
  static final Map<String, _CachedJamaatTimes> _cache = {};

  /// Get cache expiry duration based on target date (Smart Cache)
  /// - Today: 30 minutes (data may change)
  /// - Future: 6 hours (unlikely to change)
  /// - Past: 24 hours (won't change)
  static Duration _getSmartCacheExpiry(DateTime targetDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(targetDate.year, targetDate.month, targetDate.day);

    if (target == today) {
      return const Duration(minutes: 30);
    } else if (target.isAfter(today)) {
      return const Duration(hours: 6);
    } else {
      return const Duration(hours: 24);
    }
  }

  /// Save jamaat times for a city on one day of every year ([dayKey] is `MM-DD`).
  Future<void> saveJamaatTimes({
    required String city,
    required String dayKey,
    required Map<String, String> times,
  }) async {
    final cityKey = city.toLowerCase().replaceAll(' ', '_');

    if (await firebaseReady) {
      // Firebase path — let errors propagate so callers (bulk import etc.)
      // see real permission/network failures instead of a silent mock write.
      await _firestore
          .collection('jamaat_times')
          .doc(cityKey)
          .collection('daily_times')
          .doc(dayKey)
          .set({
            'date': dayKey,
            'city': city,
            'times': times,
            'updated_at': FieldValue.serverTimestamp(),
            ..._identityStamp(),
          }, SetOptions(merge: true));

      // Invalidate cache so getJamaatTimes re-reads fresh data.
      _evict(city, dayKey);

      developer.log(
        'Jamaat times saved to Firebase for $city on $dayKey',
        name: 'JamaatService',
      );
      return;
    }

    // Used to write to an in-memory mock here, so an admin save "succeeded"
    // while nothing reached Firestore.
    throw StateError('Firebase is unavailable; jamaat times were not saved');
  }

  /// Get jamaat times for a specific city and date (with caching)
  Future<Map<String, String>?> getJamaatTimes({
    required String city,
    required DateTime date,
    bool forceRefresh = false,
  }) async {
    try {
      final dayKey = jamaatDayKey(date);
      final cacheKey = _getCacheKey(city, dayKey);

      // Check cache first (skip if forceRefresh is true)
      if (!forceRefresh && _cache.containsKey(cacheKey)) {
        final cached = _cache[cacheKey]!;
        final cacheExpiry = _getSmartCacheExpiry(date);
        if (!cached.isExpired(cacheExpiry)) {
          developer.log(
            'Cache hit for $city on $dayKey (expiry: ${cacheExpiry.inMinutes}min)',
            name: 'JamaatService',
          );
          return Map<String, String>.from(cached.times);
        } else {
          // Remove expired cache entry
          _cache.remove(cacheKey);
        }
      }

      // Log if force refresh was requested
      if (forceRefresh) {
        developer.log(
          'Force refresh requested for $city on $dayKey',
          name: 'JamaatService',
        );
      }

      final cityKey = city.toLowerCase().replaceAll(' ', '_');

      if (await firebaseReady) {
        // Try Firebase first
        try {
          final days = _firestore
              .collection('jamaat_times')
              .doc(cityKey)
              .collection('daily_times');
          final docs = await Future.wait([
            if (dayKey == jamaatLeapDayKey)
              days.doc(jamaatLeapDayFallbackKey).get(),
            days.doc(dayKey).get(),
          ]);

          if (docs.any((doc) => doc.exists)) {
            final times = <String, String>{
              for (final doc in docs)
                ...Map<String, String>.from(doc.data()?['times'] ?? {}),
            };

            // Cache the result
            _cache[cacheKey] = _CachedJamaatTimes(
              times: times,
              cachedAt: DateTime.now(),
            );

            return times;
          }
        } catch (firebaseError) {
          developer.log(
            'Firebase get failed: $firebaseError',
            name: 'JamaatService',
          );
        }
      }

      return null;
    } catch (e) {
      developer.log(
        'Error getting jamaat times for $city: $e',
        name: 'JamaatService',
        error: e,
      );
      return null;
    }
  }

  /// Clear the jamaat times cache
  void clearCache() {
    _cache.clear();
  }

  /// Update a single prayer's jamaat time with proper schema and cache clearing
  Future<void> updateSingleJamaatTime({
    required String city,
    required DateTime date,
    required String prayerName,
    required String time,
  }) async {
    if (!await firebaseReady) {
      return;
    }
    final cityKey = city.toLowerCase().replaceAll(' ', '_');
    final dayKey = jamaatDayKey(date);

    // 1. Clear cache for this city/date
    _evict(city, dayKey);

    // 2. Save with correct schema (nested under 'times')
    await _firestore
        .collection('jamaat_times')
        .doc(cityKey)
        .collection('daily_times')
        .doc(dayKey)
        .set({
          'date': dayKey,
          'city': city,
          'times': {prayerName.toLowerCase(): time},
          'updated_at': FieldValue.serverTimestamp(),
          ..._identityStamp(),
        }, SetOptions(merge: true));

    developer.log(
      'Updated $prayerName time for $city on $dayKey: $time',
      name: 'JamaatService',
    );
  }

  /// Get all available cities with jamaat times
  Future<List<String>> getAvailableCities() async {
    if (!await firebaseReady) {
      return [];
    }
    try {
      final query = await _firestore.collection('jamaat_times').get();
      return query.docs.map((doc) => doc.id.replaceAll('_', ' ')).toList();
    } catch (e) {
      developer.log(
        'Error getting available cities: $e',
        name: 'JamaatService',
        error: e,
      );
      return [];
    }
  }

  String _getCacheKey(String city, String dayKey) {
    return '${city.toLowerCase().replaceAll(' ', '_')}_$dayKey';
  }

  void _evict(String city, String dayKey) {
    _cache.remove(_getCacheKey(city, dayKey));
    if (dayKey == jamaatLeapDayFallbackKey) {
      _cache.remove(_getCacheKey(city, jamaatLeapDayKey));
    }
  }
}

/// Cache entry for jamaat times with expiration
class _CachedJamaatTimes {
  final Map<String, String> times;
  final DateTime cachedAt;

  _CachedJamaatTimes({required this.times, required this.cachedAt});

  bool isExpired(Duration expiry) {
    return DateTime.now().difference(cachedAt) > expiry;
  }
}
