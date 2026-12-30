import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_connection_cubit.dart';
import 'package:uth_room_booking/shared/widgets/connection_status_notice.dart';

/// Owns the connectivity notice above the navigator for the whole app.
class AppConnectionNotice extends StatefulWidget {
  const AppConnectionNotice({super.key, required this.child});

  final Widget child;

  @override
  State<AppConnectionNotice> createState() => _AppConnectionNoticeState();
}

class _AppConnectionNoticeState extends State<AppConnectionNotice> {
  final _connection = AppConnectionCubit();
  late final AppLifecycleListener _lifecycle;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _connection.check);
    _connection.check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _connection.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _connection,
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        BlocConsumer<AppConnectionCubit, bool?>(
          listenWhen: (previous, current) =>
              previous == false && current == true,
          listener: (_, _) => _dismissed = false,
          builder: (_, online) => ConnectionStatusNotice(
            active: true,
            loadFailure: online == false
                ? const SocketException('Offline')
                : null,
            loadErrorTitle: 'Mất kết nối mạng',
            hasCachedData: false,
            reconnecting: false,
            onRetry: _connection.check,
            hideFailure: _dismissed,
            onDismissFailure: () => setState(() => _dismissed = true),
            successMessage: 'Thiết bị đã có kết nối mạng.',
            appWide: true,
          ),
        ),
      ],
    ),
  );
}
