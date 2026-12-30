import 'package:flutter/material.dart';

class ChatEntrance extends StatelessWidget {
  const ChatEntrance({
    super.key,
    this.delay = const Duration(milliseconds: 150),
    this.distance = 48,
    required this.child,
  });

  final Duration delay;
  final double distance;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : delay + const Duration(milliseconds: 600),
    child: child,
    builder: (context, time, child) {
      final delayFraction =
          delay.inMicroseconds / (delay.inMicroseconds + 600000);
      final progress = Interval(delayFraction, 1).transform(time);
      final motion = Curves.easeOutBack.transform(progress);
      return Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, distance * (1 - motion)),
          child: Transform.scale(scale: .96 + .04 * motion, child: child),
        ),
      );
    },
  );
}
