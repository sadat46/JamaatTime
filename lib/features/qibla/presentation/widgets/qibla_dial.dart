import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/app_theme_tokens.dart';
import '../../qibla_math.dart';

/// Compass rose with a Kaaba marker.
///
/// The rose counter-rotates by the device [heading], so north always points at
/// real north and the Kaaba marker lands in the direction the user must face.
/// A null [heading] means the device has no compass: the rose stays locked with
/// north up, which still tells the user the bearing to align by hand.
class QiblaDial extends StatelessWidget {
  const QiblaDial({
    super.key,
    required this.qiblaBearing,
    required this.northLabel,
    required this.kaabaLabel,
    this.heading,
    this.size = 260,
  });

  final double qiblaBearing;
  final double? heading;
  final String northLabel;
  final String kaabaLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    final rotation = degreesToRadians(-(heading ?? 0));
    final aligned =
        heading != null &&
        qiblaNeedleAngle(qiblaBearing: qiblaBearing, heading: heading).abs() <= 5;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Only the rose turns; the fixed pointer below stays with the device.
          AnimatedRotation(
            turns: rotation / (2 * math.pi),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: CustomPaint(
              size: Size(size, size),
              painter: _DialPainter(
                qiblaBearing: qiblaBearing,
                northLabel: northLabel,
                kaabaLabel: kaabaLabel,
                aligned: aligned,
              ),
            ),
          ),
          // Fixed reference pointer at 12 o'clock: the way the phone is facing.
          Positioned(
            top: 0,
            child: Icon(
              Icons.arrow_drop_down,
              size: 34,
              color: aligned ? AppColors.activeAccent : AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.qiblaBearing,
    required this.northLabel,
    required this.kaabaLabel,
    required this.aligned,
  });

  final double qiblaBearing;
  final String northLabel;
  final String kaabaLabel;
  final bool aligned;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 18;

    final face = Paint()
      ..color = AppColors.cardBackground
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, face);

    final rim = Paint()
      ..color = aligned ? AppColors.activeAccent : AppColors.borderLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = aligned ? 3 : 2;
    canvas.drawCircle(center, radius, rim);

    _paintTicks(canvas, center, radius);
    _paintNorth(canvas, center, radius);
    _paintQiblaRay(canvas, center, radius);
    _paintKaabaMarker(canvas, center, radius);
  }

  void _paintTicks(Canvas canvas, Offset center, double radius) {
    final tick = Paint()
      ..color = AppColors.borderLight
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var degrees = 0; degrees < 360; degrees += 15) {
      final major = degrees % 90 == 0;
      final radians = degreesToRadians(degrees.toDouble() - 90);
      final outer = center + Offset(math.cos(radians), math.sin(radians)) * radius;
      final inner =
          center +
          Offset(math.cos(radians), math.sin(radians)) * (radius - (major ? 14 : 7));
      canvas.drawLine(inner, outer, tick);
    }
  }

  void _paintNorth(Canvas canvas, Offset center, double radius) {
    _paintLabel(
      canvas: canvas,
      text: northLabel,
      position: center + Offset(0, -(radius - 30)),
      color: AppColors.textSecondary,
      fontSize: 15,
      weight: FontWeight.w700,
    );
  }

  void _paintQiblaRay(Canvas canvas, Offset center, double radius) {
    final radians = degreesToRadians(qiblaBearing - 90);
    final direction = Offset(math.cos(radians), math.sin(radians));
    final needle = Paint()
      ..color = aligned ? AppColors.activeAccent : AppColors.primaryGreen
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, center + direction * (radius - 26), needle);

    final hub = Paint()..color = AppColors.primaryGreen;
    canvas.drawCircle(center, 6, hub);
  }

  void _paintKaabaMarker(Canvas canvas, Offset center, double radius) {
    final radians = degreesToRadians(qiblaBearing - 90);
    final position =
        center + Offset(math.cos(radians), math.sin(radians)) * (radius + 2);

    final badge = Paint()
      ..color = aligned ? AppColors.activeAccent : AppColors.primaryGreen;
    canvas.drawCircle(position, 13, badge);

    _paintLabel(
      canvas: canvas,
      text: kaabaLabel,
      position: position + Offset(0, 22),
      color: AppColors.textSecondary,
      fontSize: 11,
      weight: FontWeight.w600,
    );
  }

  void _paintLabel({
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
  bool shouldRepaint(covariant _DialPainter oldDelegate) {
    return oldDelegate.qiblaBearing != qiblaBearing ||
        oldDelegate.aligned != aligned ||
        oldDelegate.northLabel != northLabel ||
        oldDelegate.kaabaLabel != kaabaLabel;
  }
}
