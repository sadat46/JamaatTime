import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'app_update_manifest.dart';
import 'settings_service.dart';

/// In-app updater for the sideloaded Android build.
///
/// Reads `app-update.json` from the latest GitHub release, decides whether to
/// prompt, downloads the APK into private storage while hashing it, and hands
/// the verified file to Android's installer. Android always shows its own
/// install confirmation and refuses an APK signed with a different key.
class AppUpdateService {
  AppUpdateService({
    http.Client Function()? clientFactory,
    DateTime Function()? now,
    Future<Directory> Function()? updatesDirectory,
    Future<AppUpdateDeviceProfile> Function()? deviceProfile,
    Future<bool> Function(String apkPath)? installerOpener,
    bool Function()? isForeground,
    bool? isAndroid,
  }) : _clientFactory = clientFactory ?? http.Client.new,
       _now = now ?? DateTime.now,
       _updatesDirectory = updatesDirectory ?? _defaultUpdatesDirectory,
       _deviceProfile = deviceProfile ?? _defaultDeviceProfile,
       _installerOpener = installerOpener ?? _openWithSystemInstaller,
       _isForeground = isForeground ?? _defaultIsForeground,
       isSupported = isAndroid ?? Platform.isAndroid;

  static final AppUpdateService instance = AppUpdateService();

  static const Duration autoCheckInterval = Duration(hours: 6);
  static const Duration snoozeDuration = Duration(hours: 24);
  static const Duration _checkTimeout = Duration(seconds: 20);
  static const Duration _connectTimeout = Duration(seconds: 30);
  static const Duration _stallTimeout = Duration(seconds: 30);

  static final RegExp _apkFilePattern = RegExp(r'^jamaattime-(\d+)\.apk$');

  final http.Client Function() _clientFactory;
  final DateTime Function() _now;
  final Future<Directory> Function() _updatesDirectory;
  final Future<AppUpdateDeviceProfile> Function() _deviceProfile;
  final Future<bool> Function(String apkPath) _installerOpener;
  final bool Function() _isForeground;

  /// Only Android can install an APK.
  final bool isSupported;

  final SettingsService _settings = SettingsService();
  Future<AppUpdateCheckResult>? _inFlightCheck;
  bool _autoCheckRunning = false;
  bool _cleanedUp = false;
  bool _downloading = false;

  /// True while the update dialog is on screen.
  bool promptVisible = false;

  bool get isForeground => _isForeground();

  bool canPromptNow() => isSupported && !promptVisible && _isForeground();

  /// Manual check: ignores the 6-hour limit and "Later".
  Future<AppUpdateCheckResult> checkForUpdate() {
    return _inFlightCheck ??= _runCheck().whenComplete(() {
      _inFlightCheck = null;
    });
  }

  /// Automatic check on open/resume. Returns the release to offer, or null when
  /// nothing should be shown. Failures stay silent.
  Future<AppUpdateManifest?> checkForAutomaticPrompt() async {
    if (_autoCheckRunning || !canPromptNow()) return null;
    _autoCheckRunning = true;
    try {
      await _cleanupOnce();
      if (await _isThrottled()) return null;

      final result = await checkForUpdate();
      if (result is AppUpdateCheckFailed) {
        debugPrint('AppUpdateService: automatic check failed - $result');
      }
      if (result is! AppUpdateAvailable) return null;
      return await _isSnoozed(result.manifest) ? null : result.manifest;
    } catch (e) {
      debugPrint('AppUpdateService: automatic check error - $e');
      return null;
    } finally {
      _autoCheckRunning = false;
    }
  }

  Future<AppUpdateCheckResult> _runCheck() async {
    try {
      final device = await _deviceProfile();
      final manifest = await _fetchManifest();
      return switch (manifest.eligibilityFor(device)) {
        AppUpdateEligibility.eligible => AppUpdateAvailable(manifest),
        AppUpdateEligibility.notNewer => const AppUpdateUpToDate(),
        AppUpdateEligibility.incompatible => const AppUpdateIncompatible(),
      };
    } catch (e) {
      return AppUpdateCheckFailed('$e');
    }
  }

