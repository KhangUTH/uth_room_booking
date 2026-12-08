import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

part 'splash_lab_sprites.dart';

class _Sprite {
  const _Sprite(this.source, this.origin);

  final Rect source;
  final Offset origin;

  Rect get destination => origin & (source.size / 2);
}

class SplashLabPainter extends CustomPainter {
  SplashLabPainter(this.atlas, this.motion) : super(repaint: motion);

  final ui.Image atlas;
  final ValueNotifier<double> motion;
  final _paint = Paint()..filterQuality = FilterQuality.low;

  double _angle(double period, [double delay = 0]) =>
      2 * math.pi * (motion.value - delay) / period;

  double _bob(double period, [double delay = 0]) =>
      -1.25 * (1 - math.cos(_angle(period, delay)));

  void _draw(Canvas canvas, _Sprite sprite, {double opacity = 1}) {
    _paint.color = Colors.white.withValues(alpha: opacity);
    canvas.drawImageRect(atlas, sprite.source, sprite.destination, _paint);
  }

  void _rotate(Canvas canvas, _Sprite sprite, Offset pivot, double angle) {
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(angle);
    canvas.translate(-pivot.dx, -pivot.dy);
    _draw(canvas, sprite);
    canvas.restore();
  }

  void _person(
    Canvas canvas,
    _Sprite body,
    _Sprite arm,
    Offset shoulder,
    double delay,
    double amplitude,
  ) {
    canvas.save();
    canvas.translate(0, _bob(2.7, delay));
    _draw(canvas, body);
    _rotate(canvas, arm, shoulder, amplitude * math.sin(_angle(2.35, delay)));
    canvas.restore();
  }

  void _links(Canvas canvas) {
    const start = Offset(160, 152);
    final paint = Paint()
      ..color = const Color(0x992DB5A5)
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    final shift = (motion.value * 15) % 12;
    for (final target in const [
      Offset(46, 178),
      Offset(282, 178),
      Offset(160, 92),
    ]) {
      final line = target - start;
      final length = line.distance;
      final direction = line / length;
      for (double step = shift - 12; step < length; step += 12) {
        final from = math.max(0.0, step);
        final to = math.min(length, step + 5);
        if (from < to) {
          canvas.drawLine(
            start + direction * from,
            start + direction * to,
            paint,
          );
        }
      }
    }
  }

  void _rings(Canvas canvas) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final delay in [0.0, 1.4]) {
      final phase = ((motion.value + delay) % 2.8) / 2.8;
      final scale = .65 + .65 * phase;
      paint.color = const Color(0xFF2DB5A5)
          .withValues(alpha: .50 * math.sin(math.pi * phase));
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(160, 152),
          width: 68 * scale,
          height: 34 * scale,
        ),
        paint,
      );
    }
  }

  void _drawRobot(Canvas canvas) {
    canvas.save();
    canvas.translate(0, _bob(2.7));
    _draw(canvas, _robot);
    _rotate(
      canvas,
      _robotTassel,
      const Offset(179.55, 99.44),
      .36 * math.sin(_angle(1.64)),
    );
    // Splash usually lasts three seconds, so both blinks occur before navigation.
    final blink = (motion.value + .94) % 1.6;
    final eyeScale = blink < .24
        ? 1 - .94 * math.sin(math.pi * blink / .24)
        : 1.0;
    const eyeHeight = 124.59;
    canvas.save();
    canvas.translate(0, eyeHeight);
    canvas.scale(1, eyeScale);
    canvas.translate(0, -eyeHeight);
    _draw(canvas, _robotEyes);
    canvas.restore();
    canvas.restore();
  }

  void _stars(Canvas canvas) {
    const stars = [
      (262.0, 54.0, 11.0, 0.0, Color(0xFFF5C96B)),
      (222.0, 72.0, 6.0, .7, Color(0xFF7FE8D2)),
      (98.0, 96.0, 8.0, 1.1, Color(0xFFF5C96B)),
      (118.0, 34.0, 5.0, .4, Color(0xFFF5C96B)),
      (204.0, 30.0, 4.0, 1.5, Color(0xFF7FE8D2)),
      (24.0, 40.0, 5.0, .9, Color(0xFFF5C96B)),
      (292.0, 104.0, 4.0, 1.8, Color(0xFFF5C96B)),
    ];
    final paint = Paint();
    for (final (x, y, size, delay, color) in stars) {
      final glimmer = .5 + .5 * math.cos(_angle(2.55, delay));
      final radius = size * (.79 + .20 * glimmer);
      final star = Path()
        ..moveTo(x, y - radius)
        ..quadraticBezierTo(x, y, x + radius, y)
        ..quadraticBezierTo(x, y, x, y + radius)
        ..quadraticBezierTo(x, y, x - radius, y)
        ..quadraticBezierTo(x, y, x, y - radius)
        ..close();
      canvas.drawPath(
        star,
        paint..color = color.withValues(alpha: .42 + .58 * glimmer),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 320, size.height / 220);
    _draw(canvas, _floor);
    _links(canvas);
    _draw(canvas, _shadows);
    _person(
      canvas,
      _technician,
      _technicianArm,
      const Offset(170.56, 42.84),
      .8,
      .15,
    );
    _draw(canvas, _rearStations);
    _draw(
      canvas,
      _rearStationsScreens,
      opacity: .76 + .20 * math.cos(_angle(2.5)),
    );
    _rings(canvas);
    _drawRobot(canvas);
    _person(canvas, _student, _studentArm, const Offset(33.52, 118.72), 0, .18);
    _person(
      canvas,
      _lecturer,
      _lecturerArm,
      const Offset(294.48, 118.72),
      .45,
      .18,
    );
    _draw(canvas, _frontStation);
    _draw(
      canvas,
      _frontStationScreens,
      opacity: .76 + .20 * math.cos(_angle(2.5, .7)),
    );
    _stars(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SplashLabPainter oldDelegate) =>
      atlas != oldDelegate.atlas || motion != oldDelegate.motion;
}
