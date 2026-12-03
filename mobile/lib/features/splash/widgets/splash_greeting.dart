import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'splash_campus_painter.dart';

class SplashGreeting extends StatefulWidget {
  const SplashGreeting({
    super.key,
    required this.width,
    this.height,
    this.alignment = Alignment.center,
  });

  final double width;
  final double? height;
  final Alignment alignment;

  @override
  State<SplashGreeting> createState() => _SplashGreetingState();
}

class _SplashGreetingState extends State<SplashGreeting>
    with SingleTickerProviderStateMixin {
  late final _scene = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2100),
  );
  late final _entrance = _scene
      .drive(
        CurveTween(curve: const Interval(0, .38, curve: Curves.easeOutCubic)),
      )
      .drive(Tween(begin: .96, end: 1.0));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _scene.value = 1;
    } else if (_scene.isDismissed) {
      _scene.forward();
    }
  }

  @override
  void dispose() {
    _scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    height: widget.height,
    child: FittedBox(
      fit: BoxFit.contain,
      alignment: widget.alignment,
      child: SizedBox(
        width: 400,
        height: 276,
        child: ScaleTransition(
          scale: _entrance,
          alignment: Alignment.bottomCenter,
          child: CustomPaint(
            painter: SplashCampusPainter(_scene),
            foregroundPainter: _GraduatePainter(_scene),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    ),
  );
}

class _GraduatePainter extends CustomPainter {
  _GraduatePainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  static const _gown = Color(0xFF276F75);
  static const _cap = Color(0xFF20474C);
  static const _hair = Color(0xFF344345);
  static const _skin = Color(0xFFD79B7C);
  static const _lightSkin = Color(0xFFECB697);
  static const _stole = Color(0xFFE5BD71);

  @override
  void paint(Canvas canvas, Size size) {
    final time = progress.value;
    final lift = math.sin(math.pi * time);
    final wavePhase = const Interval(.2, .8).transform(time);
    final wave =
        math.sin(4 * math.pi * wavePhase) * math.sin(math.pi * wavePhase);
    final winkPhase = const Interval(.34, .53).transform(time);
    final wink = math.sin(math.pi * winkPhase);
    final paint = Paint();
    canvas.drawOval(
      const Rect.fromLTWH(280, 245, 69, 11),
      paint..color = const Color(0xFFD0E5DE),
    );
    canvas.save();
    canvas.translate(313, 218 - 2 * lift);
    _paintWave(canvas, paint, Curves.easeOutCubic.transform(lift), wave);
    _paintGown(canvas, paint);
    _paintFace(canvas, paint, wink);
    _paintDiploma(canvas, paint);
    canvas.restore();
  }

  void _paintGown(Canvas canvas, Paint paint) {
    _round(canvas, paint, const Rect.fromLTWH(-18, 8, 13, 24), 4, _cap);
    _round(canvas, paint, const Rect.fromLTWH(9, 8, 13, 24), 4, _cap);
    _round(canvas, paint, const Rect.fromLTWH(-26, 27, 21, 7), 3.5, _hair);
    _round(canvas, paint, const Rect.fromLTWH(9, 27, 19, 7), 3.5, _hair);
    final robe = Path()
      ..moveTo(-11, -60)
      ..quadraticBezierTo(-23, -59, -25, -45)
      ..quadraticBezierTo(-21, -27, -27, 12)
      ..quadraticBezierTo(0, 18, 28, 12)
      ..quadraticBezierTo(23, -27, 26, -45)
      ..quadraticBezierTo(22, -59, 11, -60)
      ..close();
    canvas.drawPath(robe, paint..color = _gown);
    for (final side in [-1.0, 1.0]) {
      _stroke(
        canvas,
        paint,
        Offset(side * 15, -37),
        Offset(side * 22, 10),
        1.3,
        const Color(0xFF46888A),
      );
    }
    _stroke(
      canvas,
      paint,
      const Offset(0, -22),
      const Offset(0, 15),
      1.5,
      const Color(0xFF4D9085),
    );
    final collar = Path()
      ..moveTo(-11, -58)
      ..lineTo(0, -53)
      ..lineTo(11, -58)
      ..lineTo(18, -49)
      ..lineTo(9, -24)
      ..lineTo(0, -31)
      ..lineTo(-9, -24)
      ..lineTo(-18, -49)
      ..close();
    canvas.drawPath(collar, paint..color = _stole);
  }

  void _paintWave(Canvas canvas, Paint paint, double raised, double wave) {
    const shoulder = Offset(20, -51);
    final upperArmAngle = .40 + .71 * raised;
    final elbow =
        shoulder +
        Offset(18 * math.sin(upperArmAngle), 18 * math.cos(upperArmAngle));
    final forearmAngle = .26 + 2.61 * raised + .28 * wave;
    final wrist =
        elbow +
        Offset(21 * math.sin(forearmAngle), 21 * math.cos(forearmAngle));
    _stroke(canvas, paint, shoulder, elbow, 15, _gown);
    _stroke(canvas, paint, elbow, wrist, 11, _gown);
    canvas.save();
    canvas.translate(wrist.dx, wrist.dy);
    canvas.rotate(math.pi - forearmAngle);
    canvas.scale(.77);
    _round(
      canvas,
      paint,
      const Rect.fromLTWH(-5.5, -14, 12, 17),
      5.5,
      _lightSkin,
    );
    for (final (x, top) in [(-4.0, -17.0), (0.0, -20.0), (4.0, -18.0)]) {
      _stroke(canvas, paint, Offset(x, top), Offset(x, -9), 3.1, _lightSkin);
    }
    _stroke(
      canvas,
      paint,
      const Offset(-7, -7),
      const Offset(-3, -4),
      3,
      _lightSkin,
    );
    canvas.restore();
  }

  void _paintFace(Canvas canvas, Paint paint, double wink) {
    _round(canvas, paint, const Rect.fromLTWH(-6, -68, 12, 14), 4, _skin);
    for (final x in [-14.0, 14.0]) {
      canvas.drawCircle(Offset(x, -79), 3.2, paint..color = _skin);
    }
    final face = Path()
      ..moveTo(-15.5, -95)
      ..quadraticBezierTo(0, -101, 15.5, -95)
      ..quadraticBezierTo(17, -78, 9, -69)
      ..quadraticBezierTo(0, -59, -9, -69)
      ..quadraticBezierTo(-17, -78, -15.5, -95)
      ..close();
    canvas.drawPath(face, paint..color = _lightSkin);
    final fringe = Path()
      ..moveTo(-17, -97)
      ..quadraticBezierTo(0, -103, 17, -97)
      ..lineTo(15, -79)
      ..lineTo(12, -82)
      ..lineTo(12, -92)
      ..quadraticBezierTo(0, -84, -12, -92)
      ..lineTo(-12, -82)
      ..lineTo(-15, -79)
      ..close();
    canvas.drawPath(fringe, paint..color = _hair);
    for (final x in [-6.8, 6.8]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x * 1.48, -76), width: 4, height: 2.6),
        paint..color = const Color(0xFFEAA484),
      );
    }
    final eyes = Path();
    for (final (x, closing) in [(-6.8, 0.0), (6.8, wink)]) {
      final halfWidth = 1.7 + .5 * closing;
      eyes
        ..moveTo(x - halfWidth, -80)
        ..quadraticBezierTo(x, -82.4 + 3.5 * closing, x + halfWidth, -80)
        ..quadraticBezierTo(x, -77.6 + 1.3 * closing, x - halfWidth, -80)
        ..close();
    }
    canvas.drawPath(eyes, paint..color = const Color(0xFF754737));
    final smile = Path()
      ..moveTo(-3, -73)
      ..quadraticBezierTo(0, -69.5, 3, -73);
    canvas.drawPath(
      smile,
      paint
        ..color = const Color(0xFF985A49)
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    paint.style = PaintingStyle.fill;
    final capBand = Path()
      ..moveTo(-19, -104)
      ..lineTo(20, -104)
      ..lineTo(18, -96)
      ..quadraticBezierTo(0, -88, -17, -96)
      ..close();
    canvas.drawPath(capBand, paint..color = const Color(0xFF30585F));
    final mortarboard = Path()
      ..moveTo(-36, -110)
      ..lineTo(-3, -125)
      ..lineTo(38, -110)
      ..lineTo(4, -96)
      ..close();
    canvas.drawPath(mortarboard, paint..color = _cap);
    _stroke(
      canvas,
      paint,
      const Offset(0, -109),
      const Offset(32, -106),
      1.5,
      _stole,
    );
    _stroke(
      canvas,
      paint,
      const Offset(32, -106),
      const Offset(32, -75),
      1.5,
      _stole,
    );
    _round(canvas, paint, const Rect.fromLTWH(30, -77, 4, 8), 1.5, _stole);
  }

  void _paintDiploma(Canvas canvas, Paint paint) {
    _stroke(
      canvas,
      paint,
      const Offset(-23, -47),
      const Offset(-42, -24),
      14,
      _gown,
    );
    canvas.save();
    canvas.translate(-46, -20);
    canvas.rotate(-.47);
    canvas.scale(.9);
    _round(
      canvas,
      paint,
      const Rect.fromLTWH(-19, -5, 35, 11),
      5,
      const Color(0xFFFFF7DF),
    );
    _round(
      canvas,
      paint,
      const Rect.fromLTWH(-3, -5, 5, 11),
      1,
      const Color(0xFFD68F69),
    );
    canvas.drawCircle(const Offset(4, -5), 4.2, paint..color = _lightSkin);
    canvas.restore();
  }

  void _round(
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

  void _stroke(
    Canvas canvas,
    Paint paint,
    Offset start,
    Offset end,
    double width,
    Color color,
  ) {
    canvas.drawLine(
      start,
      end,
      paint
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _GraduatePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
