import 'dart:math' as math;

import 'package:flutter/material.dart';

class SplashCampusPainter extends CustomPainter {
  SplashCampusPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    const sky = Rect.fromLTWH(10, 42, 363, 201);
    canvas.drawOval(
      sky,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFDDF1F1), Color(0x00DDF1F1)],
        ).createShader(sky),
    );
    paint.shader = null;

    final phase = math.pi * progress.value;
    final breeze = math.sin(phase);
    _paintSky(canvas, paint, breeze, phase);
    canvas.drawOval(
      const Rect.fromLTWH(20, 239, 357, 16),
      paint..color = const Color(0xFFD5EAE5),
    );
    _paintCampus(canvas, paint);
    _paintTree(canvas, paint, const Offset(35, 231), 1.2);
    _paintTree(canvas, paint, const Offset(365, 240), .56);
  }

  void _paintSky(Canvas canvas, Paint paint, double breeze, double phase) {
    const sun = Offset(334, 55);
    canvas.drawCircle(
      sun,
      21 + 3 * breeze,
      paint..color = const Color(0x2BFFDA8D),
    );
    canvas.drawCircle(sun, 18, paint..color = const Color(0xFFF7D99B));

    _paintCloud(canvas, paint, Offset(45 + 10 * breeze, 44));
    _paintCloud(canvas, paint, Offset(220 - 8 * breeze, 24));
    _paintFlag(canvas, paint, math.sin(phase * 6) * breeze);

    final spark = Path()
      ..moveTo(361, 85)
      ..quadraticBezierTo(362, 91, 368, 92)
      ..quadraticBezierTo(362, 93, 361, 99)
      ..quadraticBezierTo(360, 93, 354, 92)
      ..quadraticBezierTo(360, 91, 361, 85);
    canvas.drawPath(spark, paint..color = const Color(0xFFE7C993));
  }

  void _paintCloud(Canvas canvas, Paint paint, Offset origin) {
    final cloud = Path()
      ..moveTo(1, 11)
      ..quadraticBezierTo(2, 5, 12, 5)
      ..cubicTo(15, -5, 30, -5, 34, 4)
      ..quadraticBezierTo(44, 2, 51, 11)
      ..quadraticBezierTo(29, 14, 1, 11);
    canvas.drawPath(
      cloud.shift(origin),
      paint..color = const Color(0xFFD7E9E7),
    );
  }

  void _paintFlag(Canvas canvas, Paint paint, double gust) {
    const root = Offset(163, 35);
    final lift = 5 * gust;
    final flag = Path()
      ..moveTo(root.dx, root.dy)
      ..cubicTo(172, 33, 181, 43 - lift, 192, 36 + lift)
      ..lineTo(185, 43 + lift)
      ..lineTo(192, 48 + lift)
      ..cubicTo(181, 55 - lift, 172, 45, 163, 47)
      ..close();
    canvas.drawPath(flag, paint..color = const Color(0xFFEAB76D));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(159, 33, 4, 25),
        const Radius.circular(2),
      ),
      paint..color = const Color(0xFF488680),
    );
  }

  void _paintCampus(Canvas canvas, Paint paint) {
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(44, 127, 241, 108),
      3,
      const Color(0xFFD5EAE5),
    );
    final annexRoof = Path()
      ..moveTo(33, 128)
      ..lineTo(49, 109)
      ..lineTo(269, 109)
      ..lineTo(287, 128)
      ..close();
    canvas.drawPath(annexRoof, paint..color = const Color(0xFF5A9994));
    canvas.drawRect(
      const Rect.fromLTWH(44, 128, 241, 6),
      paint..color = const Color(0xFFB1D2CB),
    );
    for (final x in [54.0, 82.0, 220.0, 248.0]) {
      for (final y in [145.0, 180.0]) {
        _paintWindow(canvas, paint, Rect.fromLTWH(x, y, 19, 24));
      }
    }

    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(113, 99, 98, 139),
      3,
      const Color(0xFFFFF7E5),
    );
    final roof = Path()
      ..moveTo(99, 98)
      ..lineTo(161, 57)
      ..lineTo(224, 98)
      ..close();
    canvas.drawPath(roof, paint..color = const Color(0xFFCB806B));
    final gable = Path()
      ..moveTo(112, 95)
      ..lineTo(161, 64)
      ..lineTo(211, 95)
      ..close();
    canvas.drawPath(gable, paint..color = const Color(0xFFEBA58B));
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(105, 98, 114, 6),
      2,
      const Color(0xFF4D8682),
    );
    _paintClock(canvas, paint);

    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(131, 145, 62, 7),
      2,
      const Color(0xFFE8D7B7),
    );
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(132, 156, 7, 67),
      2,
      const Color(0xFFF4E7CD),
    );
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(185, 156, 7, 67),
      2,
      const Color(0xFFF4E7CD),
    );
    final doorway = Path()
      ..moveTo(146, 227)
      ..lineTo(146, 184)
      ..arcToPoint(const Offset(178, 184), radius: const Radius.circular(16))
      ..lineTo(178, 227)
      ..close();
    canvas.drawPath(doorway, paint..color = const Color(0xFF3C7771));
    canvas.drawRect(
      const Rect.fromLTWH(161, 170, 2, 57),
      paint..color = const Color(0xFF83B0A5),
    );
    for (final x in [158.0, 167.0]) {
      canvas.drawCircle(
        Offset(x, 208),
        1.3,
        paint..color = const Color(0xFFF0D39F),
      );
    }
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(132, 224, 61, 7),
      2,
      const Color(0xFF8BB3A3),
    );
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(126, 231, 73, 7),
      2,
      const Color(0xFF739D8E),
    );
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(120, 238, 85, 6),
      2,
      const Color(0xFF557E72),
    );
  }

  void _paintClock(Canvas canvas, Paint paint) {
    const center = Offset(162, 122);
    canvas.drawCircle(center, 15, paint..color = const Color(0xFF82AEAA));
    canvas.drawCircle(center, 11.7, paint..color = const Color(0xFFFFFDF5));
    canvas.drawPath(
      Path()
        ..moveTo(162, 115)
        ..lineTo(162, 122)
        ..lineTo(167, 125),
      paint
        ..color = const Color(0xFF50837E)
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    paint.style = PaintingStyle.fill;
  }

  void _paintWindow(Canvas canvas, Paint paint, Rect window) {
    _rounded(canvas, paint, window, 3, const Color(0xFF579D94));
    canvas.drawRect(
      Rect.fromCenter(
        center: window.center,
        width: 1.4,
        height: window.height - 3,
      ),
      paint..color = const Color(0xFFCDE5DA),
    );
  }

  void _paintTree(Canvas canvas, Paint paint, Offset foot, double scale) {
    canvas.save();
    canvas.translate(foot.dx, foot.dy);
    canvas.scale(scale);
    canvas.drawOval(
      const Rect.fromLTWH(-14, 0, 28, 6),
      paint..color = const Color(0xFF9CCFC2),
    );
    _rounded(
      canvas,
      paint,
      const Rect.fromLTWH(-2, -29, 4, 32),
      2,
      const Color(0xFF548C77),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-15, -55, 32, 43),
      paint..color = const Color(0xFF79BBA5),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-13, -53, 18, 25),
      paint..color = const Color(0xFF8DCCB5),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, -15)
        ..lineTo(0, -38)
        ..moveTo(0, -26)
        ..lineTo(-7, -33),
      paint
        ..color = const Color(0xFF569985)
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    paint.style = PaintingStyle.fill;
    canvas.restore();
  }

  void _rounded(
    Canvas canvas,
    Paint paint,
    Rect rect,
    double radius,
    Color color,
  ) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant SplashCampusPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
