import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/services/app_update_manifest.dart';
import 'package:jamaat_time/services/app_update_service.dart';
import 'package:jamaat_time/widgets/app_update_dialog.dart';

import '../helpers/localized_test_wrapper.dart';

const int apkSize = 60 * 1024 * 1024;

final manifest = AppUpdateManifest.parse(
  jsonEncode({
    'schemaVersion': 1,
    'packageId': 'com.sadat.jamaattime',
    'versionName': '2.0.57',
    'versionCode': 2016,
    'minSdk': 24,
    'abis': ['arm64-v8a'],
    'apkAssetName': 'JamaatTime-2.0.57+16.apk',
    'sizeBytes': apkSize,
    'sha256': 'ab' * 32,
    'notes': 'Updates inside the app',
  }),
);

class FakeUpdateService extends AppUpdateService {
  FakeUpdateService() : super(isAndroid: true);

  bool foreground = true;
  bool installerOpens = true;
  File? readyApk;
  AppUpdateManifest? automaticOffer;

  late Completer<File> download;
  late void Function(int) progress;
  late AppUpdateCancelToken token;
  int downloads = 0;
  int snoozes = 0;
  int installs = 0;

  @override
  bool get isForeground => foreground;

  @override
  bool canPromptNow() => foreground && !promptVisible;

  @override
  Future<AppUpdateManifest?> checkForAutomaticPrompt() async => automaticOffer;

  @override
  Future<File?> readyApkFor(AppUpdateManifest manifest) async => readyApk;

  @override
  Future<File> downloadAndVerify(
    AppUpdateManifest manifest, {
    void Function(int receivedBytes)? onProgress,
    AppUpdateCancelToken? cancelToken,
  }) {
    downloads++;
    progress = onProgress!;
    token = cancelToken!;
    download = Completer<File>();
    return download.future;
  }

  @override
  Future<void> snooze(AppUpdateManifest manifest) async => snoozes++;

  @override
  Future<bool> openInstaller(File apk) async {
    installs++;
    return installerOpens;
  }
}

Future<void> open(
  WidgetTester tester,
  FakeUpdateService service, {
  Locale locale = const Locale('en'),
  bool automatic = false,
}) async {
  await tester.pumpWidget(
    wrapWithLocale(
      locale: locale,
      child: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => automatic
                ? AppUpdateDialog.maybePromptAutomatically(
                    context,
                    service: service,
                  )
                : AppUpdateDialog.show(context, manifest, service: service),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows version, size and notes; Later snoozes and closes', (
    tester,
  ) async {
    final service = FakeUpdateService();
    await open(tester, service);
    expect(find.text('Version 2.0.57 is available.'), findsOneWidget);
    expect(find.text('Download size: 60.0 MB'), findsOneWidget);
    expect(find.text('Updates inside the app'), findsOneWidget);
    expect(service.promptVisible, isTrue);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.snoozes, 1);
    expect(service.promptVisible, isFalse);
  });

  testWidgets('shows progress and can be cancelled', (tester) async {
    final service = FakeUpdateService();
    await open(tester, service);
    await tester.tap(find.text('Update'));
    await tester.pump();
    service.progress(apkSize ~/ 2);
    await tester.pump();
    expect(find.text('50% · 30.0 of 60.0 MB'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    expect(service.token.isCancelled, isTrue);
    service.download.completeError(
      const AppUpdateException(AppUpdateFailure.cancelled, ''),
    );
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
  });

  testWidgets('a failed download explains why and can be retried', (
    tester,
  ) async {
    final service = FakeUpdateService();
    await open(tester, service);
    await tester.tap(find.text('Update'));
    await tester.pump();
    service.download.completeError(
      const AppUpdateException(AppUpdateFailure.verification, ''),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('did not pass verification'), findsOneWidget);
    expect(service.installs, 0);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Downloading update'), findsOneWidget);
    expect(service.downloads, 2);
  });

  testWidgets('opens the installer by itself after the download', (
    tester,
  ) async {
    final service = FakeUpdateService()..installerOpens = false;
    await open(tester, service);
    await tester.tap(find.text('Update'));
    await tester.pump();
    service.download.complete(File('a.apk'));
    await tester.pumpAndSettle();
    expect(service.installs, 1);
    expect(find.text('The installer could not be opened.'), findsOneWidget);

    service.installerOpens = true;
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    expect(service.installs, 2);
    expect(find.text('The installer could not be opened.'), findsNothing);
  });

  testWidgets('waits for Install when the app is in the background', (
    tester,
  ) async {
    final service = FakeUpdateService()..foreground = false;
    await open(tester, service);
    await tester.tap(find.text('Update'));
    await tester.pump();
    service.download.complete(File('a.apk'));
    await tester.pumpAndSettle();
    expect(find.text('Update ready'), findsOneWidget);
    expect(service.installs, 0);
  });

  testWidgets('an earlier download opens straight on Install, in Bangla', (
    tester,
  ) async {
    final service = FakeUpdateService()..readyApk = File('a.apk');
    await open(tester, service, locale: const Locale('bn'));
    expect(find.text('আপডেট প্রস্তুত'), findsOneWidget);
    expect(find.text('ইনস্টল করুন'), findsOneWidget);
    expect(service.downloads, 0);
  });

  testWidgets('the automatic check prompts only when there is an update', (
    tester,
  ) async {
    final service = FakeUpdateService();
    await open(tester, service, automatic: true);
    expect(find.byType(AlertDialog), findsNothing);

    service.automaticOffer = manifest;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
  });
}
