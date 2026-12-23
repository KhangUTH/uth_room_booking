import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_network_status.dart';

/// A null state means the platform has not reported connectivity.
class AppConnectionCubit extends Cubit<bool?> {
  AppConnectionCubit() : super(null);

  final _source = AppNetworkStatus();
  StreamSubscription<bool>? _subscription;
  int _revision = 0;

  Future<void> check() async {
    final request = ++_revision;
    final online = await _source.isOnline();
    if (isClosed || request != _revision) return;
    _subscription ??= _source.changes.listen((online) {
      _revision++;
      if (!isClosed) emit(online);
    }, onError: (Object _) {});
    if (online != null) emit(online);
  }

  @override
  Future<void> close() async {
    final closing = super.close();
    await _subscription?.cancel();
    await closing;
  }
}
