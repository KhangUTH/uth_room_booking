import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:uth_room_booking/features/splash/widgets/splash_lab_painter.dart';

class SplashLabIllustration extends StatefulWidget {
  const SplashLabIllustration({
    super.key,
    required this.width,
    this.height,
    this.alignment = Alignment.center,
  });

  final double width;
  final double? height;
  final Alignment alignment;

  @override
  State<SplashLabIllustration> createState() => _SplashLabIllustrationState();
}

class _SplashLabIllustrationState extends State<SplashLabIllustration>
    with SingleTickerProviderStateMixin {
  final _motion = ValueNotifier(0.0);
  late final Ticker _ticker = createTicker(
    (elapsed) =>
        _motion.value = elapsed.inMicroseconds / Duration.microsecondsPerSecond,
  );
  late final _listener = ImageStreamListener(_setAtlas);
  ImageStream? _stream;
  ImageInfo? _atlas;
  bool _animate = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate = !MediaQuery.disableAnimationsOf(context);
    if (!_animate) {
      _ticker.stop();
      return;
    }
    if (_atlas != null) {
      if (!_ticker.isActive) _ticker.start();
      return;
    }
    if (_stream == null) {
      _stream = const AssetImage('assets/images/splash/splash_lab_layers.png')
          .resolve(createLocalImageConfiguration(context));
      _stream!.addListener(_listener);
    }
  }

  void _setAtlas(ImageInfo info, bool synchronous) {
    final previous = _atlas;
    setState(() => _atlas = info);
    previous?.dispose();
    if (_animate && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _atlas?.dispose();
    _ticker.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final atlas = _atlas;
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: FittedBox(
        fit: BoxFit.contain,
        alignment: widget.alignment,
        child: SizedBox(
          key: const ValueKey('splash-lab-artwork'),
          width: 320,
          height: 220,
          child: RepaintBoundary(
            child: _animate && atlas != null
                ? CustomPaint(painter: SplashLabPainter(atlas.image, _motion))
                : const Image(
                    image: AssetImage('assets/images/splash/splash_lab.png'),
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
          ),
        ),
      ),
    );
  }
}
