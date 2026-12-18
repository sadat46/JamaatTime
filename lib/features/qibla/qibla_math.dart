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

/// How close counts as "facing the Qibla". Wide enough that hand-shake does not
/// flicker the confirmation, narrow enough to stay honest about the direction.
const double qiblaAlignmentToleranceDegrees = 5;

/// Whether the device currently points at the Kaaba. Always false without a
/// heading, since a locked dial cannot make that claim.
bool isFacingQibla({required double qiblaBearing, double? heading}) {
  if (heading == null) return false;
  return qiblaNeedleAngle(qiblaBearing: qiblaBearing, heading: heading).abs() <=
      qiblaAlignmentToleranceDegrees;
}

double degreesToRadians(double degrees) => degrees * math.pi / 180;

/// Open Location Code, e.g. the "W768+378" that reverse geocoding puts first.
final RegExp _plusCode = RegExp(r'^[A-Z0-9]{4,8}\+[A-Z0-9]{2,3}$');

/// Trims a reverse-geocoded address down to something a header can show.
///
/// `getPlaceName` joins every placemark component, which on the Qibla screen
/// rendered as "W768+378, Savar, Dhaka District, Dhaka Division, Bangladesh".
/// Drops the leading plus code and keeps the two most recognisable parts.
String? shortPlaceName(String? full) {
  if (full == null) return null;
  final parts = full
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty && !_plusCode.hasMatch(part))
      .toList();
  if (parts.isEmpty) return null;
  return parts.take(2).join(', ');
}
