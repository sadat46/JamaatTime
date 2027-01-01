import 'dart:convert';

import '../core/app_version.dart';

/// Strict model of the `app-update.json` asset attached to every GitHub
/// release (written by `tool/prepare_release.ps1`).
///
/// Anything that does not match the release contract is rejected with a
/// [FormatException]; the updater treats that as "could not check", never as
/// "up to date".
class AppUpdateManifest {
  const AppUpdateManifest({
    required this.versionName,
    required this.versionCode,
    required this.minSdk,
    required this.abis,
    required this.apkAssetName,
    required this.sizeBytes,
    required this.sha256,
    this.notes = '',
  });

  static const int supportedSchemaVersion = 1;
  static const String expectedPackageId = 'com.sadat.jamaattime';

  /// Overridable at build time only, so a test build can be pointed at a local
  /// server instead of the public releases.
  static const String releasesUrl = String.fromEnvironment(
    'UPDATE_RELEASES_URL',
    defaultValue: 'https://github.com/sadat46/jaamat-time-release/releases',
  );

  static const int maxManifestBytes = 64 * 1024;
  static const int maxApkSizeBytes = 512 * 1024 * 1024;

  /// GitHub's web download path rather than its REST API, which is rate
  /// limited per IP address.
  static final Uri latestManifestUri = Uri.parse(
    '$releasesUrl/latest/download/app-update.json',
  );
  static final Uri latestReleasePageUri = Uri.parse('$releasesUrl/latest');

  static final RegExp _versionNamePattern = RegExp(r'^\d+(\.\d+){1,3}$');
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

  final String versionName;

  /// The APK's real versionCode, including the split-per-ABI prefix (2016).
  final int versionCode;
  final int minSdk;
  final List<String> abis;
  final String apkAssetName;
  final int sizeBytes;

  /// Lowercase hex SHA-256 of the APK.
  final String sha256;
  final String notes;

  /// Release tag, e.g. `2.0.57+16`.
  String get tag => _tagFor(versionName, versionCode);

  /// Built from validated fields: the app never follows a URL taken from the
  /// manifest.
  Uri get apkDownloadUri => Uri.parse(
    '$releasesUrl/download/'
    '${Uri.encodeComponent(tag)}/${Uri.encodeComponent(apkAssetName)}',
  );

  static String _tagFor(String versionName, int versionCode) =>
      '$versionName+${AppVersion.publicBuildNumber('$versionCode')}';

  /// Throws [FormatException] on any contract breach.
  static AppUpdateManifest parse(String body) {
    final Object? json = jsonDecode(body);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('app-update.json is not a JSON object');
    }
    if (json['schemaVersion'] != supportedSchemaVersion) {
      throw FormatException(
        'Unsupported schemaVersion: ${json['schemaVersion']}',
      );
    }
    if (json['packageId'] != expectedPackageId) {
      throw FormatException('Unexpected packageId: ${json['packageId']}');
    }

    final versionName = _requireString(json, 'versionName');
    if (!_versionNamePattern.hasMatch(versionName)) {
      throw FormatException('Malformed versionName: $versionName');
    }
    final versionCode = _requirePositiveInt(json, 'versionCode');
    final minSdk = _requirePositiveInt(json, 'minSdk');

    final abis = json['abis'];
    if (abis is! List ||
        abis.isEmpty ||
        abis.any((abi) => abi is! String || abi.trim().isEmpty)) {
      throw const FormatException('abis must be a non-empty list of strings');
    }

    final apkAssetName = _requireString(json, 'apkAssetName');
    final expectedName = 'JamaatTime-${_tagFor(versionName, versionCode)}.apk';
    if (apkAssetName != expectedName) {
      throw FormatException(
        'apkAssetName "$apkAssetName" does not match "$expectedName"',
      );
    }

    final sizeBytes = _requirePositiveInt(json, 'sizeBytes');
    if (sizeBytes > maxApkSizeBytes) {
      throw FormatException('sizeBytes is implausibly large: $sizeBytes');
    }
    final sha256 = _requireString(json, 'sha256').toLowerCase();
    if (!_sha256Pattern.hasMatch(sha256)) {
      throw const FormatException('sha256 must be 64 hex characters');
    }
    final notes = json['notes'];
    if (notes != null && notes is! String) {
      throw const FormatException('notes must be a string');
    }

    return AppUpdateManifest(
      versionName: versionName,
      versionCode: versionCode,
      minSdk: minSdk,
      abis: List<String>.unmodifiable(abis),
      apkAssetName: apkAssetName,
      sizeBytes: sizeBytes,
      sha256: sha256,
      notes: (notes as String?)?.trim() ?? '',
    );
  }

  /// Whether this release can replace the installed build on this device.
  AppUpdateEligibility eligibilityFor(AppUpdateDeviceProfile device) {
    if (versionCode <= device.installedVersionCode) {
      return AppUpdateEligibility.notNewer;
    }
    if (device.sdkInt < minSdk || !abis.any(device.supportedAbis.contains)) {
      return AppUpdateEligibility.incompatible;
    }
    return AppUpdateEligibility.eligible;
  }

  static String _requireString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('$key must be a non-empty string');
    }
    return value.trim();
  }

  static int _requirePositiveInt(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! int || value <= 0) {
      throw FormatException('$key must be a positive integer');
    }
    return value;
  }
}

enum AppUpdateEligibility { eligible, notNewer, incompatible }

class AppUpdateDeviceProfile {
  const AppUpdateDeviceProfile({
    required this.installedVersionCode,
    required this.sdkInt,
    required this.supportedAbis,
  });

  final int installedVersionCode;
  final int sdkInt;
  final List<String> supportedAbis;
}
