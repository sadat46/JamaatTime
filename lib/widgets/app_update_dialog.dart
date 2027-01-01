import 'dart:io';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/app_update_manifest.dart';
import '../services/app_update_service.dart';

enum _Phase { available, downloading, ready, failed }

/// Offers a new release, downloads it with progress and opens Android's
/// installer. All IO goes through [AppUpdateService].
class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog._({
    required this.manifest,
    required this.service,
    required this.readyApk,
  });

  final AppUpdateManifest manifest;
  final AppUpdateService service;

  /// An already verified download: the dialog opens straight on Install.
  final File? readyApk;

  static Future<void> show(
    BuildContext context,
    AppUpdateManifest manifest, {
    AppUpdateService? service,
  }) async {
    final updater = service ?? AppUpdateService.instance;
    if (updater.promptVisible) return;
    updater.promptVisible = true;
    try {
      final readyApk = await updater.readyApkFor(manifest);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AppUpdateDialog._(
          manifest: manifest,
          service: updater,
          readyApk: readyApk,
        ),
      );
    } finally {
      updater.promptVisible = false;
    }
  }

  /// Automatic check on open/resume: limited, snoozable, silent on error.
  static Future<void> maybePromptAutomatically(
    BuildContext context, {
    AppUpdateService? service,
  }) async {
    final updater = service ?? AppUpdateService.instance;
    final manifest = await updater.checkForAutomaticPrompt();
    // The app may have gone to the background during the network wait.
    if (manifest == null || !context.mounted || !updater.canPromptNow()) return;
    await show(context, manifest, service: updater);
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  late File? _apk = widget.readyApk;
  late _Phase _phase = _apk == null ? _Phase.available : _Phase.ready;
  int _receivedBytes = 0;
  AppUpdateFailure _failure = AppUpdateFailure.network;
  bool _installerFailed = false;
  AppUpdateCancelToken? _cancelToken;

  AppUpdateManifest get _manifest => widget.manifest;
  AppLocalizations get _strings => AppLocalizations.of(context);

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  Future<void> _startDownload() async {
    final token = AppUpdateCancelToken();
    setState(() {
      _phase = _Phase.downloading;
      _receivedBytes = 0;
      _cancelToken = token;
    });
    try {
      final apk = await widget.service.downloadAndVerify(
        _manifest,
        cancelToken: token,
        onProgress: (received) {
          if (mounted) setState(() => _receivedBytes = received);
        },
      );
      if (!mounted) return;
      setState(() {
        _apk = apk;
        _phase = _Phase.ready;
      });
      if (widget.service.isForeground) await _install();
    } on AppUpdateException catch (e) {
      debugPrint('AppUpdateDialog: $e');
      if (!mounted) return;
      setState(() {
        _failure = e.kind;
        _phase = e.kind == AppUpdateFailure.cancelled
            ? _Phase.available
            : _Phase.failed;
      });
    }
  }

  /// The dialog stays on Install, so cancelling Android's prompt does not mean
  /// downloading again.
  Future<void> _install() async {
    final opened = await widget.service.openInstaller(_apk!);
    if (mounted) setState(() => _installerFailed = !opened);
  }

  Future<void> _later() async {
    await widget.service.snooze(_manifest);
    if (mounted) Navigator.of(context).pop();
  }

  String get _failureMessage => switch (_failure) {
    AppUpdateFailure.storageFull => _strings.appUpdateErrorStorage,
    AppUpdateFailure.verification => _strings.appUpdateErrorVerification,
    AppUpdateFailure.io => _strings.appUpdateErrorSave,
    AppUpdateFailure.network ||
    AppUpdateFailure.httpStatus ||
    AppUpdateFailure.cancelled => _strings.appUpdateErrorNetwork,
  };

  static String _megabytes(int bytes) =>
      (bytes / (1024 * 1024)).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase != _Phase.downloading,
      child: AlertDialog(
        title: Text(switch (_phase) {
          _Phase.available => _strings.appUpdateAvailableTitle,
          _Phase.downloading => _strings.appUpdateDownloadingTitle,
          _Phase.ready => _strings.appUpdateReadyTitle,
          _Phase.failed => _strings.appUpdateFailedTitle,
        }),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _buildContent(context),
          ),
        ),
        actions: _buildActions(),
      ),
    );
  }

  List<Widget> _buildContent(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final total = _manifest.sizeBytes;
    switch (_phase) {
      case _Phase.available:
        return [
          Text(_strings.appUpdateAvailableBody(_manifest.versionName)),
          const SizedBox(height: 8),
          Text(_strings.appUpdateSize(_megabytes(total))),
          if (_manifest.notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_manifest.notes, style: small),
          ],
        ];
      case _Phase.downloading:
        final fraction = (_receivedBytes / total).clamp(0.0, 1.0);
        return [
          LinearProgressIndicator(value: fraction),
          const SizedBox(height: 12),
          Text(
            _strings.appUpdateProgress(
              (fraction * 100).floor(),
              _megabytes(_receivedBytes),
              _megabytes(total),
            ),
            style: small,
          ),
        ];
      case _Phase.ready:
        return [
          Text(_strings.appUpdateReadyBody(_manifest.versionName)),
          const SizedBox(height: 12),
          Text(_strings.appUpdateInstallHint, style: small),
          if (_installerFailed) ...[
            const SizedBox(height: 12),
            Text(
              _strings.appUpdateErrorInstaller,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ];
      case _Phase.failed:
        return [Text(_failureMessage)];
    }
  }

  List<Widget> _buildActions() {
    final later = TextButton(
      onPressed: _later,
      child: Text(_strings.appUpdateLater),
    );
    return switch (_phase) {
      _Phase.available => [
        later,
        ElevatedButton(
          onPressed: _startDownload,
          child: Text(_strings.appUpdateUpdate),
        ),
      ],
      _Phase.downloading => [
        TextButton(
          onPressed: () => _cancelToken?.cancel(),
          child: Text(_strings.appUpdateCancel),
        ),
      ],
      _Phase.ready => [
        later,
        ElevatedButton(
          onPressed: _install,
          child: Text(_strings.appUpdateInstall),
        ),
      ],
      _Phase.failed => [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_strings.appUpdateClose),
        ),
        ElevatedButton(
          onPressed: _startDownload,
          child: Text(_strings.appUpdateRetry),
        ),
      ],
    };
  }
}
