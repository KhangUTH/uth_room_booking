import 'dart:math' as math;

import 'package:flutter/material.dart';

class AnimatedStatusLabel extends StatefulWidget {
  const AnimatedStatusLabel(this.label, {super.key, this.style, this.dotColor});

  final String label;
  final TextStyle? style;
  final Color? dotColor;

  @override
  State<AnimatedStatusLabel> createState() => _AnimatedStatusLabelState();
}

class _AnimatedStatusLabelState extends State<AnimatedStatusLabel>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.reset();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color =
        widget.dotColor ??
        widget.style?.color ??
        DefaultTextStyle.of(context).style.color ??
        Theme.of(context).colorScheme.onSurface;
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: '${widget.label}…',
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Text(widget.label, style: widget.style),
          AnimatedBuilder(
            animation: _motion,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (index) {
                final phase = (_motion.value - .125 * index) % 1;
                final lift = animate
                    ? math.max(0.0, math.sin(2 * math.pi * phase))
                    : 0.0;
                return Transform.translate(
                  offset: Offset(0, -3 * lift),
                  child: Container(
                    margin: const EdgeInsets.only(right: 3),
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: .4 + .6 * lift),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}
