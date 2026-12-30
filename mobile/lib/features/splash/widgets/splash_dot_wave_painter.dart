import 'dart:math' as math;

import 'package:flutter/material.dart';

class SplashDotWavePainter extends CustomPainter {
  SplashDotWavePainter(this.motion, {required this.right})
    : super(repaint: motion);

  final AnimationController motion;
  final bool right;
  static const designSize = Size(30, 72);
  static const _rowCounts = [1, 2, 3, 3, 3, 2, 1];
  static final _dots = [
    for (var row = 0; row < _rowCounts.length; row++)
      for (var col = 0; col < _rowCounts[row]; col++)
        (
          center: Offset(
            3 + col * 10 + (row.isOdd ? 4.5 : 0.0),
            (row - 3) * 11.0,
          ),
          phase: row * .63 + col * .42,
          opacity: .45 * (1 - col * .095),
        ),
  ];

  final _ink = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF1FBDA9), Color(0xFF006787), Color(0xFF2BD2B2)],
    ).createShader(const Rect.fromLTRB(0, -60, 30, 60));

  @override
  void paint(Canvas canvas, Size size) {
    final seconds =
        (motion.lastElapsedDuration?.inMicroseconds ?? 0) /
        Duration.microsecondsPerSecond;
    final phase = (seconds + (right ? .36 : 0)) * 2.6;
    final scale = size.width / designSize.width;
    canvas.save();
    canvas.translate(right ? size.width : 0, size.height / 2);
    canvas.scale(right ? -scale : scale, scale);
    for (final dot in _dots) {
      final wave = (1 + math.cos(phase - dot.phase)) / 2;
      _ink.color = Colors.white.withValues(
        alpha: dot.opacity * (.38 + wave * .62),
      );
      canvas.drawCircle(dot.center, .9 + wave * 1.35, _ink);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SplashDotWavePainter oldDelegate) =>
      motion != oldDelegate.motion || right != oldDelegate.right;
}
