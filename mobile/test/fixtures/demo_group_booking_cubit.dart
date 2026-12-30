import 'dart:async';
import 'dart:math';

import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/controllers/group_booking_session.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

/// In-memory preview of the new group booking flow, for demo sessions only.
class DemoGroupBookingCubit extends GroupBookingSession {
  DemoGroupBookingCubit(this.bookings) : super();

  final BookingController bookings;

  @override
  ({String token, String shortCode}) get checkinCode =>
      (token: 'preview-only', shortCode: 'CHK842');
  final _random = Random.secure();
  final Map<int, int> _equipmentParents = {};
  final Map<String, int> _roomIndices = {};

  @override
  int? parentOf(int index) => _equipmentParents[index];

  @override
  List<int> equipmentFor(int roomIndex) => [
    for (final entry in _equipmentParents.entries)
      if (entry.value == roomIndex) entry.key,
  ];

  @override
  void linkLatestEquipment(GroupInvitation group) {
    final roomIndex = _roomIndices[group.code];
    if (roomIndex == null) return;
    final latest = bookings.indicesFor(null).firstOrNull;
    if (latest == null || bookings.bookingAt(latest).asset.capacity != 0) {
      return;
    }
    _equipmentParents[latest] = roomIndex;
    emit(List.unmodifiable(state));
  }

  Timer? _expiryTimer;

  @override
  GroupInvitation? groupAt(BookingSlot slot) =>
      state.where((group) => group.slot == slot).firstOrNull;

  @override
  bool holdsShift(DateTime date, int index) => state.any(
    (group) =>
        group.slot.date == date &&
        group.slot.index == index &&
        group.joined < group.count,
  );

  @override
  GroupInvitation? start(BookingSlot slot, BookingAsset asset, int count) {
    if (bookings.store != null ||
        holdsShift(slot.date, slot.index) ||
        count < BookingController.minimumStudentCount ||
        count > asset.capacity ||
        bookings.hasStudentRoomBooking(slot.date, slot.index) ||
        bookings.statusFor(slot.date, asset, slot.index) != SlotStatus.free) {
      return null;
    }
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code = List.generate(
      6,
      (_) => alphabet[_random.nextInt(alphabet.length)],
    ).join();
    final group = (
      slot: slot,
      asset: asset,
      code: code,
      count: count,
      joined: 1,
      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
    );
    emit([...state, group]);
    _scheduleExpiry();
    return group;
  }

  @override
  bool simulateMember(BookingSlot slot) {
    final group = groupAt(slot);
    if (group == null ||
        group.joined >= group.count ||
        !group.expiresAt.isAfter(DateTime.now())) {
      return false;
    }
    final updated = (
      slot: group.slot,
      asset: group.asset,
      code: group.code,
      count: group.count,
      joined: group.joined + 1,
      expiresAt: group.expiresAt,
    );
    if (updated.joined == updated.count &&
        !bookings.register(
          slot,
          group.asset,
          null,
          studentCount: group.count,
        )) {
      return false;
    }
    if (updated.joined == updated.count) {
      _roomIndices[group.code] = bookings.indicesFor(null).first;
    }
    emit([for (final item in state) item.slot == slot ? updated : item]);
    _scheduleExpiry();
    return true;
  }

  @override
  void cancel(BookingSlot slot) {
    emit(state.where((item) => item.slot != slot).toList());
    _scheduleExpiry();
  }

  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    final active = state.where((group) => group.joined < group.count).toList()
      ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));
    if (active.isEmpty) return;
    final delay = active.first.expiresAt.difference(DateTime.now());
    _expiryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      emit(
        state
            .where(
              (group) =>
                  group.joined == group.count ||
                  group.expiresAt.isAfter(DateTime.now()),
            )
            .toList(),
      );
      _scheduleExpiry();
    });
  }

  @override
  Future<void> close() {
    _expiryTimer?.cancel();
    return super.close();
  }
}
