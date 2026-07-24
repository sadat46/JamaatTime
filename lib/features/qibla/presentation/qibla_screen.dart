import 'dart:async';
import 'dart:math' as math;

import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/location_service.dart';
import '../../../services/screen_awake_service.dart';
import '../../../services/settings_service.dart';
import '../../../utils/locale_digits.dart';
import '../platform/qibla_compass_channel.dart';
import '../qibla_math.dart';
import 'widgets/qibla_dial.dart';

enum _LocationState { loading, ready, unavailable }

class QiblaScreen extends StatefulWidget {
  const QiblaScreen({
    super.key,
    this.isActive = true,
    this.compassChannel,
    this.settingsService,
    this.locationService,
  });

  final bool isActive;
  final QiblaCompassChannel? compassChannel;
  final SettingsService? settingsService;
  final LocationService? locationService;

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver {
  late final QiblaCompassChannel _compass;
  late final SettingsService _settings;
  late final LocationService _location;

  StreamSubscription<CompassReading>? _subscription;

  _LocationState _locationState = _LocationState.loading;
  double? _latitude;
  double? _longitude;
  String? _placeName;

  double? _qiblaBearing;
  CompassReading? _reading;

  /// Latched so the confirmation buzz fires once on arrival, not on every
  /// sensor sample while the user holds the phone steady.
  bool _wasAligned = false;

  bool _wakeLockHeld = false;

  /// Null until the platform answers; the dial stays in its static form
  /// meanwhile so the layout does not jump.
  bool? _compassSupported;

  @override
  void initState() {
    super.initState();
    _compass = widget.compassChannel ?? QiblaCompassChannel();
    _settings = widget.settingsService ?? SettingsService();
    _location = widget.locationService ?? LocationService();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_resolveLocation());
  }

