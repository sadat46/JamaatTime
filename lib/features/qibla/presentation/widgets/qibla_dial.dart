import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/app_theme_tokens.dart';
import '../../qibla_math.dart';
import 'kaaba_glyph.dart';

/// Cardinal and degree labels for the rose, supplied already localized.
class DialLabels {
  const DialLabels({
    required this.north,
    required this.east,
    required this.south,
    required this.west,
    required this.degreeText,
  });

  final String north;
  final String east;
  final String south;
  final String west;

  /// Localizes a degree number (Bangla numerals in bn).
  final String Function(int degrees) degreeText;
}

/// Rotating compass rose with a Kaaba marker.
///
/// Everything is painted from [heading] rather than by rotating the widget, so
/// the ticks and rim turn with the device while the letters and numbers stay
/// upright and readable — rotating the whole canvas leaves them lying on their
/// side. A null [heading] means no compass: the rose locks with north up, which
/// still shows the bearing to align by hand.
class QiblaDial extends StatelessWidget {
  const QiblaDial({
    super.key,
    required this.qiblaBearing,
    required this.labels,
    this.heading,
    this.size = 300,
  });

  final double qiblaBearing;
  final double? heading;
  final DialLabels labels;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RosePainter(
          qiblaBearing: qiblaBearing,
          heading: heading,
          labels: labels,
          aligned: isFacingQibla(qiblaBearing: qiblaBearing, heading: heading),
        ),
      ),
    );
  }
}

class _RosePainter extends CustomPainter {
  _RosePainter({
    required this.qiblaBearing,
    required this.heading,
    required this.labels,
    required this.aligned,
  });

  final double qiblaBearing;
  final double? heading;
  final DialLabels labels;
  final bool aligned;

  /// Radius of the Kaaba badge. Sized to stay identifiable at arm's length
  /// rather than only when the phone is held close.
  static const double _badgeRadius = 27;

  /// Screen angle for a compass bearing, in painter coordinates where -90 is up.
  double _screenAngle(double bearing) =>
      degreesToRadians(bearing - (heading ?? 0) - 90);

  Offset _pointAt(Offset center, double bearing, double distance) {
    final radians = _screenAngle(bearing);
    return center + Offset(math.cos(radians), math.sin(radians)) * distance;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // Leaves room outside the rim for the device pointer.
    final radius = size.width / 2 - 22;

    _paintFace(canvas, center, radius);
    _paintTicks(canvas, center, radius);
    _paintDegreeNumbers(canvas, center, radius);
    _paintCardinals(canvas, center, radius);
    _paintQiblaArrow(canvas, center, radius);
    _paintDevicePointer(canvas, center, radius);
    // Painted last so the marker the user aims at is never overdrawn.
    _paintKaabaMarker(canvas, center, radius);
  }