  Future<AppUpdateManifest> _fetchManifest() async {
    final client = _clientFactory();
    try {
      final response = await client
          .get(AppUpdateManifest.latestManifestUri)
          .timeout(_checkTimeout);
      // Any server answer counts toward the 6-hour limit. A pure network
      // failure throws above, so the next resume tries again.
      await _settings.setUpdateLastCheckMs(_now().millisecondsSinceEpoch);

      if (response.statusCode != 200) {
        throw HttpException('app-update.json returned ${response.statusCode}');
      }
      if (response.bodyBytes.length > AppUpdateManifest.maxManifestBytes) {
        throw const FormatException('app-update.json is too large');
      }
      // GitHub serves the asset as application/octet-stream, which
      // `response.body` would decode as Latin-1.
      return AppUpdateManifest.parse(utf8.decode(response.bodyBytes));
    } finally {
      client.close();
    }
  }

  Future<bool> _isThrottled() async {
    final last = await _settings.getUpdateLastCheckMs();
    if (last == null) return false;
    final elapsed = _now().millisecondsSinceEpoch - last;
    // Negative means the clock moved backwards: do not stay throttled.
    return elapsed >= 0 && elapsed < autoCheckInterval.inMilliseconds;
  }

  Future<bool> _isSnoozed(AppUpdateManifest manifest) async {
    final code = await _settings.getUpdateSnoozedCode();
    final until = await _settings.getUpdateSnoozedUntilMs();
    if (code == null || until == null || manifest.versionCode > code) {
      return false;
    }
    return _now().millisecondsSinceEpoch < until;
  }

  /// "Later": no automatic prompt for this release for 24 hours.
  Future<void> snooze(AppUpdateManifest manifest) => _settings.setUpdateSnooze(
    versionCode: manifest.versionCode,
    untilMs: _now().add(snoozeDuration).millisecondsSinceEpoch,
  );

  /// A previously verified download of [manifest], if still on disk. Only
  /// verified files are ever renamed to `.apk`, and the folder is private, so a
  /// size match is enough to reuse one.
  Future<File?> readyApkFor(AppUpdateManifest manifest) async {
    try {
      final file = await _apkFile(manifest.versionCode);
      if (await file.exists() && await file.length() == manifest.sizeBytes) {
        return file;
      }
    } catch (e) {
      debugPrint('AppUpdateService: ready APK lookup failed - $e');
    }
    return null;
  }

  /// Downloads to a `.part` file, hashing as bytes arrive, and renames it to
  /// `.apk` only if size and SHA-256 match. Throws [AppUpdateException]; the
  /// `.part` file never survives a failure.
  Future<File> downloadAndVerify(
    AppUpdateManifest manifest, {
    void Function(int receivedBytes)? onProgress,
    AppUpdateCancelToken? cancelToken,
  }) async {
    if (_downloading) {
      throw const AppUpdateException(
        AppUpdateFailure.io,
        'A download is already in progress',
      );
    }
    _downloading = true;
    final client = _clientFactory();
    cancelToken?._onCancel = client.close;
    File? partFile;
    try {
      final apkFile = await _apkFile(manifest.versionCode);
      await apkFile.parent.create(recursive: true);
      partFile = File('${apkFile.path}.part');

      final response = await client
          .send(http.Request('GET', manifest.apkDownloadUri))
          .timeout(_connectTimeout);
      _throwIfCancelled(cancelToken);
      if (response.statusCode != 200) {
        throw AppUpdateException(
          AppUpdateFailure.httpStatus,
          'APK download returned ${response.statusCode}',
        );
      }

      final digest = _DigestCapture();
      final hasher = crypto.sha256.startChunkedConversion(digest);
      final output = await partFile.open(mode: FileMode.write);
      var received = 0;
      var lastPercent = -1;
      try {
        await for (final chunk in response.stream.timeout(_stallTimeout)) {
          _throwIfCancelled(cancelToken);
          received += chunk.length;
          if (received > manifest.sizeBytes) break;
          hasher.add(chunk);
          await output.writeFrom(chunk);
          final percent = received * 100 ~/ manifest.sizeBytes;
          if (percent != lastPercent) {
            lastPercent = percent;
            onProgress?.call(received);
          }
        }
      } finally {
        await output.close();
      }
      _throwIfCancelled(cancelToken);
      hasher.close();

      if (received != manifest.sizeBytes ||
          digest.value.toString() != manifest.sha256) {
        throw AppUpdateException(
          AppUpdateFailure.verification,
          'Got $received of ${manifest.sizeBytes} bytes, hash ${digest.value}',
        );
      }
      final apk = await partFile.rename(apkFile.path);
      // Android can kill the app when the user first allows it to install
      // apps. Lift the limit so reopening offers the finished download at once.
      await _settings.setUpdateLastCheckMs(null);
      return apk;
    } catch (e) {
      await _deleteQuietly(partFile);
      throw _classify(e, cancelToken);
    } finally {
      cancelToken?._onCancel = null;
      client.close();
      _downloading = false;
    }
  }

