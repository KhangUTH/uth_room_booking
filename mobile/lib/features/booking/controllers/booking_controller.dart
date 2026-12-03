import 'package:flutter/foundation.dart';

import '../../auth/models/user_role.dart';
import '../data/asset_catalog.dart';
import '../data/booking_store.dart';
import '../data/sample_booking_data.dart';
import '../models/booking.dart';

/// Keeps the booking list and slot availability in sync for one app session.
class BookingController extends ChangeNotifier {
  static const minimumStudentCount = 10;

  BookingController({
    required this.today,
    required this.role,
    required Iterable<Booking> initialBookings,
    this.store,
  }) : _bookings = [
         for (final booking in initialBookings) (id: null, booking: booking),
       ];

  final DateTime today;
  final UserRole role;
  final BookingStore? store;
  final List<({String? id, Booking booking})> _bookings;
  int _historyRequest = 0;
  bool _historyLoaded = false;
  bool get hasHistory => _historyLoaded;
  Set<BookingSlot> busy = {};

  ({int upcoming, int inUse, int used})? homeCounts() {
    if (store != null && !_historyLoaded) return null;
    final now = store == null ? DateTime.now() : BookingStore.campusNow;
    final clock = DateTime.utc(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );
    var upcoming = 0;
    var inUse = 0;
    var used = 0;
    for (final entry in _bookings) {
      final booking = entry.booking;
      if (booking.status == BookingStatus.completed) {
        used++;
        continue;
      }
      if (!booking.status.holdsSlot) continue;
      final slot = booking.slot;
      if (slot.index < 0 || slot.index >= bookingStartTimes.length) continue;
      DateTime timeAt(String time) {
        final parts = time.split(':');
        return DateTime.utc(
          slot.date.year,
          slot.date.month,
          slot.date.day,
          int.parse(parts[0]),
          int.parse(parts[1]),
        );
      }

      final start = timeAt(bookingStartTimes[slot.index]);
      if (start.isAfter(clock)) {
        upcoming++;
      } else if (booking.status == BookingStatus.approved &&
          timeAt(bookingEndTimes[slot.index]).isAfter(clock)) {
        inUse++;
      }
    }
    return (upcoming: upcoming, inUse: inUse, used: used);
  }

  List<BookingAsset> assetsFor(AssetCatalog? catalog, {required bool isRoom}) {
    if (!isRoom) return catalog?.equipment ?? sampleBookingEquipment;
    final rooms = catalog?.rooms ?? sampleBookingRooms;
    if (role != UserRole.teacher) return rooms;
    final blockedRooms =
        catalog?.roomsUnavailableToTeachers ?? {sampleLibraryRoomName};
    return rooms
        .where((room) => !blockedRooms.contains(room.bookingKey))
        .toList();
  }

  bool hasStarted(DateTime date, int index) =>
      store?.hasStarted(date, index) ?? date.isBefore(today);

  int availableCount(
    DateTime date,
    List<BookingAsset> assets,
    int index, {
    required bool isRoom,
  }) {
    if (hasStarted(date, index) ||
        (isRoom && hasStudentRoomBooking(date, index))) {
      return 0;
    }
    return assets
        .where((asset) => statusFor(date, asset, index) == SlotStatus.free)
        .length;
  }

  Future<void> refreshHistory() async {
    final source = store;
    if (source == null) return;
    final request = ++_historyRequest;
    final rows = await source.history();
    if (request != _historyRequest) return;
    _bookings
      ..clear()
      ..addAll(rows);
    _historyLoaded = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _historyRequest++;
    super.dispose();
  }

  String? savedBookingId(int index) => _bookings[index].id;

  Booking bookingAt(int index) => _bookings[index].booking;

  Future<Booking?> findBookingForSlot(BookingSlot slot) async {
    final rows = store == null ? _bookings : await store!.history();
    return rows.reversed
        .where((entry) => entry.booking.slot == slot)
        .firstOrNull
        ?.booking;
  }

