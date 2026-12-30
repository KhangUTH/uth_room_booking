import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_connection_cubit.dart';
import 'package:uth_room_booking/core/network/connection_failure.dart';
import 'package:uth_room_booking/shared/widgets/animated_status_label.dart';
import 'package:uth_room_booking/shared/widgets/uth_ai_robot.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

part 'connection_notice_motion.dart';

class ConnectionStatusNotice extends StatefulWidget {
  const ConnectionStatusNotice({
    super.key,
    required this.active,
    required this.loadFailure,
    required this.loadErrorTitle,
    required this.hasCachedData,
    required this.reconnecting,
    required this.onRetry,
    this.hideFailure = false,
    this.successMessage = 'Dữ liệu đã được đồng bộ',
    this.onSuccessDismissed,
    this.onDismissFailure,
    this.appWide = false,
  });

  final bool active;
  final Object? loadFailure;
  final String loadErrorTitle;
  final bool hasCachedData;
  final bool reconnecting;
  final VoidCallback onRetry;
  final bool hideFailure;
  final String successMessage;
  final VoidCallback? onSuccessDismissed;
  final VoidCallback? onDismissFailure;
  final bool appWide;

  @override
  State<ConnectionStatusNotice> createState() => _ConnectionStatusNoticeState();
}

class _ConnectionStatusNoticeState extends State<ConnectionStatusNotice> {
  final _overlay = OverlayPortalController();
  Timer? _dismiss;
  bool _connected = false;
  bool _closing = false;

  bool get _appManagesNetwork =>
      !widget.appWide && context.read<AppConnectionCubit?>()?.state != null;

  @override
  void didUpdateWidget(covariant ConnectionStatusNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active || widget.loadFailure != null) {
      _dismiss?.cancel();
      _connected = false;
      _closing = false;
    } else if (oldWidget.active && oldWidget.loadFailure != null) {
      if (_appManagesNetwork) return;
      _connected = true;
      _dismiss = Timer(const Duration(milliseconds: 1500), () {
        if (MediaQuery.disableAnimationsOf(context)) {
          _completeSuccess();
        } else {
          setState(() => _closing = true);
        }
      });
    }
  }

  @override
  void dispose() {
    _dismiss?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appManagesNetwork =
        !widget.appWide &&
        context.select<AppConnectionCubit?, bool>(
          (connection) => connection?.state != null,
        );
    if (appManagesNetwork &&
        (isConnectionFailure(widget.loadFailure) || _connected)) {
      return const SizedBox.expand();
    }
    final visible = widget.loadFailure != null
        ? !widget.hideFailure
        : _connected;
    if (!widget.active || !visible) {
      return const SizedBox.expand();
    }
    if (widget.appWide) return _buildNotice(context);
    if (!_overlay.isShowing) _overlay.show();
    return OverlayPortal(
      controller: _overlay,
      overlayChildBuilder: _buildNotice,
      child: const SizedBox.expand(),
    );
  }

  Widget _buildNotice(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: animate ? 0 : 1, end: _closing ? 0 : 1),
      duration: animate ? const Duration(milliseconds: 300) : Duration.zero,
      onEnd: _closing ? _finishClosing : null,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const IgnorePointer(child: ColoredBox(color: Color(0x8C0B3839))),
            SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Transform.scale(
                    scale: _closing
                        ? 1
                        : .9 + .1 * Curves.easeOutBack.transform(progress),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      child: _ConnectionNotice(
        connected: _connected,
        errorTitle: isConnectionFailure(widget.loadFailure)
            ? 'Mất kết nối mạng'
            : widget.loadErrorTitle,
        reconnecting: widget.reconnecting,
        hasCachedData: widget.hasCachedData,
        successMessage: widget.successMessage,
        onRetry: widget.onRetry,
        animate: animate,
        onDismissFailure: widget.onDismissFailure,
        appWide: widget.appWide,
      ),
    );
  }

  void _finishClosing() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_closing) return;
      _completeSuccess();
    });
  }

  void _completeSuccess() {
    setState(() {
      _connected = false;
      _closing = false;
    });
    widget.onSuccessDismissed?.call();
  }
}

