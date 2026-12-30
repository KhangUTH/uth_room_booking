import 'dart:io' show SocketException;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_network_status.dart';
import 'package:uth_room_booking/core/network/connection_failure.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

typedef _HistoryLoad = ({bool loading, Object? failure});
typedef _SlotsLoad = ({
  bool loading,
  Object? failure,
  DateTime? date,
  Set<BookingSlot> occupied,
});
typedef ScheduleRefreshState = ({_HistoryLoad history, _SlotsLoad slots});

class ScheduleRefreshCubit extends Cubit<ScheduleRefreshState> {
  ScheduleRefreshCubit()
    : super((
        history: (loading: false, failure: null),
        slots: (loading: false, failure: null, date: null, occupied: const {}),
      ));

  final _network = AppNetworkStatus();
  int _historyRequest = 0;
  int _slotsRequest = 0;

  Future<void> history(
    BookingController bookings, {
    required bool silent,
    required bool checkConnection,
  }) async {
    if (bookings.store == null || isClosed) return;
    final request = ++_historyRequest;
    if (!silent || state.history.failure != null) {
      emit((
        history: (loading: true, failure: state.history.failure),
        slots: state.slots,
      ));
    }
    Object? failure;
    try {
      if (checkConnection && await _network.isOnline() == false) {
        throw const SocketException('Thiết bị đang ngoại tuyến');
      }
      if (isClosed || request != _historyRequest) return;
      await bookings.refreshHistory();
    } catch (error) {
      failure = error;
      if (!bookings.hasHistory && isConnectionFailure(error)) {
        await bookings.restoreCachedHistory();
      }
    }
    if (isClosed || request != _historyRequest) return;
    emit((history: (loading: false, failure: failure), slots: state.slots));
  }

  Future<void> slots(
    BookingController bookings,
    DateTime date, {
    required bool silent,
    required bool Function(DateTime) stillVisible,
  }) async {
    final store = bookings.store;
    if (store == null || isClosed) return;
    final request = ++_slotsRequest;
    if (!silent || state.slots.failure != null) {
      emit((
        history: state.history,
        slots: (
          loading: true,
          failure: state.slots.failure,
          date: state.slots.date,
          occupied: state.slots.occupied,
        ),
      ));
    }
    Set<BookingSlot>? occupied;
    Object? failure;
    try {
      occupied = await store.busySlots(date);
    } catch (error) {
      failure = error;
    }
    if (isClosed || request != _slotsRequest || !stillVisible(date)) return;
    if (occupied != null) bookings.busy = occupied;
    emit((
      history: state.history,
      slots: (
        loading: false,
        failure: failure,
        date: occupied == null ? state.slots.date : date,
        occupied: occupied == null
            ? state.slots.occupied
            : Set.unmodifiable(occupied),
      ),
    ));
  }
}
