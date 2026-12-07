import 'package:flutter/material.dart';

class UthAiRobot extends StatelessWidget {
  const UthAiRobot({
    super.key,
    this.offline = false,
    this.blinking = false,
    this.tasselAngle,
  });

  final bool offline;
  final bool blinking;
  final double? tasselAngle;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/ai_chat/uth_ai_glyph.png',
    fit: BoxFit.contain,
    excludeFromSemantics: true,
    frameBuilder: offline || blinking || tasselAngle != null
        ? (context, child, frame, _) => frame == null
              ? child
              : CustomPaint(
                  foregroundPainter: _RobotDetails(
                    offline: offline,
                    blinking: blinking,
                    tasselAngle: tasselAngle,
                  ),
                  child: tasselAngle == null
                      ? child
                      : ClipPath(clipper: const _TasselCutout(), child: child),
                )
        : null,
  );
}

const _capColor = Color(0xFF0A3534);
const _trimColor = Color(0xFF00706F);

void _useRobotCoordinates(Canvas canvas, Size size) {
  final side = size.shortestSide;
  canvas.translate((size.width - side) / 2, (size.height - side) / 2);
  canvas.scale(side / 512);
}

final _originalTassel = Path.combine(
  PathOperation.union,
  Path()
    ..addRRect(RRect.fromLTRBR(400, 94, 416, 206, const Radius.circular(8))),
  Path()
    ..addOval(Rect.fromCircle(center: const Offset(408, 204), radius: 19.5)),
);

class _TasselCutout extends CustomClipper<Path> {
  const _TasselCutout();

  @override
  Path getClip(Size size) {
    final side = size.shortestSide;
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      _originalTassel
          .transform(
            (Matrix4.diagonal3Values(side / 512, side / 512, 1)).storage,
          )
          .shift(Offset((size.width - side) / 2, (size.height - side) / 2)),
    );
  }

  @override
  bool shouldReclip(_TasselCutout oldClipper) => false;
}

class _RobotDetails extends CustomPainter {
  const _RobotDetails({
    required this.offline,
    required this.blinking,
    required this.tasselAngle,
  });

  final bool offline;
  final bool blinking;
  final double? tasselAngle;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    _useRobotCoordinates(canvas, size);
    final angle = tasselAngle;
    if (angle != null) {
      _paintTassel(canvas, angle);
    }
    if (offline || blinking) {
      _paintFace(canvas);
    }
    canvas.restore();
  }

  void _paintFace(Canvas canvas) {
    final face = Paint()..color = const Color(0xFF04504F);
    final expression = Paint()
      ..color = const Color(0xFF7FE8D2)
      ..strokeWidth = 15
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final x in [190.0, 322.0]) {
      canvas.drawRect(
        Rect.fromCenter(center: Offset(x, 294), width: 57, height: 82),
        face,
      );
      if (offline) {
        canvas.drawLine(Offset(x - 16, 278), Offset(x + 16, 310), expression);
        canvas.drawLine(Offset(x - 16, 310), Offset(x + 16, 278), expression);
      } else {
        canvas.drawLine(Offset(x - 17, 294), Offset(x + 17, 294), expression);
      }
    }
    if (offline) {
      canvas.drawRect(const Rect.fromLTRB(199, 340, 313, 382), face);
      canvas.drawPath(
        Path()
          ..moveTo(219, 366)
          ..quadraticBezierTo(256, 337, 293, 366),
        expression,
      );
    }
  }

  void _paintTassel(Canvas canvas, double angle) {
    // Restore only the cap and head pixels beneath the original tassel.
    canvas.save();
    canvas.clipPath(_originalTassel);
    canvas.drawPath(
      Path()
        ..moveTo(370, 176)
        ..cubicTo(410, 176, 448, 214, 448, 256)
        ..lineTo(370, 256)
        ..close(),
      Paint()..color = _trimColor,
    );
    canvas.drawPath(
      Path()
        ..moveTo(370, 212)
        ..cubicTo(393, 212, 412, 233, 412, 256)
        ..lineTo(370, 256)
        ..close(),
      Paint()..color = const Color(0xFF04504F),
    );
    canvas.drawPath(
      Path()
        ..moveTo(256, 23)
        ..lineTo(440, 92)
        ..lineTo(256, 161)
        ..close(),
      Paint()..color = _capColor,
    );
    canvas.drawLine(
      const Offset(256, 161),
      const Offset(440, 92),
      Paint()
        ..color = _trimColor
        ..strokeWidth = 8,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(408, 102);
    canvas.rotate(angle);
    final gold = Paint()..color = const Color(0xFFEF9F27);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-7, -7, 14, 109),
        const Radius.circular(7),
      ),
      gold,
    );
    canvas.drawCircle(const Offset(0, 102), 18.5, gold);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RobotDetails oldDelegate) =>
      oldDelegate.offline != offline ||
      oldDelegate.blinking != blinking ||
      oldDelegate.tasselAngle != tasselAngle;
}