  @override
  void didUpdateWidget(covariant QiblaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _syncSubscription();
      if (widget.isActive) {
        unawaited(_refreshLocationIfMoved());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // A backgrounded app has no reason to keep the magnetometer awake.
    _syncSubscription();
    if (state == AppLifecycleState.resumed && widget.isActive) {
      unawaited(_refreshLocationIfMoved());
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    if (_wakeLockHeld) {
      unawaited(ScreenAwakeService.setEnabled(false));
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _shouldListen {
    if (!widget.isActive) return false;
    if (_locationState != _LocationState.ready) return false;
    if (_compassSupported != true) return false;
    return _isResumed;
  }

  void _syncSubscription() {
    if (_shouldListen) {
      _startListening();
    } else {
      _stopListening();
    }
    _syncWakeLock();
  }

  /// Finding the qibla means holding the phone up and turning slowly, which is
  /// exactly the interaction the display timeout interrupts.
  ///
  /// Note this is a process-wide window flag also driven by the Sahri/Iftar
  /// widget; last writer wins. Releasing it here can clear a lock that widget
  /// set, which it re-asserts on the next app resume.
  void _syncWakeLock() {
    final wanted = widget.isActive && _isResumed;
    if (wanted == _wakeLockHeld) return;
    _wakeLockHeld = wanted;
    unawaited(ScreenAwakeService.setEnabled(wanted));
  }

  bool get _isResumed {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  void _startListening() {
    if (_subscription != null) return;
    final lat = _latitude;
    final lng = _longitude;
    if (lat == null || lng == null) return;
    _subscription = _compass
        .headingStream(latitude: lat, longitude: lng)
        .listen((reading) {
          if (!mounted) return;
          setState(() => _reading = reading);
          _reportAlignment(reading);
        });
  }

  void _stopListening() {
    _subscription?.cancel();
    _subscription = null;
    _wasAligned = false;
  }

  void _reportAlignment(CompassReading reading) {
    final bearing = _qiblaBearing;
    if (bearing == null) return;
    final aligned = isFacingQibla(
      qiblaBearing: bearing,
      heading: reading.heading,
    );
    if (aligned && !_wasAligned) {
      unawaited(HapticFeedback.mediumImpact());
    }
    _wasAligned = aligned;
  }

  /// Picks up a location the user changed elsewhere — the Home header's GPS
  /// refresh is the only thing that rewrites `PrayerLocation`, and the tab stays
  /// alive in the Offstage stack, so without this the bearing stayed frozen at
  /// whatever it was when the tab was first opened until the app was killed.
  ///
  /// Deliberately reads the saved location rather than taking its own GPS fix,
  /// so the Qibla never disagrees with the prayer times shown elsewhere. Also
  /// deliberately avoids the loading state: re-entering the tab must not flash
  /// a spinner over a bearing that is almost always unchanged.
  Future<void> _refreshLocationIfMoved() async {
    if (_locationState != _LocationState.ready) return;
    final saved = await _settings.getPrayerLocation();
    if (!mounted || saved == null) return;
    if (saved.latitude == _latitude && saved.longitude == _longitude) return;

    // Coordinates feed the native declination correction at subscription time,
    // so the stream has to be torn down and reopened, not just re-read.
    _stopListening();
    setState(() {
      _latitude = saved.latitude;
      _longitude = saved.longitude;
      _placeName = shortPlaceName(saved.locationName);
      _qiblaBearing = Qibla.qibla(Coordinates(saved.latitude, saved.longitude));
    });
    _syncSubscription();
  }

  Future<void> _resolveLocation() async {
    if (mounted) {
      setState(() => _locationState = _LocationState.loading);
    }

    double? lat;
    double? lng;
    String? name;

    // The saved location is the fast path: it works offline and needs no GPS fix.
    final saved = await _settings.getPrayerLocation();
    if (saved != null) {
      lat = saved.latitude;
      lng = saved.longitude;
      name = saved.locationName;
    } else {
      try {
        final position = await _location.getCurrentPosition();
        lat = position.latitude;
        lng = position.longitude;
        name = await _location.getPlaceName(
          position.latitude,
          position.longitude,
        );
      } catch (_) {
        lat = null;
        lng = null;
      }
    }

    if (!mounted) return;

    if (lat == null || lng == null) {
      setState(() {
        _locationState = _LocationState.unavailable;
        _qiblaBearing = null;
      });
      _stopListening();
      return;
    }

    final supported = await _compass.isSupported();
    if (!mounted) return;

    setState(() {
      _latitude = lat;
      _longitude = lng;
      _placeName = shortPlaceName(name);
      _qiblaBearing = Qibla.qibla(Coordinates(lat!, lng!));
      _compassSupported = supported;
      _locationState = _LocationState.ready;
    });
    _syncSubscription();
  }

  Future<void> _openLocationSettings() async {
    await _location.openLocationSettings();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        title: Text(strings.qibla_title),
        backgroundColor: AppColors.cardBackground,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      body: SafeArea(child: _buildBody(context, strings)),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations strings) {
    switch (_locationState) {
      case _LocationState.loading:
        return const Center(child: CircularProgressIndicator());
      case _LocationState.unavailable:
        return _buildLocationMissing(context, strings);
      case _LocationState.ready:
        return _buildCompass(context, strings);
    }
  }

  Widget _buildLocationMissing(BuildContext context, AppLocalizations strings) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.location_off,
              size: 48,
              color: AppColors.warningAccent,
            ),
            const SizedBox(height: 16),
            Text(
              strings.qibla_locationMissingTitle,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              strings.qibla_locationMissingBody,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.center,
              children: [
                FilledButton(
                  onPressed: _openLocationSettings,
                  child: Text(strings.qibla_enableLocation),
                ),
                OutlinedButton(
                  onPressed: () => unawaited(_resolveLocation()),
                  child: Text(strings.qibla_retry),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompass(BuildContext context, AppLocalizations strings) {
    final locale = Localizations.localeOf(context);
    final bearing = _qiblaBearing ?? 0;
    final heading = _compassSupported == true ? _reading?.heading : null;
    final needsCalibration =
        _compassSupported == true && (_reading?.needsCalibration ?? false);
    final needsLevelling =
        _compassSupported == true && (_reading?.needsLevelling ?? false);

    final bearingText = LocaleDigits.localize(
      strings.qibla_bearingFromNorth(bearing.round().toString()),
      locale,
    );

    final aligned = isFacingQibla(qiblaBearing: bearing, heading: heading);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Fill the width the screen actually has instead of a fixed square,
        // which left the old dial marooned in dead space.
        final dialSize = math.min(constraints.maxWidth - 40, 340.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          // Centres the dial in the viewport when it fits, and falls back to
          // scrolling once the calibration or no-compass card is present.
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Reference detail, not the thing being acted on: the turn
                // instruction below the dial carries the visual weight instead.
                Text(
                  bearingText,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (_placeName != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    _placeName!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Semantics(
                  label: _dialSemanticLabel(strings, locale, bearing, heading),
                  liveRegion: true,
                  excludeSemantics: true,
                  child: QiblaDial(
                    qiblaBearing: bearing,
                    heading: heading,
                    size: dialSize,
                    labels: DialLabels(
                      north: strings.qibla_northLabel,
                      east: strings.qibla_eastLabel,
                      south: strings.qibla_southLabel,
                      west: strings.qibla_westLabel,
                      degreeText: (degrees) =>
                          LocaleDigits.localize(degrees.toString(), locale),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (_compassSupported == true)
                  _TurnInstruction(
                    aligned: aligned,
                    text: _turnInstruction(strings, locale, bearing, heading),
                  ),
                // Levelling comes first: a tilted phone makes the heading itself
                // untrustworthy, so it outranks a calibration nudge.
                if (needsLevelling) ...[
                  const SizedBox(height: 16),
                  _NoticeCard(
                    icon: Icons.screen_rotation_alt,
                    title: strings.qibla_holdFlatTitle,
                    body: strings.qibla_holdFlatBody,
                    accent: AppColors.warningAccent,
                    background: AppColors.warningSoft,
                    border: AppColors.warningBorder,
                  ),
                ],
                if (needsCalibration) ...[
                  const SizedBox(height: 16),
                  _NoticeCard(
                    icon: Icons.threesixty,
                    title: strings.qibla_calibrateTitle,
                    body: strings.qibla_calibrateBody,
                    accent: AppColors.warningAccent,
                    background: AppColors.warningSoft,
                    border: AppColors.warningBorder,
                  ),
                ],
                if (_compassSupported == false) ...[
                  const SizedBox(height: 16),
                  _NoticeCard(
                    icon: Icons.explore_off,
                    title: strings.qibla_noCompassTitle,
                    body: strings.qibla_noCompassBody,
                    accent: AppColors.textSecondary,
                    background: AppColors.sectionTint,
                    border: AppColors.borderLight,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Spoken description of the dial, which is otherwise an opaque CustomPaint.
  /// Announces the live turn instruction so a screen-reader user gets the same
  /// guidance sighted users read off the needle.
  String _dialSemanticLabel(
    AppLocalizations strings,
    Locale locale,
    double bearing,
    double? heading,
  ) {
    final bearingText = LocaleDigits.localize(
      strings.qibla_bearingFromNorth(bearing.round().toString()),
      locale,
    );
    final instruction = _turnInstruction(strings, locale, bearing, heading);
    return instruction.isEmpty ? bearingText : '$bearingText. $instruction';
  }

  String _turnInstruction(
    AppLocalizations strings,
    Locale locale,
    double bearing,
    double? heading,
  ) {
    if (heading == null) return '';
    if (isFacingQibla(qiblaBearing: bearing, heading: heading)) {
      return strings.qibla_facingQibla;
    }
    final offset = qiblaNeedleAngle(qiblaBearing: bearing, heading: heading);
    final degrees = LocaleDigits.localize(
      offset.abs().round().toString(),
      locale,
    );
    return offset > 0
        ? strings.qibla_turnRight(degrees)
        : strings.qibla_turnLeft(degrees);
  }
}

/// Turn-by-turn line under the dial. Goes green and gains a check the moment
/// the device is within tolerance, which is the only unambiguous confirmation
/// a user gets that they are actually facing the Kaaba.
class _TurnInstruction extends StatelessWidget {
  const _TurnInstruction({required this.aligned, required this.text});

  final bool aligned;
  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
      decoration: BoxDecoration(
        color: aligned ? AppColors.activeFill : AppColors.sectionTint,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(
          color: aligned ? AppColors.activeAccent : AppColors.borderLight,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (aligned) ...[
            const Icon(
              Icons.check_circle,
              size: 24,
              color: AppColors.activeAccent,
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: aligned ? FontWeight.w700 : FontWeight.w600,
                color: aligned
                    ? AppColors.activeAccent
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.accent,
    required this.background,
    required this.border,
  });

  final IconData icon;
  final String title;
  final String body;
  final Color accent;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.row),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
