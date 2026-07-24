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

/// Rotating compass rose with a Kaaba marker on the rim.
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
    final radius = size.width / 2 - 26;

    _paintFace(canvas, center, radius);
    _paintTicks(canvas, center, radius);
    _paintDegreeNumbers(canvas, center, radius);
    _paintCardinals(canvas, center, radius);
    _paintNorthNeedle(canvas, center, radius);
    _paintQiblaArrow(canvas, center, radius);
    _paintKaabaMarker(canvas, center, radius);
    _paintDevicePointer(canvas, center, radius);
  }

  void _paintFace(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(center, radius, Paint()..color = AppColors.cardBackground);

    if (aligned) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = AppColors.activeFill
          ..style = PaintingStyle.fill,
      );
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = aligned ? AppColors.activeAccent : AppColors.borderLight
        ..style = PaintingStyle.stroke
        ..strokeWidth = aligned ? 3 : 1.5,
    );
    canvas.drawCircle(
      center,
      radius * 0.72,
      Paint()
        ..color = AppColors.borderLight.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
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

  /// Small two-tone north needle, so the rose still reads as a compass even
  /// when the qibla arrow happens to sit near north.
  void _paintNorthNeedle(Canvas canvas, Offset center, double radius) {
    final length = radius * 0.36;
    final northTip = _pointAt(center, 0, length);
    final southTip = _pointAt(center, 180, length);
    canvas.drawLine(
      center,
      northTip,
      Paint()
        ..color = AppColors.warningAccent
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      center,
      southTip,
      Paint()
        ..color = AppColors.textMuted.withValues(alpha: 0.5)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintQiblaArrow(Canvas canvas, Offset center, double radius) {
    final color = aligned ? AppColors.activeAccent : AppColors.primaryGreen;
    final tipDistance = radius - 46;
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
    final headHalfWidth = 11.0;
    final baseDistance = tipDistance - 20;
    final perpendicular = degreesToRadians(qiblaBearing - (heading ?? 0));
    final side = Offset(math.cos(perpendicular), math.sin(perpendicular));
    final baseCenter = _pointAt(center, qiblaBearing, baseDistance);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        baseCenter.dx + side.dx * headHalfWidth,
        baseCenter.dy + side.dy * headHalfWidth,
      )
      ..lineTo(
        baseCenter.dx - side.dx * headHalfWidth,
        baseCenter.dy - side.dy * headHalfWidth,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);

    canvas.drawCircle(center, 7, Paint()..color = color);
    canvas.drawCircle(
      center,
      3,
      Paint()..color = AppColors.cardBackground,
    );
  }

  void _paintKaabaMarker(Canvas canvas, Offset center, double radius) {
    final position = _pointAt(center, qiblaBearing, radius);
    canvas.drawCircle(
      position,
      15,
      Paint()..color = aligned ? AppColors.activeAccent : AppColors.primaryGreen,
    );
    canvas.drawCircle(
      position,
      15,
      Paint()
        ..color = AppColors.cardBackground
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    paintKaaba(
      canvas: canvas,
      center: position,
      size: 16,
      body: const Color(0xFF1A1A1A),
      band: const Color(0xFFD4AF37),
    );
  }

  /// Fixed marker at 12 o'clock showing where the phone itself points.
  void _paintDevicePointer(Canvas canvas, Offset center, double radius) {
    final tip = Offset(center.dx, center.dy - radius - 4);
    final path = Path()
      ..moveTo(tip.dx, tip.dy + 12)
      ..lineTo(tip.dx - 8, tip.dy - 2)
      ..lineTo(tip.dx + 8, tip.dy - 2)
      ..close();
    canvas.drawPath(
      path,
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
