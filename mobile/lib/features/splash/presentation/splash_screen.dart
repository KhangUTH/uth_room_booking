import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uth_room_booking/core/router/app_route.dart';
import 'package:uth_room_booking/features/splash/widgets/splash_dot_wave_painter.dart';
import 'package:uth_room_booking/features/splash/widgets/splash_lab_illustration.dart';
import 'package:uth_room_booking/features/splash/widgets/splash_ring_painters.dart';
import 'package:uth_room_booking/features/splash/widgets/splash_tile_painter.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.restoreSession, this.initialPermissions});

  final Future<HomeRouteArgs?> Function()? restoreSession;
  final Future<void>? initialPermissions;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();

    // Vòng tròn xoay liên tục, 1 vòng = 10 giây
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );

    // Sau 3 giây chuyển sang màn hình tiếp theo
    final pendingProfile = widget.restoreSession?.call();
    _timer = Timer(const Duration(seconds: 3), () async {
      final profile = await pendingProfile;
      await widget.initialPermissions;
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed<void, void>(
        profile == null ? AppRoute.login : AppRoute.home,
        arguments: profile,
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: LayoutBuilder(
      builder: (context, viewport) {
        final artHeight = math.min(
          math.min(viewport.maxWidth, 720.0) / 3,
          viewport.maxHeight * .21,
        );
        final bottomClearance =
            math.max(0.0, artHeight - MediaQuery.paddingOf(context).bottom) +
            math.min(12.0, viewport.maxHeight * .022);

        final waveSize =
            SplashDotWavePainter.designSize *
            math.min(
              1.4,
              math.min(viewport.maxWidth / 360, viewport.maxHeight / 728),
            );
        return Stack(
          fit: StackFit.expand,
          children: [
            for (final bottom in [false, true])
              Positioned(
                left: 0,
                right: 0,
                top: bottom ? null : 0,
                bottom: bottom ? 0 : null,
                // Chừa khoảng trống cho vòng logo trên màn hình thấp.
                height: bottom
                    ? artHeight
                    : math.min(artHeight, viewport.maxHeight * .15),
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: SplashTilePainter(_controller, bottom: bottom),
                  ),
                ),
              ),
            for (final right in [false, true])
              Positioned(
                left: right ? null : 0,
                right: right ? 0 : null,
                top: viewport.maxHeight * (446 / 728) - waveSize.height / 2,
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: waveSize,
                    painter: SplashDotWavePainter(_controller, right: right),
                  ),
                ),
              ),
            SafeArea(
              child: LayoutBuilder(
                builder: (_, constraints) {
                  final width = constraints.maxWidth;
                  final height = constraints.maxHeight;
                  if (width > height) {
                    final contentHeight = math.max(
                      0.0,
                      height - bottomClearance,
                    );
                    final ringSize = math.min(
                      340.0,
                      math.min(width * .38, contentHeight * .68),
                    );
                    return Padding(
                      padding: EdgeInsets.only(bottom: bottomClearance),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 880),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _logoRings(ringSize),
                              SizedBox(width: math.min(width * .06, 48.0)),
                              Flexible(
                                child: SplashLabIllustration(
                                  width: 400,
                                  height: contentHeight * .62,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  final ringSize = math.min(
                    360.0,
                    math.min(width * .82, height * .46),
                  );
                  return Column(
                    children: [
                      SizedBox(height: height * .14),
                      _logoRings(ringSize),
                      SizedBox(height: height * .03),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: bottomClearance),
                          child: SplashLabIllustration(
                            width: math.min(460.0, width * .90),
                            alignment: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _logoRings(double ringSize) => SizedBox(
    width: ringSize,
    height: ringSize,
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final outer in [true, false])
          RotationTransition(
            turns: outer ? _controller : ReverseAnimation(_controller),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.square(ringSize),
                isComplex: true,
                painter: outer
                    ? SplashOuterRingPainter()
                    : SplashInnerRingPainter(),
              ),
            ),
          ),

        // Hình tròn nền mờ (đứng yên)
        Container(
          width: ringSize * 0.74,
          height: ringSize * 0.74,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFFEEF5F4),
          ),
        ),

        // Hình tròn chứa logo (đứng yên)
        Container(
          width: ringSize * 0.58,
          height: ringSize * 0.58,
          padding: EdgeInsets.all(ringSize * 0.04),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFFD3E8E6),
          ),
          child: Center(
            child: Image.asset(
              'assets/images/logo/logo.jpg',
              fit: BoxFit.contain,
            ),
          ),
        ),
      ],
    ),
  );
}
