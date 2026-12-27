import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../utils/jamaat_day_key.dart';
import 'settings_service.dart';

/// Fajr / Dhuhr / Asr / Isha — Maghrib is intentionally absent because it's
/// always derived from prayer Maghrib + the cantt-specific offset table in
/// [PrayerAuxCalculator], not edited locally.
class LocalJamaatTimes {
  const LocalJamaatTimes({
    required this.fajr,
    required this.dhuhr,
    required this.asr,
    required this.isha,
  });

  final String fajr;
  final String dhuhr;
  final String asr;
  final String isha;

  Map<String, dynamic> toJamaatMap() => <String, dynamic>{
        'fajr': fajr,
        'dhuhr': dhuhr,
        'asr': asr,
        'isha': isha,
      };

  Map<String, String> toJson() => <String, String>{
        'fajr': fajr,
        'dhuhr': dhuhr,
        'asr': asr,
        'isha': isha,
      };

  static LocalJamaatTimes? tryFromJson(Map<String, dynamic> json) {
    final fajr = json['fajr']?.toString();
    final dhuhr = json['dhuhr']?.toString();
    final asr = json['asr']?.toString();
    final isha = json['isha']?.toString();
    if (fajr == null || dhuhr == null || asr == null || isha == null) {
      return null;
    }
    return LocalJamaatTimes(fajr: fajr, dhuhr: dhuhr, asr: asr, isha: isha);
  }
}

/// Loads `assets/data/local.csv` once, caches it, and combines bundled
/// defaults with user overrides stored locally. Both are keyed by day of the
/// year, so they apply every year.
///
/// Phase 4 of PRAYER_LOCATION_FIX_PLAN. Local Mosque mode never uploads
/// anywhere; overrides are device-local only.
class LocalJamaatService {
  LocalJamaatService._({
    Future<String> Function()? assetLoader,
    SettingsService? settingsService,
  })  : _assetLoader = assetLoader ??
            (() => rootBundle.loadString(_csvAssetPath)),
        _settingsService = settingsService ?? SettingsService();

  static const String _csvAssetPath = 'assets/data/local.csv';

  static final LocalJamaatService _instance = LocalJamaatService._();
  factory LocalJamaatService() => _instance;

  /// Testing-only constructor that injects a custom asset loader.
  factory LocalJamaatService.forTesting({
    required Future<String> Function() assetLoader,
    SettingsService? settingsService,
  }) =>
      LocalJamaatService._(
        assetLoader: assetLoader,
        settingsService: settingsService,
      );

  final Future<String> Function() _assetLoader;
  final SettingsService _settingsService;
  Map<String, LocalJamaatTimes>? _csvCache;
  Future<Map<String, LocalJamaatTimes>>? _csvLoadFuture;

  /// Effective Local Mosque Jamaat times for [date].
  ///
  /// Order: user override (if any) → bundled CSV default → null. A
  /// 29 February with neither follows the 28th, including its override.
  Future<LocalJamaatTimes?> getEffectiveTimesForDate(DateTime date) async {
    final overrides = await _readOverrides();
    final csv = await _loadCsv();
    final key = jamaatDayKey(date);
    return overrides[key] ??
        csv[key] ??
        (key == jamaatLeapDayKey
            ? overrides[jamaatLeapDayFallbackKey] ??
                  csv[jamaatLeapDayFallbackKey]
            : null);
  }

  /// User override for [date], or null if none has been saved.
  Future<LocalJamaatTimes?> getOverrideForDate(DateTime date) async {
    final overrides = await _readOverrides();
    return overrides[jamaatDayKey(date)];
  }

  /// Bundled CSV default for [date], or null if the asset has no entry.
  Future<LocalJamaatTimes?> getCsvDefaultForDate(DateTime date) async {
    final csv = await _loadCsv();
    return csv[jamaatDayKey(date)];
  }

  /// Save a user-edited override for [date]. Never uploads anywhere.
  Future<void> setOverrideForDate(
    DateTime date,
    LocalJamaatTimes times,
  ) async {
    final overrides = await _readOverrides();
    overrides[jamaatDayKey(date)] = times;
    await _writeOverrides(overrides);
  }

  /// Remove the override for [date], returning it to the bundled CSV default.
  Future<void> clearOverrideForDate(DateTime date) async {
    final overrides = await _readOverrides();
    if (overrides.remove(jamaatDayKey(date)) == null) return;
    await _writeOverrides(overrides);
  }

