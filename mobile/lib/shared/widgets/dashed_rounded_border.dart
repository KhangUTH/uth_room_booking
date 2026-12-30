import 'package:flutter/material.dart';

class DashedRoundedBorder extends CustomPainter {
  const DashedRoundedBorder({
    this.gradient,
    this.color = const Color(0xFFACD6D6),
    this.radius = 14,
    this.strokeWidth = 1,
    this.dashLength = 3,
  });

  final LinearGradient? gradient;
  final Color color;
  final double radius;
  final double strokeWidth;
  final double dashLength;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(strokeWidth / 2),
          Radius.circular(radius),
        ),
      );
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    if (gradient != null) {
      stroke.shader = gradient!.createShader(Offset.zero & size);
    }
    for (final edge in border.computeMetrics()) {
      for (var start = 0.0; start < edge.length; start += dashLength * 2) {
        final end = (start + dashLength).clamp(0.0, edge.length).toDouble();
        canvas.drawPath(edge.extractPath(start, end), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedRoundedBorder oldDelegate) =>
      gradient != oldDelegate.gradient ||
      color != oldDelegate.color ||
      radius != oldDelegate.radius ||
      strokeWidth != oldDelegate.strokeWidth ||
      dashLength != oldDelegate.dashLength;
}
