import 'dart:math' as math;

import 'package:flutter/material.dart';

class SplashTilePainter extends CustomPainter {
  SplashTilePainter(this.motion, {required this.bottom})
    : super(repaint: motion);

  final AnimationController motion;
  final bool bottom;

  // Tâm và kích thước các thanh trên bản xem trước rộng 360.
  late final _tiles = [
    _Tile(34, 22, 62, 10, 26, .93),
    _Tile(96, 2, 48, 9, 26, .96, outline: true),
    _Tile(146, 14, 26, 4, 26, .56, outline: true),
    _Tile(123, 59, 23, 3, 26, .8),
    _Tile(235, 5, 32, 5, -24, .76),
    _Tile(300, 0, 18, 5, -24, .94),
    _Tile(309, 38, 61, 8, -24, .89, outline: true),
    _Tile(262, 72, 18, 4, -24, .71),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final seconds =
        (motion.lastElapsedDuration?.inMicroseconds ?? 0) /
        Duration.microsecondsPerSecond;
    final scale = size.height / 120;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (bottom) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    canvas.scale(scale);
    final extraWidth = size.width / scale - 360;
    for (final (index, tile) in _tiles.indexed) {
      final phase = seconds * 1.45 + index * 1.8 + (bottom ? 1.2 : 0);
      final drift = math.sin(phase);
      canvas.save();
      canvas.translate(
        tile.x + (tile.x > 180 ? extraWidth : 0) + 3 * math.cos(phase),
        tile.y + 3 * drift,
      );
      canvas.rotate((tile.angle + 4 * drift) * math.pi / 180);
      canvas.drawRect(tile.rect, tile.paint);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SplashTilePainter oldDelegate) =>
      motion != oldDelegate.motion || bottom != oldDelegate.bottom;
}

class _Tile {
  _Tile(
    this.x,
    this.y,
    double width,
    double height,
    this.angle,
    double opacity, {
    bool outline = false,
  }) {
    rect = Rect.fromCenter(center: Offset.zero, width: width, height: height);
    paint = Paint()
      ..style = outline ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = 1.8
      ..color = Colors.white.withValues(alpha: opacity)
      ..shader = _gradient.createShader(rect);
  }

  static const _gradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF83F3CF), Color(0xFF16B9B8), Color(0xFF126C9D)],
    stops: [0, .55, 1],
  );
  final double x, y, angle;
  late final Rect rect;
  late final Paint paint;
}