  Future<List<Booking>> answerScheduleQuestion(
    ScheduleQuestion question, {
    DateTime? date,
  }) async {
    final source = store;
    if (question.isLatest) {
      final latest = (await bookingHistory()).reversed.where((booking) {
        return switch (question) {
          ScheduleQuestion.latestRoom => booking.asset.capacity > 0,
          ScheduleQuestion.latestEquipment => booking.asset.capacity == 0,
          _ => true,
        };
      }).firstOrNull;
      return [?latest];
    }
    final now = source == null ? DateTime.now() : BookingStore.campusNow;
    final campusClock = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );
    final offset = switch (question) {
      ScheduleQuestion.tomorrow => 1,
      ScheduleQuestion.dayAfterTomorrow => 2,
      _ => 0,
    };
    final target = date ?? DateTime(now.year, now.month, now.day + offset);
    final rows = source == null
        ? _bookings
        : question == ScheduleQuestion.next
        ? await source.upcomingBookings()
        : await source.bookingsOn(target);
    final results = <Booking>[];
    for (final entry in rows) {
      final booking = entry.booking;
      final slot = booking.slot;
      if (slot.index < 0 || slot.index >= bookingStartTimes.length) continue;
      if (question == ScheduleQuestion.next) {
        if (!booking.status.holdsSlot) continue;
        final parts = bookingStartTimes[slot.index].split(':');
        final start = DateTime(
          slot.date.year,
          slot.date.month,
          slot.date.day,
          int.parse(parts.first),
          int.parse(parts.last),
        );
        if (!start.isAfter(campusClock)) continue;
      } else if (slot.date != target ||
          booking.status == BookingStatus.cancelled ||
          booking.status == BookingStatus.rejected) {
        continue;
      }
      results.add(booking);
    }
    results.sort((a, b) {
      final dateOrder = a.slot.date.compareTo(b.slot.date);
      return dateOrder == 0 ? a.slot.index.compareTo(b.slot.index) : dateOrder;
    });
    return question == ScheduleQuestion.next
        ? results.take(1).toList()
        : results;
  }

  Future<List<Booking>> bookingHistory() async {
    final source = store;
    final rows = source == null ? _bookings : await source.history();
    return [
      for (final entry in rows)
        if (entry.booking.slot.index >= 0 &&
            entry.booking.slot.index < bookingStartTimes.length)
          entry.booking,
    ];
  }

  Future<List<CourseSection>>? liveCoursesFor(BookingAsset asset) =>
      asset.capacity > 0 && role == UserRole.teacher ? store?.courses() : null;

  Future<bool> submit(
    BookingSlot slot,
    BookingAsset asset, {
    required CourseSection? section,
    required int? studentCount,
  }) async {
    final source = store;
    if (source == null) {
      return register(slot, asset, section, studentCount: studentCount);
    }
    await source.create(
      slot,
      asset,
      section: section,
      studentCount: studentCount,
    );
    return true;
  }

  Future<bool> cancelBooking(Booking booking, String? id) async {
    if (id != null) {
      await store!.cancel(id);
      return true;
    }
    final index = _bookings.indexWhere((entry) => entry.booking == booking);
    return index >= 0 && cancel(index);
  }

  List<int> indicesFor(DateTime? date, {bool cancelledLast = false}) {
    final indices = <int>[];
    final cancelled = <int>[];
    for (var index = _bookings.length - 1; index >= 0; index--) {
      final booking = bookingAt(index);
      if (date != null && booking.slot.date != date) continue;
      final target = cancelledLast && booking.status == BookingStatus.cancelled
          ? cancelled
          : indices;
      target.add(index);
    }
    return indices..addAll(cancelled);
  }

  bool hasApprovedSchedule(DateTime day) => _bookings.any(
    (entry) =>
        entry.booking.slot.date == day &&
        entry.booking.status == BookingStatus.approved,
  );

  SlotStatus statusFor(DateTime date, BookingAsset asset, int index) {
    final slot = (date: date, asset: asset.bookingKey, index: index);
    if (_bookings.any(
      (entry) => entry.booking.slot == slot && entry.booking.status.holdsSlot,
    )) {
      return SlotStatus.mine;
    }
    final status = asset.slots[index];
    if (store != null &&
        status != SlotStatus.maintenance &&
        busy.contains(slot)) {
      return SlotStatus.booked;
    }
    return date == today || status == SlotStatus.maintenance
        ? status
        : SlotStatus.free;
  }

  bool hasStudentRoomBooking(
    DateTime date,
    int index, {
    Iterable<Booking>? bookings,
  }) =>
      role == UserRole.student &&
      (bookings ?? _bookings.map((entry) => entry.booking)).any((booking) {
        return booking.asset.capacity > 0 &&
            booking.status.holdsSlot &&
            booking.slot.date == date &&
            booking.slot.index == index;
      });

  Future<List<({BookingSlot slot, BookingAsset asset})>> findAvailableAssets({
    required Future<AssetCatalog> catalog,
    required DateTime date,
    required Iterable<int> shifts,
    required int people,
    required bool isRoom,
    bool Function(BookingAsset)? matches,
  }) async {
    final source = store!;
    final (assets, occupied, history) = await (
      catalog,
      source.busySlots(date),
      source.bookingsOn(date),
    ).wait;
    final own = history.map((entry) => entry.booking);
    final candidates = assetsFor(assets, isRoom: isRoom)
        .where(
          (asset) =>
              (matches?.call(asset) ?? true) &&
              (!isRoom || asset.capacity >= people),
        )
        .toList();
    return [
      for (final index in shifts)
        if (!hasStarted(date, index) &&
            (!isRoom || !hasStudentRoomBooking(date, index, bookings: own)))
          for (final asset in candidates)
            if (asset.slots[index] == SlotStatus.free &&
                !occupied.contains((
                  date: date,
                  asset: asset.bookingKey,
                  index: index,
                )) &&
                !own.any(
                  (booking) =>
                      booking.status.holdsSlot &&
                      booking.slot ==
                          (date: date, asset: asset.bookingKey, index: index),
                ))
              (
                slot: (date: date, asset: asset.bookingKey, index: index),
                asset: asset,
              ),
    ];
  }

  bool register(
    BookingSlot slot,
    BookingAsset asset,
    CourseSection? section, {
    int? studentCount,
  }) {
    if (asset.capacity > 0) {
      if (hasStudentRoomBooking(slot.date, slot.index)) return false;
      if (role == UserRole.student &&
          (studentCount == null ||
              studentCount < minimumStudentCount ||
              studentCount > asset.capacity)) {
        return false;
      }
      if (role == UserRole.teacher &&
          (section == null || asset.name == sampleLibraryRoomName)) {
        return false;
      }
    }
    if (slot.date.isBefore(today) ||
        statusFor(slot.date, asset, slot.index) != SlotStatus.free) {
      return false;
    }
    final booking = (
      slot: slot,
      asset: asset,
      section: section,
      studentCount: studentCount,
      status: BookingStatus.pending,
    );
    _bookings.add((id: null, booking: booking));
    notifyListeners();
    return true;
  }

  bool cancel(int index) {
    final (id: id, booking: booking) = _bookings[index];
    if (booking.status != BookingStatus.pending) return false;
    final cancelled = (
      slot: booking.slot,
      asset: booking.asset,
      section: booking.section,
      studentCount: booking.studentCount,
      status: BookingStatus.cancelled,
    );
    _bookings[index] = (id: id, booking: cancelled);
    notifyListeners();
    return true;
  }
}
