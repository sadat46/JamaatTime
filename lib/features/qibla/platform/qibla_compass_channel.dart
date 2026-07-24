import 'package:flutter/services.dart';

/// Android `SensorManager` accuracy constants, mirrored so the UI can reason
/// about calibration without a platform round-trip.
class CompassAccuracy {
  const CompassAccuracy._();

  static const int unreliable = 0;
  static const int low = 1;
  static const int medium = 2;
  static const int high = 3;
}

class CompassReading {
  const CompassReading({
    required this.heading,
    required this.accuracy,
    this.tilt = 0,
  });

  factory CompassReading.fromMap(Map<Object?, Object?> map) {
    final heading = map['heading'];
    final accuracy = map['accuracy'];
    final tilt = map['tilt'];
    return CompassReading(
      heading: heading is num ? heading.toDouble() : null,
      accuracy: accuracy is num ? accuracy.toInt() : CompassAccuracy.unreliable,
      tilt: tilt is num ? tilt.toDouble() : 0,
    );
  }

  /// Beyond this the phone is too far from level for the heading to be
  /// trustworthy, because the heading is the top edge projected onto the
  /// horizontal plane and that projection shrinks as the phone stands up.
  static const double maxUsableTiltDegrees = 30;

  /// Degrees clockwise from true north, or null when the platform sent
  /// something unusable.
  final double? heading;

  final int accuracy;

  /// Angle between the screen and horizontal: 0 lying flat, 90 held upright.
  final double tilt;

  /// Whether the reading is trustworthy enough to point someone at the Kaaba.
  /// Low and unreliable both warrant the figure-8 calibration prompt.
  bool get needsCalibration => accuracy <= CompassAccuracy.low;

  /// Whether the phone is too far from level to trust the heading.
  bool get needsLevelling => tilt > maxUsableTiltDegrees;
}

class QiblaCompassChannel {
  QiblaCompassChannel({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
       _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  static const String methodChannelName = 'jamaat_time/qibla_compass';
  static const String eventChannelName = 'jamaat_time/qibla_compass/heading';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  /// False on devices with no magnetometer, and on iOS until the CoreMotion
  /// counterpart exists (`MissingPluginException`). Callers fall back to the
  /// static bearing readout rather than showing a broken dial.
  Future<bool> isSupported() async {
    try {
      final result = await _methodChannel.invokeMethod<bool>('isSupported');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Live heading in degrees from true north. [latitude]/[longitude] are used
  /// natively to resolve magnetic declination, so the stream is already in the
  /// same frame as the Qibla bearing.
  Stream<CompassReading> headingStream({
    required double latitude,
    required double longitude,
  }) {
    return _eventChannel
        .receiveBroadcastStream(<String, Object?>{
          'lat': latitude,
          'lng': longitude,
        })
        .map((event) {
          if (event is Map) {
            return CompassReading.fromMap(event.cast<Object?, Object?>());
          }
          return const CompassReading(
            heading: null,
            accuracy: CompassAccuracy.unreliable,
          );
        })
        // A sensor that dies mid-session degrades to "no heading" instead of
        // throwing into the widget tree.
        .handleError(
          (Object _) {},
          test: (error) =>
              error is PlatformException || error is MissingPluginException,
        );
  }
}
