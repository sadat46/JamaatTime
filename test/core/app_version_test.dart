import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/core/app_version.dart';

void main() {
  group('AppVersion.publicBuildNumber', () {
    test('keeps normal pubspec build numbers unchanged', () {
      expect(AppVersion.publicBuildNumber('10'), '10');
      expect(AppVersion.publicBuildNumber('15'), '15');
    });

    test('normalizes Flutter split APK version codes', () {
      expect(AppVersion.publicBuildNumber('1010'), '10');
      expect(AppVersion.publicBuildNumber('2010'), '10');
      expect(AppVersion.publicBuildNumber('4010'), '10');
      expect(AppVersion.publicBuildNumber('2015'), '15');
    });

    test('returns non-numeric values unchanged', () {
      expect(AppVersion.publicBuildNumber('unknown'), 'unknown');
    });
  });

  test('label uses the normalized public build number', () {
    expect(
      AppVersion.label(version: '2.0.46', buildNumber: '2010'),
      'v 2.0.46 (10)',
    );
  });

  group('AppVersion.isNewer', () {
    bool newer(String tag, {String version = '2.0.55', String build = '2013'}) {
      return AppVersion.isNewer(tag: tag, version: version, buildNumber: build);
    }

    test('compares version numbers', () {
      expect(newer('2.0.56+15'), isTrue);
      expect(newer('v2.1'), isTrue);
      expect(newer('2.0.100'), isTrue);
      expect(newer('2.0.52+99'), isFalse);
    });

    test('uses the build number when the version is the same', () {
      expect(newer('2.0.55+14'), isTrue);
      expect(newer('2.0.55+13'), isFalse);
      expect(newer('2.0.55+12'), isFalse);
      expect(newer('2.0.55'), isFalse);
    });

    test('ignores tags without a version', () {
      expect(newer('latest'), isFalse);
    });
  });
}
