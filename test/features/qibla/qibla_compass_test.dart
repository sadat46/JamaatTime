import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/features/qibla/platform/qibla_compass_channel.dart';
import 'package:jamaat_time/features/qibla/qibla_math.dart';

void main() {
  group('Qibla bearing', () {
    test('Dhaka points west-north-west toward Makkah', () {
      final bearing = Qibla.qibla(Coordinates(23.8103, 90.4125));
      expect(bearing, closeTo(278, 1));
    });

    test('Chittagong bearing stays within a degree of Dhaka', () {
      final dhaka = Qibla.qibla(Coordinates(23.8103, 90.4125));
      final chittagong = Qibla.qibla(Coordinates(22.3569, 91.7832));
      expect((dhaka - chittagong).abs(), lessThan(2));
    });

    test('a point due north of Makkah points due south', () {
      // Same meridian, so the great circle runs straight down it. Unlike an
      // east/west pair, this one is exact — a due-east point reads ~273.7, not
      // 270, because the great circle bows poleward.
      final bearing = Qibla.qibla(Coordinates(40.0, 39.8261818));
      expect(bearing, closeTo(180, 0.01));
    });

    test('a point due south of Makkah points due north', () {
      final bearing = Qibla.qibla(Coordinates(-10.0, 39.8261818));
      expect(bearing, anyOf(closeTo(0, 0.01), closeTo(360, 0.01)));
    });
  });

  group('qiblaNeedleAngle', () {
    test('returns the shortest signed rotation across the 359/0 wrap', () {
      expect(
        qiblaNeedleAngle(qiblaBearing: 10, heading: 350),
        closeTo(20, 0.0001),
      );
      expect(
        qiblaNeedleAngle(qiblaBearing: 350, heading: 10),
        closeTo(-20, 0.0001),
      );
    });

    test('is zero when the device already faces the qibla', () {
      expect(qiblaNeedleAngle(qiblaBearing: 278, heading: 278), 0);
    });

    test('falls back to the raw bearing when there is no heading', () {
      expect(qiblaNeedleAngle(qiblaBearing: 278), closeTo(-82, 0.0001));
    });

    test('never exceeds a half turn in either direction', () {
      for (var bearing = 0; bearing < 360; bearing += 7) {
        for (var heading = 0; heading < 360; heading += 11) {
          final angle = qiblaNeedleAngle(
            qiblaBearing: bearing.toDouble(),
            heading: heading.toDouble(),
          );
          expect(angle, inInclusiveRange(-180, 180));
        }
      }
    });
  });

  group('isFacingQibla', () {
    test('is true within tolerance on both sides of the bearing', () {
      expect(isFacingQibla(qiblaBearing: 277, heading: 277), isTrue);
      expect(isFacingQibla(qiblaBearing: 277, heading: 273), isTrue);
      expect(isFacingQibla(qiblaBearing: 277, heading: 281), isTrue);
    });

    test('is false once past tolerance', () {
      expect(isFacingQibla(qiblaBearing: 277, heading: 265), isFalse);
      expect(isFacingQibla(qiblaBearing: 277, heading: 290), isFalse);
    });

    test('holds across the 359/0 wrap', () {
      expect(isFacingQibla(qiblaBearing: 1, heading: 359), isTrue);
      expect(isFacingQibla(qiblaBearing: 359, heading: 2), isTrue);
    });

    test('is false without a heading, since a locked dial cannot claim it', () {
      expect(isFacingQibla(qiblaBearing: 277), isFalse);
    });
  });

  group('shortPlaceName', () {
    test('drops the leading plus code and keeps the recognisable parts', () {
      expect(
        shortPlaceName('W768+378, Savar, Dhaka District, Dhaka Division, Bangladesh'),
        'Savar, Dhaka District',
      );
    });

    test('leaves an already-short name alone', () {
      expect(shortPlaceName('Savar, Dhaka'), 'Savar, Dhaka');
    });

    test('handles a name that is only a plus code', () {
      expect(shortPlaceName('W768+378'), isNull);
    });

    test('passes through null', () {
      expect(shortPlaceName(null), isNull);
    });
  });

  group('normalizeDegrees', () {
    test('wraps negatives and overflows into 0..360', () {
      expect(normalizeDegrees(-10), closeTo(350, 0.0001));
      expect(normalizeDegrees(370), closeTo(10, 0.0001));
      expect(normalizeDegrees(0), 0);
    });
  });

  group('CompassReading', () {
    test('parses a well-formed platform event', () {
      final reading = CompassReading.fromMap(<Object?, Object?>{
        'heading': 123.5,
        'accuracy': CompassAccuracy.high,
      });
      expect(reading.heading, 123.5);
      expect(reading.accuracy, CompassAccuracy.high);
      expect(reading.needsCalibration, isFalse);
    });

    test('accepts an integer heading from the platform', () {
      final reading = CompassReading.fromMap(<Object?, Object?>{
        'heading': 90,
        'accuracy': 2,
      });
      expect(reading.heading, 90.0);
    });

    test('degrades to a null heading on a malformed event', () {
      final reading = CompassReading.fromMap(<Object?, Object?>{
        'heading': 'not-a-number',
      });
      expect(reading.heading, isNull);
      expect(reading.accuracy, CompassAccuracy.unreliable);
    });

    test('parses tilt and flags a phone held too far from level', () {
      final flat = CompassReading.fromMap(<Object?, Object?>{
        'heading': 277,
        'accuracy': 3,
        'tilt': 5,
      });
      expect(flat.tilt, 5);
      expect(flat.needsLevelling, isFalse);

      final upright = CompassReading.fromMap(<Object?, Object?>{
        'heading': 277,
        'accuracy': 3,
        'tilt': 85,
      });
      expect(upright.needsLevelling, isTrue);
    });

    test('defaults tilt to level when the platform omits it', () {
      final reading = CompassReading.fromMap(<Object?, Object?>{
        'heading': 277,
        'accuracy': 3,
      });
      expect(reading.tilt, 0);
      expect(reading.needsLevelling, isFalse);
    });

    test('flags low and unreliable accuracy for calibration', () {
      expect(
        const CompassReading(
          heading: 10,
          accuracy: CompassAccuracy.low,
        ).needsCalibration,
        isTrue,
      );
      expect(
        const CompassReading(
          heading: 10,
          accuracy: CompassAccuracy.unreliable,
        ).needsCalibration,
        isTrue,
      );
      expect(
        const CompassReading(
          heading: 10,
          accuracy: CompassAccuracy.medium,
        ).needsCalibration,
        isFalse,
      );
    });
  });
}