  /// Normalize a user-typed time string. Accepts `HH:mm`, `H:mm`,
  /// `hh:mm AM/PM`, or `h:mm AM/PM`. Returns canonical `HH:mm` or null if
  /// the input is unparseable / out of range.
  static String? parseTimeInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // 24-hour: H:mm or HH:mm
    final h24 = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(trimmed);
    if (h24 != null) {
      final hour = int.parse(h24.group(1)!);
      final minute = int.parse(h24.group(2)!);
      if (hour > 23 || minute > 59) return null;
      return _format(hour, minute);
    }

    // 12-hour: h:mm AM/PM (case-insensitive)
    final h12 = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp])[Mm]$').firstMatch(trimmed);
    if (h12 != null) {
      var hour = int.parse(h12.group(1)!);
      final minute = int.parse(h12.group(2)!);
      final marker = h12.group(3)!.toUpperCase();
      if (hour < 1 || hour > 12 || minute > 59) return null;
      if (marker == 'A') {
        if (hour == 12) hour = 0;
      } else {
        if (hour != 12) hour += 12;
      }
      return _format(hour, minute);
    }

    return null;
  }

  static String _format(int hour, int minute) {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  // ──────────────────────────────────────────────────────────────────────────
  // CSV loader
  // ──────────────────────────────────────────────────────────────────────────

  Future<Map<String, LocalJamaatTimes>> _loadCsv() async {
    if (_csvCache != null) return _csvCache!;
    _csvLoadFuture ??= _doLoadCsv();
    _csvCache = await _csvLoadFuture!;
    return _csvCache!;
  }

  Future<Map<String, LocalJamaatTimes>> _doLoadCsv() async {
    final raw = await _assetLoader();
    final rows = const CsvToListConverter(
      eol: '\n',
      shouldParseNumbers: false,
    ).convert(raw);
    if (rows.isEmpty) return <String, LocalJamaatTimes>{};

    final result = <String, LocalJamaatTimes>{};
    // Skip header row.
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.length < 5) continue;
      final dateRaw = row[0]?.toString().trim() ?? '';
      if (dateRaw.isEmpty) continue;
      final dayKey = parseJamaatDayKey(dateRaw);
      if (dayKey == null) continue;

      final fajr = parseTimeInput(row[1]?.toString() ?? '');
      final dhuhr = parseTimeInput(row[2]?.toString() ?? '');
      final asr = parseTimeInput(row[3]?.toString() ?? '');
      final isha = parseTimeInput(row[4]?.toString() ?? '');
      if (fajr == null || dhuhr == null || asr == null || isha == null) {
        continue;
      }

      result[dayKey] = LocalJamaatTimes(
        fajr: fajr,
        dhuhr: dhuhr,
        asr: asr,
        isha: isha,
      );
    }
    return result;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Override storage
  // ──────────────────────────────────────────────────────────────────────────

  Future<Map<String, LocalJamaatTimes>> _readOverrides() async {
    final raw = await _settingsService.getLocalJamaatOverridesRaw();
    if (raw == null || raw.isEmpty) return <String, LocalJamaatTimes>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, LocalJamaatTimes>{};
      final result = <String, LocalJamaatTimes>{};
      // Overrides saved before timetables became yearless have YYYY-MM-DD keys.
      // Applying keys in descending length order, then by date, lets a newer
      // year beat an older one and a yearless key beat both.
      final keys = decoded.keys.whereType<String>().toList()
        ..sort((a, b) {
          final byLength = b.length.compareTo(a.length);
          return byLength != 0 ? byLength : a.compareTo(b);
        });
      for (final key in keys) {
        final dayKey = _overrideDayKey(key);
        final value = decoded[key];
        if (dayKey == null || value is! Map) continue;
        final times = LocalJamaatTimes.tryFromJson(
          Map<String, dynamic>.from(value),
        );
        if (times != null) {
          result[dayKey] = times;
        }
      }
      return result;
    } catch (_) {
      return <String, LocalJamaatTimes>{};
    }
  }

  static String? _overrideDayKey(String key) {
    final match = RegExp(r'^(?:\d{4}-)?(\d{2}-\d{2})$').firstMatch(key);
    return match?.group(1);
  }

  Future<void> _writeOverrides(
    Map<String, LocalJamaatTimes> overrides,
  ) async {
    if (overrides.isEmpty) {
      await _settingsService.setLocalJamaatOverridesRaw(null);
      return;
    }
    final encoded = jsonEncode(
      overrides.map((k, v) => MapEntry(k, v.toJson())),
    );
    await _settingsService.setLocalJamaatOverridesRaw(encoded);
  }
}
