import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jamaat_time/services/app_update_manifest.dart';
import 'package:jamaat_time/services/app_update_service.dart';
import 'package:jamaat_time/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final List<int> apkBytes = List<int>.generate(5000, (i) => i % 251);

Map<String, dynamic> manifestJson({int build = 16, String notes = ''}) => {
  'schemaVersion': 1,
  'packageId': 'com.sadat.jamaattime',
  'versionName': '2.0.57',
  'versionCode': 2000 + build,
  'minSdk': 24,
  'abis': ['arm64-v8a'],
  'apkAssetName': 'JamaatTime-2.0.57+$build.apk',
  'sizeBytes': apkBytes.length,
  'sha256': sha256.convert(apkBytes).toString(),
  'notes': notes,
};

final manifest = AppUpdateManifest.parse(jsonEncode(manifestJson()));

http.Response manifestResponse([Map<String, dynamic>? json]) =>
    http.Response.bytes(utf8.encode(jsonEncode(json ?? manifestJson())), 200);

void main() {
  late Directory updatesDir;
  late DateTime now;
  late int requests;
  late bool foreground;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // SettingsService keeps its first prefs instance, so reset through it.
    await SettingsService().setUpdateLastCheckMs(null);
    await SettingsService().setUpdateSnooze(versionCode: 0, untilMs: 0);
    final tmp = await Directory.systemTemp.createTemp('app_update_test');
    updatesDir = Directory('${tmp.path}/updates');
    now = DateTime(2026, 12, 27, 9);
    requests = 0;
    foreground = true;
  });

  tearDown(() => updatesDir.parent.delete(recursive: true));

  AppUpdateService build(
    http.Client client, {
    int installedCode = 2015,
    int sdkInt = 34,
    bool isAndroid = true,
    Future<bool> Function(String)? installerOpener,
  }) => AppUpdateService(
    clientFactory: () => client,
    now: () => now,
    updatesDirectory: () async => updatesDir,
    deviceProfile: () async => AppUpdateDeviceProfile(
      installedVersionCode: installedCode,
      sdkInt: sdkInt,
      supportedAbis: const ['arm64-v8a'],
    ),
    installerOpener: installerOpener ?? (_) async => true,
    isForeground: () => foreground,
    isAndroid: isAndroid,
  );

  MockClient answering(
    FutureOr<http.Response> Function(http.Request) handler,
  ) => MockClient((request) async {
    requests++;
    return handler(request);
  });

  List<String> filesLeft() => updatesDir.existsSync()
      ? (updatesDir.listSync().map((e) => e.uri.pathSegments.last).toList()
          ..sort())
      : [];

  group('manual check', () {
    test('offers a newer release and decodes Bangla notes', () async {
      Uri? url;
      final service = build(
        answering((request) {
          url = request.url;
          return manifestResponse(manifestJson(notes: 'নতুন সুবিধা'));
        }),
      );
      final result = await service.checkForUpdate();
      expect(url, AppUpdateManifest.latestManifestUri);
      expect((result as AppUpdateAvailable).manifest.notes, 'নতুন সুবিধা');
    });

    test('says up to date when the same build is installed', () async {
      final service = build(
        answering((_) => manifestResponse()),
        installedCode: 2016,
      );
      expect(await service.checkForUpdate(), isA<AppUpdateUpToDate>());
    });

    test('says incompatible on an old Android version', () async {
      final service = build(answering((_) => manifestResponse()), sdkInt: 23);
      expect(await service.checkForUpdate(), isA<AppUpdateIncompatible>());
    });

    test('a failed check is never reported as up to date', () async {
      for (final handler in <http.Response Function(http.Request)>[
        (_) => http.Response('Not Found', 404),
        (_) => http.Response('{"schema', 200),
        (_) => throw http.ClientException('offline'),
      ]) {
        final service = build(answering(handler));
        expect(await service.checkForUpdate(), isA<AppUpdateCheckFailed>());
      }
    });

    test('ignores the 6-hour limit and Later', () async {
      final service = build(answering((_) => manifestResponse()));
      await service.checkForUpdate();
      await service.snooze(manifest);
      expect(await service.checkForUpdate(), isA<AppUpdateAvailable>());
      expect(requests, 2);
    });
  });

  group('automatic check', () {
    test('runs at most once every 6 hours', () async {
      final service = build(answering((_) => manifestResponse()));
      expect(await service.checkForAutomaticPrompt(), isNotNull);
      now = now.add(const Duration(hours: 5, minutes: 59));
      expect(await service.checkForAutomaticPrompt(), isNull);
      expect(requests, 1);
      now = now.add(const Duration(minutes: 2));
      expect(await service.checkForAutomaticPrompt(), isNotNull);
      expect(requests, 2);
    });

    test('tries again at once after being offline', () async {
      var offline = true;
      final service = build(
        answering((_) {
          if (offline) throw http.ClientException('offline');
          return manifestResponse();
        }),
      );
      expect(await service.checkForAutomaticPrompt(), isNull);
      offline = false;
      expect(await service.checkForAutomaticPrompt(), isNotNull);
    });

    test('Later hides that release for 24 hours', () async {
      final service = build(answering((_) => manifestResponse()));
      await service.snooze(manifest);
      now = now.add(const Duration(hours: 23));
      expect(await service.checkForAutomaticPrompt(), isNull);
      now = now.add(const Duration(hours: 7));
      expect(await service.checkForAutomaticPrompt(), isNotNull);
    });

    test('Later does not hide a newer release', () async {
      final service = build(
        answering((_) => manifestResponse(manifestJson(build: 17))),
      );
      await service.snooze(manifest);
      expect((await service.checkForAutomaticPrompt())?.versionCode, 2017);
    });

    test('does nothing off Android, in the background, or when a prompt is '
        'already open', () async {
      final client = answering((_) => manifestResponse());
      expect(
        await build(client, isAndroid: false).checkForAutomaticPrompt(),
        isNull,
      );
      final service = build(client);
      foreground = false;
      expect(await service.checkForAutomaticPrompt(), isNull);
      foreground = true;
      service.promptVisible = true;
      expect(await service.checkForAutomaticPrompt(), isNull);
      expect(requests, 0);
    });

    test('removes unfinished and already installed downloads', () async {
      await updatesDir.create(recursive: true);
      for (final name in [
        'jamaattime-2014.apk',
        'jamaattime-2015.apk',
        'jamaattime-2016.apk',
        'jamaattime-2016.apk.part',
      ]) {
        await File('${updatesDir.path}/$name').writeAsString('x');
      }
      await build(
        answering((_) => http.Response('', 404)),
      ).checkForAutomaticPrompt();
      expect(filesLeft(), ['jamaattime-2016.apk']);
    });
  });

  group('download', () {
    Future<AppUpdateFailure> failureOf(Future<File> future) async {
      try {
        await future;
      } on AppUpdateException catch (e) {
        return e.kind;
      }
      fail('expected an AppUpdateException');
    }

    test('verifies, keeps the APK and lifts the 6-hour limit', () async {
      Uri? url;
      final service = build(
        answering((request) {
          if (request.url == AppUpdateManifest.latestManifestUri) {
            return manifestResponse();
          }
          url = request.url;
          return http.Response.bytes(apkBytes, 200);
        }),
      );
      await service.checkForAutomaticPrompt();

      final progress = <int>[];
      final apk = await service.downloadAndVerify(
        manifest,
        onProgress: progress.add,
      );
      expect(url, manifest.apkDownloadUri);
      expect(await apk.readAsBytes(), apkBytes);
      expect(progress.last, apkBytes.length);
      expect(filesLeft(), ['jamaattime-2016.apk']);
      expect((await service.readyApkFor(manifest))?.path, apk.path);
      expect(await service.checkForAutomaticPrompt(), isNotNull);
    });

    test('rejects tampered, short and long files', () async {
      for (final bytes in [
        List<int>.of(apkBytes)..[10] ^= 0xFF,
        apkBytes.sublist(0, 4000),
        [...apkBytes, 0],
      ]) {
        final service = build(
          answering((_) => http.Response.bytes(bytes, 200)),
        );
        expect(
          await failureOf(service.downloadAndVerify(manifest)),
          AppUpdateFailure.verification,
        );
        expect(filesLeft(), isEmpty);
      }
    });

    test('reports server and connection errors', () async {
      expect(
        await failureOf(
          build(
            answering((_) => http.Response('', 404)),
          ).downloadAndVerify(manifest),
        ),
        AppUpdateFailure.httpStatus,
      );
      expect(
        await failureOf(
          build(
            answering((_) => throw http.ClientException('offline')),
          ).downloadAndVerify(manifest),
        ),
        AppUpdateFailure.network,
      );
      expect(filesLeft(), isEmpty);
    });

    test('cancel stops it and leaves nothing behind', () async {
      final body = StreamController<List<int>>();
      final service = build(
        MockClient.streaming(
          (_, _) async => http.StreamedResponse(body.stream, 200),
        ),
      );
      final token = AppUpdateCancelToken();
      final started = Completer<void>();
      final failure = failureOf(
        service.downloadAndVerify(
          manifest,
          cancelToken: token,
          onProgress: (_) => started.complete(),
        ),
      );
      body.add(apkBytes.sublist(0, 1000));
      await started.future;
      token.cancel();
      body.add(apkBytes.sublist(1000, 1010));
      unawaited(body.close());
      expect(await failure, AppUpdateFailure.cancelled);
      expect(filesLeft(), isEmpty);
    });
  });

  test('openInstaller reports a failed launch', () async {
    final client = answering((_) => http.Response('', 404));
    expect(await build(client).openInstaller(File('a.apk')), isTrue);
    final broken = build(client, installerOpener: (_) => throw StateError('x'));
    expect(await broken.openInstaller(File('a.apk')), isFalse);
  });
}
