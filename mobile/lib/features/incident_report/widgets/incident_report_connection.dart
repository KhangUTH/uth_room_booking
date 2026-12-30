import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_connection_cubit.dart';
import 'package:uth_room_booking/core/network/app_network_status.dart';
import 'package:uth_room_booking/shared/widgets/connection_status_notice.dart';

enum _ReportConnectivity { offline }

class IncidentReportConnection extends StatefulWidget {
  const IncidentReportConnection({
    super.key,
    required this.active,
    required this.builder,
    this.canEdit = true,
    this.onReconnect,
  });

  final bool active;
  final Widget Function(bool offline) builder;
  final bool canEdit;
  final VoidCallback? onReconnect;

  @override
  State<IncidentReportConnection> createState() =>
      _IncidentReportConnectionState();
}

class _IncidentReportConnectionState extends State<IncidentReportConnection> {
  final _networkStatus = AppNetworkStatus();
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<bool>? _subscription;
  bool _offline = false;
  bool _dismissed = false;
  bool _reloadPending = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _checkConnectivity);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.active && context.read<AppConnectionCubit?>() == null) {
      unawaited(_checkConnectivity());
    }
  }

  @override
  void didUpdateWidget(covariant IncidentReportConnection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    if (widget.active) {
      unawaited(_checkConnectivity(afterActivation: true));
    } else {
      _revision++;
      unawaited(_subscription?.cancel());
      _subscription = null;
      _dismissed = false;
    }
  }

  Future<void> _checkConnectivity({bool afterActivation = false}) async {
    if (!widget.active || context.read<AppConnectionCubit?>() != null) return;
    final request = ++_revision;
    final online = await _networkStatus.isOnline();
    if (!mounted || request != _revision || online == null) return;
    _subscription ??= _networkStatus.changes.listen((online) {
      if (!mounted || !widget.active) return;
      _revision++;
      _apply(offline: !online);
    }, onError: (Object _) {});
    _apply(offline: !online, afterActivation: afterActivation);
  }

  void _apply({required bool offline, bool afterActivation = false}) {
    if (_offline == offline) {
      if (!offline && afterActivation) _reloadAfterNotice();
      return;
    }
    setState(() {
      _offline = offline;
      _dismissed = false;
      _reloadPending = !offline && widget.onReconnect != null;
    });
  }

  void _reloadAfterNotice() {
    if (!_reloadPending) return;
    _reloadPending = false;
    widget.onReconnect?.call();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppConnectionCubit?>() case final connection?) {
      return widget.builder(widget.active && connection.state == false);
    }
    return _buildLocalNotice();
  }

  Widget _buildLocalNotice() => Stack(
    fit: StackFit.expand,
    children: [
      widget.builder(widget.active && _offline),
      Positioned.fill(
        child: ConnectionStatusNotice(
          active: widget.active,
          loadFailure: _offline ? _ReportConnectivity.offline : null,
          loadErrorTitle: 'Mất kết nối mạng',
          hasCachedData: widget.canEdit,
          reconnecting: false,
          onRetry: _checkConnectivity,
          onDismissFailure: widget.canEdit
              ? () => setState(() => _dismissed = true)
              : null,
          hideFailure: _dismissed,
          successMessage: widget.canEdit
              ? 'Bạn có thể tiếp tục gửi báo cáo.'
              : 'Danh mục sẽ được tải lại.',
          onSuccessDismissed: _reloadAfterNotice,
        ),
      ),
    ],
  );
}