  static void _throwIfCancelled(AppUpdateCancelToken? token) {
    if (token?.isCancelled ?? false) {
      throw const AppUpdateException(AppUpdateFailure.cancelled, 'Cancelled');
    }
  }

  static AppUpdateException _classify(
    Object error,
    AppUpdateCancelToken? cancelToken,
  ) {
    // Cancelling closes the client, which surfaces as a network error.
    if (cancelToken?.isCancelled ?? false) {
      return const AppUpdateException(AppUpdateFailure.cancelled, 'Cancelled');
    }
    if (error is AppUpdateException) return error;
    if (error is FileSystemException) {
      const enospc = 28;
      return AppUpdateException(
        error.osError?.errorCode == enospc
            ? AppUpdateFailure.storageFull
            : AppUpdateFailure.io,
        '$error',
      );
    }
    return AppUpdateException(AppUpdateFailure.network, '$error');
  }

  /// Opens Android's installer. Returns false if it could not be opened.
  Future<bool> openInstaller(File apk) async {
    try {
      return await _installerOpener(apk.path);
    } catch (e) {
      debugPrint('AppUpdateService: installer launch failed - $e');
      return false;
    }
  }

  Future<void> _cleanupOnce() async {
    if (_cleanedUp) return;
    _cleanedUp = true;
    try {
      final device = await _deviceProfile();
      await cleanupDownloads(installedVersionCode: device.installedVersionCode);
    } catch (e) {
      debugPrint('AppUpdateService: cleanup failed - $e');
    }
  }

  /// Deletes unfinished downloads and APKs that are already installed.
  Future<void> cleanupDownloads({required int installedVersionCode}) async {
    if (_downloading) return;
    final dir = await _updatesDirectory();
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      final code = int.tryParse(
        _apkFilePattern.firstMatch(name)?.group(1) ?? '',
      );
      if (name.endsWith('.part') ||
          (code != null && code <= installedVersionCode)) {
        await _deleteQuietly(entity);
      }
    }
  }

  Future<File> _apkFile(int versionCode) async {
    final dir = await _updatesDirectory();
    return File('${dir.path}/jamaattime-$versionCode.apk');
  }

  static Future<void> _deleteQuietly(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('AppUpdateService: could not delete ${file.path} - $e');
    }
  }

  static Future<Directory> _defaultUpdatesDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/updates');
  }

  static Future<AppUpdateDeviceProfile> _defaultDeviceProfile() async {
    final info = await PackageInfo.fromPlatform();
    final android = await DeviceInfoPlugin().androidInfo;
    return AppUpdateDeviceProfile(
      installedVersionCode: int.parse(info.buildNumber),
      sdkInt: android.version.sdkInt,
      supportedAbis: android.supportedAbis,
    );
  }

  static Future<bool> _openWithSystemInstaller(String apkPath) async {
    final result = await OpenFilex.open(
      apkPath,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type == ResultType.done) return true;
    debugPrint('AppUpdateService: ${result.type} - ${result.message}');
    return false;
  }

  static bool _defaultIsForeground() =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
}

sealed class AppUpdateCheckResult {
  const AppUpdateCheckResult();
}

class AppUpdateAvailable extends AppUpdateCheckResult {
  const AppUpdateAvailable(this.manifest);
  final AppUpdateManifest manifest;
}

class AppUpdateUpToDate extends AppUpdateCheckResult {
  const AppUpdateUpToDate();
}

/// Newer, but not installable on this phone (Android version or CPU).
class AppUpdateIncompatible extends AppUpdateCheckResult {
  const AppUpdateIncompatible();
}

/// Never reported to the user as "up to date".
class AppUpdateCheckFailed extends AppUpdateCheckResult {
  const AppUpdateCheckFailed(this.reason);
  final String reason;

  @override
  String toString() => reason;
}

enum AppUpdateFailure {
  network,
  httpStatus,
  verification,
  storageFull,
  cancelled,
  io,
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.kind, this.message);
  final AppUpdateFailure kind;
  final String message;

  @override
  String toString() => 'AppUpdateException(${kind.name}): $message';
}

class AppUpdateCancelToken {
  bool _cancelled = false;
  void Function()? _onCancel;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel?.call();
  }
}

class _DigestCapture implements Sink<crypto.Digest> {
  late final crypto.Digest value;

  @override
  void add(crypto.Digest data) => value = data;

  @override
  void close() {}
}
