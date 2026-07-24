import 'dart:math' as math;

/// Shortest signed rotation from [heading] to [qiblaBearing], in degrees.
///
/// Kept free of widget state so the 359 -> 0 wrap stays unit-testable: a bearing
/// of 10 with a heading of 350 must read as +20, never -340. A null [heading]
/// means "no compass", so the angle collapses to the raw bearing from north.
double qiblaNeedleAngle({required double qiblaBearing, double? heading}) {
  final relative = qiblaBearing - (heading ?? 0);
  return signedDelta(relative);
}

/// Normalizes any angle to the -180..180 range.
double signedDelta(double degrees) {
  final wrapped = ((degrees % 360) + 360) % 360;
  return wrapped > 180 ? wrapped - 360 : wrapped;
}

/// Normalizes any angle to the 0..360 range.
double normalizeDegrees(double degrees) => ((degrees % 360) + 360) % 360;

double degreesToRadians(double degrees) => degrees * math.pi / 180;