class _ConnectionNotice extends StatefulWidget {
  const _ConnectionNotice({
    required this.connected,
    required this.errorTitle,
    required this.reconnecting,
    required this.hasCachedData,
    required this.successMessage,
    required this.onRetry,
    required this.animate,
    required this.onDismissFailure,
    required this.appWide,
  });

  final bool connected;
  final String errorTitle;
  final bool reconnecting;
  final bool hasCachedData;
  final String successMessage;
  final VoidCallback onRetry;
  final VoidCallback? onDismissFailure;
  final bool animate;
  final bool appWide;

  @override
  State<_ConnectionNotice> createState() => _ConnectionNoticeState();
}

class _ConnectionNoticeState extends State<_ConnectionNotice>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _startMotion();
  }

  @override
  void didUpdateWidget(covariant _ConnectionNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connected != widget.connected ||
        oldWidget.animate != widget.animate) {
      _startMotion();
    }
  }

  void _startMotion() {
    _motion.reset();
    if (widget.animate) {
      // Each loop is a common multiple of its effects so phases stay continuous.
      _motion.repeat(period: widget.connected ? _connectedLoop : _offlineLoop);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final connected = widget.connected;
    final transition = widget.animate
        ? const Duration(milliseconds: 250)
        : Duration.zero;
    final title = connected ? 'Đã kết nối lại' : widget.errorTitle;
    final subtitle = theme.bodySmall?.copyWith(color: AppColors.textMuted);
    final actions = connected
        ? const SizedBox(width: double.infinity)
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: widget.reconnecting ? null : widget.onRetry,
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.feedbackBackground,
                  disabledBackgroundColor: AppColors.field,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                icon: const Icon(Icons.sync_rounded, size: 16),
                label: const Text('Thử lại ngay'),
              ),
              if (widget.onDismissFailure case final dismiss?
                  when !widget.appWide)
                TextButton(
                  onPressed: widget.reconnecting ? null : dismiss,
                  child: const Text('Tiếp tục chỉnh sửa'),
                ),
              if (widget.hasCachedData) ...[
                const SizedBox(height: 5),
                Text(
                  'Dữ liệu của bạn vẫn được giữ nguyên',
                  textAlign: TextAlign.center,
                  style: theme.labelSmall?.copyWith(color: AppColors.textMuted),
                ),
              ],
            ],
          );

    final content = SizedBox(
      width: 270,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ConnectionIllustration(
              connected: connected,
              animate: widget.animate,
              motion: _motion,
              transition: transition,
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: transition,
                child: Text(
                  title,
                  key: ValueKey(title),
                  textAlign: TextAlign.center,
                  style: theme.titleMedium?.copyWith(
                    color: AppColors.textDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            AnimatedSwitcher(
              duration: transition,
              child: connected
                  ? Text(
                      widget.successMessage,
                      textAlign: TextAlign.center,
                      style: subtitle,
                    )
                  : AnimatedStatusLabel(
                      'Đang kết nối',
                      style: subtitle,
                      dotColor: AppColors.primary,
                    ),
            ),
            if (widget.animate)
              AnimatedSize(
                duration: transition,
                curve: Curves.easeInOut,
                child: actions,
              )
            else
              actions,
          ],
        ),
      ),
    );

    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: AppColors.appBar.withValues(alpha: .24),
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        children: [
          content,
          if (widget.onDismissFailure case final dismiss?
              when widget.appWide && !connected)
            PositionedDirectional(
              top: 4,
              end: 4,
              child: IconButton(
                onPressed: widget.reconnecting ? null : dismiss,
                icon: const Icon(
                  Icons.close_rounded,
                  semanticLabel: 'Đóng thông báo mất kết nối',
                ),
                color: AppColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}
