import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/services/app_update_manifest.dart';

Map<String, dynamic> validJson() => {
  'schemaVersion': 1,
  'packageId': 'com.sadat.jamaattime',
  'versionName': '2.0.57',
  'versionCode': 2016,
  'minSdk': 24,
  'abis': ['arm64-v8a'],
  'apkAssetName': 'JamaatTime-2.0.57+16.apk',
  'sizeBytes': 60000000,
  'sha256': 'AB' * 32,
  'notes': 'Bug fixes',
};

AppUpdateManifest parse(Map<String, dynamic> json) =>
    AppUpdateManifest.parse(jsonEncode(json));

void main() {
  test('accepts a valid manifest and builds the GitHub URLs itself', () {
    final manifest = parse(
      validJson()..['apkUrl'] = 'https://evil.example/app.apk',
    );
    expect(manifest.versionCode, 2016);
    expect(manifest.sha256, 'ab' * 32);
    expect(manifest.notes, 'Bug fixes');
    expect(manifest.tag, '2.0.57+16', reason: 'ABI prefix is not in the tag');
    expect(
      manifest.apkDownloadUri.toString(),
      'https://github.com/sadat46/jaamat-time-release/releases/download/'
      '2.0.57%2B16/JamaatTime-2.0.57%2B16.apk',
    );
    expect(
      AppUpdateManifest.latestManifestUri.toString(),
      'https://github.com/sadat46/jaamat-time-release/releases/latest/'
      'download/app-update.json',
    );
  });

  test('notes are optional', () {
    expect(parse(validJson()..remove('notes')).notes, '');
  });

  test('rejects missing fields', () {
    for (final key in validJson().keys.where((key) => key != 'notes')) {
      expect(
        () => parse(validJson()..remove(key)),
        throwsFormatException,
        reason: 'missing $key',
      );
    }
  });

  test('rejects values that break the contract', () {
    final bad = <String, List<Object>>{
      'schemaVersion': [2, '1'],
      'packageId': ['com.other.app'],
      'versionName': ['v2.0.57', '2.0.57-beta', '2'],
      'versionCode': ['2016', 2016.5, 0, 2017],
      'minSdk': [-1],
      'abis': [
        <String>[],
        [1],
        'arm64-v8a',
      ],
      'apkAssetName': ['JamaatTime-2.0.57.apk', 'JamaatTime-2.0.57+2016.apk'],
      'sizeBytes': [0, 600 * 1024 * 1024],
      'sha256': ['a' * 63, 'g' * 64],
      'notes': [1],
    };
    bad.forEach((key, values) {
      for (final value in values) {
        expect(
          () => parse(validJson()..[key] = value),
          throwsFormatException,
          reason: '$key = $value',
        );
      }
    });
    expect(() => AppUpdateManifest.parse('<html>'), throwsFormatException);
    expect(() => AppUpdateManifest.parse('[]'), throwsFormatException);
  });

  test('eligibility', () {
    AppUpdateEligibility check({
      int installed = 2015,
      int sdk = 34,
      List<String> abis = const ['arm64-v8a', 'armeabi-v7a'],
    }) => parse(validJson()).eligibilityFor(
      AppUpdateDeviceProfile(
        installedVersionCode: installed,
        sdkInt: sdk,
        supportedAbis: abis,
      ),
    );

    expect(check(), AppUpdateEligibility.eligible);
    expect(check(installed: 1013), AppUpdateEligibility.eligible);
    expect(check(installed: 2016), AppUpdateEligibility.notNewer);
    expect(check(installed: 2017), AppUpdateEligibility.notNewer);
    expect(check(sdk: 23), AppUpdateEligibility.incompatible);
    expect(check(abis: ['armeabi-v7a']), AppUpdateEligibility.incompatible);
  });
}
