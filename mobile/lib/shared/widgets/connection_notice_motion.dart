part of 'connection_status_notice.dart';

const _offlineLoop = Duration(seconds: 78);
const _connectedLoop = Duration(seconds: 42);

class _ConnectionIllustration extends StatelessWidget {
  const _ConnectionIllustration({
    required this.connected,
    required this.animate,
    required this.motion,
    required this.transition,
  });

  final bool connected;
  final bool animate;
  final Animation<double> motion;
  final Duration transition;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: 104,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.feedbackBackground,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.chatTint, width: 3),
              ),
            ),
          ),
          if (!connected)
            Positioned.fill(
              child: CustomPaint(painter: _ConnectionArc(motion)),
            ),
          AnimatedSwitcher(
            duration: transition,
            child: _ConnectionRobot(
              key: ValueKey(connected),
              connected: connected,
              animate: animate,
              motion: motion,
            ),
          ),
          if (connected)
            Positioned(
              right: 0,
              bottom: 0,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: animate ? .4 : 1, end: 1),
                duration: animate
                    ? const Duration(milliseconds: 350)
                    : Duration.zero,
                curve: Curves.easeOutBack,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 29,
                  height: 29,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF159971),
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _ConnectionArc extends CustomPainter {
  _ConnectionArc(this.motion) : super(repaint: motion);

  final Animation<double> motion;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = (motion.value * _offlineLoop.inSeconds / 1.3) % 1;
    canvas.drawArc(
      (Offset.zero & size).deflate(2),
      math.pi * (.55 + 2 * phase),
      math.pi / 2,
      false,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ConnectionArc oldDelegate) =>
      oldDelegate.motion != motion;
}

class _ConnectionRobot extends StatelessWidget {
  const _ConnectionRobot({
    super.key,
    required this.connected,
    required this.animate,
    required this.motion,
  });

  final bool connected;
  final bool animate;
  final Animation<double> motion;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 76,
    child: AnimatedBuilder(
      animation: motion,
      child: connected && animate ? null : UthAiRobot(offline: !connected),
      builder: (context, child) {
        final loop = connected ? _connectedLoop : _offlineLoop;
        final seconds = motion.value * loop.inSeconds;
        return Transform.translate(
          offset: connected
              ? Offset(0, -3 * math.sin(math.pi * seconds))
              : Offset(math.sin(4 * math.pi * seconds), 0),
          child:
              child ??
              UthAiRobot(
                blinking: (seconds + 2.25) % 3 < .12,
                tasselAngle:
                    (7 * math.pi / 180) * math.sin(2 * math.pi * seconds / 1.4),
              ),
        );
      },
    ),
  );
}

class _ConnectingLabel extends StatelessWidget {
  const _ConnectingLabel({required this.motion, required this.style});

  final Animation<double> motion;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Đang kết nối…',
    excludeSemantics: true,
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Text('Đang kết nối', style: style),
        AnimatedBuilder(
          animation: motion,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (index) {
              final phase =
                  (motion.value * _offlineLoop.inSeconds - .15 * index) % 1.2;
              final lift = MediaQuery.disableAnimationsOf(context)
                  ? 0.0
                  : math.max(0.0, math.sin(2 * math.pi * phase / 1.2));
              return Transform.translate(
                offset: Offset(0, -3 * lift),
                child: Container(
                  margin: const EdgeInsets.only(right: 3),
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: .4 + .6 * lift),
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