  void _paintFace(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = aligned ? AppColors.activeFill : AppColors.cardBackground,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = aligned ? AppColors.activeAccent : AppColors.borderLight
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligned ? 3 : 1.5,
    );
  }

  void _paintTicks(Canvas canvas, Offset center, double radius) {
    for (var degrees = 0; degrees < 360; degrees += 5) {
      final isCardinal = degrees % 90 == 0;
      final isMajor = degrees % 30 == 0;
      final length = isCardinal
          ? 14.0
          : isMajor
          ? 10.0
          : 5.0;
      final paint = Paint()
        ..color = isMajor ? AppColors.textMuted : AppColors.borderLight
        ..strokeWidth = isCardinal ? 2.5 : (isMajor ? 1.8 : 1)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        _pointAt(center, degrees.toDouble(), radius - length),
        _pointAt(center, degrees.toDouble(), radius - 1),
        paint,
      );
    }
  }

  void _paintDegreeNumbers(Canvas canvas, Offset center, double radius) {
    for (var degrees = 0; degrees < 360; degrees += 30) {
      if (degrees % 90 == 0) continue; // cardinals occupy these slots
      _paintUprightText(
        canvas: canvas,
        text: labels.degreeText(degrees),
        position: _pointAt(center, degrees.toDouble(), radius - 27),
        color: AppColors.textMuted,
        fontSize: 11,
        weight: FontWeight.w500,
      );
    }
  }

  void _paintCardinals(Canvas canvas, Offset center, double radius) {
    final cardinals = <double, String>{
      0: labels.north,
      90: labels.east,
      180: labels.south,
      270: labels.west,
    };
    cardinals.forEach((bearing, text) {
      final isNorth = bearing == 0;
      _paintUprightText(
        canvas: canvas,
        text: text,
        position: _pointAt(center, bearing, radius - 29),
        color: isNorth ? AppColors.warningAccent : AppColors.textSecondary,
        fontSize: isNorth ? 17 : 15,
        weight: FontWeight.w700,
      );
    });
  }

  void _paintQiblaArrow(Canvas canvas, Offset center, double radius) {
    final color = aligned ? AppColors.activeAccent : AppColors.primaryGreen;
    final tipDistance = radius - _badgeRadius * 2 - 4;
    final tip = _pointAt(center, qiblaBearing, tipDistance);

    canvas.drawLine(
      center,
      _pointAt(center, qiblaBearing, tipDistance - 14),
      Paint()
        ..color = color
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );

    // Arrowhead built from the two base corners either side of the shaft.
    const headHalfWidth = 12.0;
    final baseDistance = tipDistance - 21;
    final perpendicular = degreesToRadians(qiblaBearing - (heading ?? 0));
    final side = Offset(math.cos(perpendicular), math.sin(perpendicular));
    final baseCenter = _pointAt(center, qiblaBearing, baseDistance);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(
          baseCenter.dx + side.dx * headHalfWidth,
          baseCenter.dy + side.dy * headHalfWidth,
        )
        ..lineTo(
          baseCenter.dx - side.dx * headHalfWidth,
          baseCenter.dy - side.dy * headHalfWidth,
        )
        ..close(),
      Paint()..color = color,
    );

    canvas.drawCircle(center, 7, Paint()..color = color);
    canvas.drawCircle(center, 3, Paint()..color = AppColors.cardBackground);
  }

  /// Kaaba badge, seated just inside the rim.
  ///
  /// The face stays light and the glyph keeps its real black-and-gold in both
  /// states: when everything else turns green on alignment, a green badge sank
  /// into the green rim exactly when it mattered most.
  void _paintKaabaMarker(Canvas canvas, Offset center, double radius) {
    final position = _pointAt(center, qiblaBearing, radius - _badgeRadius + 5);

    canvas.drawCircle(
      position,
      _badgeRadius,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(
      position,
      _badgeRadius,
      Paint()..color = AppColors.cardBackground,
    );
    canvas.drawCircle(
      position,
      _badgeRadius,
      Paint()
        ..color = aligned ? AppColors.activeAccent : AppColors.primaryGreen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    paintKaaba(
      canvas: canvas,
      center: position,
      size: _badgeRadius * 1.2,
      body: const Color(0xFF15130F),
      band: const Color(0xFFD4AF37),
    );
  }

  /// Fixed marker at 12 o'clock showing where the phone itself points.
  void _paintDevicePointer(Canvas canvas, Offset center, double radius) {
    final tipY = center.dy - radius - 3;
    canvas.drawPath(
      Path()
        ..moveTo(center.dx, tipY + 13)
        ..lineTo(center.dx - 8, tipY - 1)
        ..lineTo(center.dx + 8, tipY - 1)
        ..close(),
      Paint()..color = aligned ? AppColors.activeAccent : AppColors.textMuted,
    );
  }

  void _paintUprightText({
    required Canvas canvas,
    required String text,
    required Offset position,
    required Color color,
    required double fontSize,
    required FontWeight weight,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: fontSize, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    painter.paint(
      canvas,
      position - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _RosePainter oldDelegate) {
    return oldDelegate.qiblaBearing != qiblaBearing ||
        oldDelegate.heading != heading ||
        oldDelegate.aligned != aligned;
  }
}
