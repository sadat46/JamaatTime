import 'package:flutter/material.dart';

/// Draws a Kaaba as a small isometric cube with the kiswah band across it.
///
/// The three shaded faces matter: a flat square with a stripe reads as two
/// stacked bars at nav-bar size, whereas the cube silhouette stays legible.
/// [body] and [band] are supplied by the caller because the nav bar needs a
/// monochrome glyph that tints with selection state, while the dial wants the
/// real black-and-gold.
void paintKaaba({
  required Canvas canvas,
  required Offset center,
  required double size,
  required Color body,
  required Color band,
}) {
  final depth = size * 0.22;
  final left = center.dx - size / 2;
  final top = center.dy - size / 2;

  // Front face occupies the lower-left; depth is added up and to the right.
  final frontLeft = left;
  final frontTop = top + depth;
  final frontWidth = size - depth;
  final frontHeight = size - depth;
  final frontRect = Rect.fromLTWH(
    frontLeft,
    frontTop,
    frontWidth,
    frontHeight,
  );

  final topFace = Path()
    ..moveTo(frontLeft, frontTop)
    ..lineTo(frontLeft + depth, top)
    ..lineTo(left + size, top)
    ..lineTo(frontLeft + frontWidth, frontTop)
    ..close();

  final sideFace = Path()
    ..moveTo(frontLeft + frontWidth, frontTop)
    ..lineTo(left + size, top)
    ..lineTo(left + size, top + frontHeight)
    ..lineTo(frontLeft + frontWidth, frontTop + frontHeight)
    ..close();

  // Lighter top, mid side, full-strength front — enough separation to read as
  // a solid even when the whole glyph is a single flat colour.
  canvas.drawPath(
    topFace,
    Paint()..color = Color.alphaBlend(Colors.white.withValues(alpha: 0.45), body),
  );
  canvas.drawPath(
    sideFace,
    Paint()..color = Color.alphaBlend(Colors.white.withValues(alpha: 0.22), body),
  );
  canvas.drawRect(frontRect, Paint()..color = body);

  // Kiswah band: kept thin, or it splits the front face into two bars.
  final bandHeight = frontHeight * 0.13;
  final bandTop = frontTop + frontHeight * 0.3;
  canvas.drawRect(
    Rect.fromLTWH(frontLeft, bandTop, frontWidth, bandHeight),
    Paint()..color = band,
  );
}

/// Kaaba icon for the bottom navigation bar.
///
/// Monochrome so it carries the same visual weight as the filled Material
/// glyphs beside it.
class KaabaIcon extends StatelessWidget {
  const KaabaIcon({super.key, required this.color, this.size = 24});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _KaabaIconPainter(color: color)),
    );
  }
}

class _KaabaIconPainter extends CustomPainter {
  _KaabaIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    paintKaaba(
      canvas: canvas,
      center: Offset(size.width / 2, size.height / 2),
      size: size.width * 0.92,
      body: color,
      band: Color.alphaBlend(Colors.white.withValues(alpha: 0.7), color),
    );
  }

  @override
  bool shouldRepaint(covariant _KaabaIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
