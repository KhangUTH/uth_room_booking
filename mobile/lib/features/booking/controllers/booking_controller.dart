import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

typedef _BookingEntry = ({String? id, Booking booking});
typedef BookingState = ({
  List<_BookingEntry> entries,
  bool hasHistory,
  Map<String, BookingDetails> details,
  GroupBookingSettings settings,
});

/// Keeps the booking list and slot availability in sync for one app session.
class BookingController extends Cubit<BookingState> {
  static const minimumStudentCount = 10;

  BookingController({
    required this.today,
    required this.role,
    required Iterable<Booking> initialBookings,
    this.store,
    this.initialCatalog,
    this.initialCourses = const [],
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super((
         entries: List<_BookingEntry>.unmodifiable(
           initialBookings.map((booking) => (id: null, booking: booking)),
         ),
         hasHistory: false,
         details: const {},
         settings: (minimumStudents: minimumStudentCount, approvedOnly: true),
       ));

  final DateTime today;
  final UserRole role;
  final BookingStore? store;
  final AssetCatalog? initialCatalog;
  final List<CourseSection> initialCourses;
  final DateTime Function() _clock;
  Timer? _statusTimer;
  List<_BookingEntry> get _bookings => state.entries;
  int _historyRequest = 0;
  Future<GroupBookingSettings>? _settingsRequest;
  DateTime? _settingsLoadedAt;

  Future<void> _refreshSettingsIfNeeded() async {
    final last = _settingsLoadedAt;
    if (_settingsRequest != null ||
        (last != null &&
            _clock().difference(last) < const Duration(minutes: 1))) {
      return;
    }
    try {
      await minimumForGroup();
    } catch (_) {
      // Keep the previous policy. Submission still forces a fresh check.
    }
  }

  bool get hasHistory => state.hasHistory;
  bool get liveGroups =>
      role == UserRole.student && store?.studentGroups == true;
  GroupBookingSettings get groupSettings => state.settings;
  bool hasHoldExpired(DateTime deadline) => !deadline.isAfter(_clock());

  void _setSettings(GroupBookingSettings settings) {
    if (!isClosed && settings != state.settings) {
      emit((
        entries: state.entries,
        hasHistory: state.hasHistory,
        details: state.details,
        settings: settings,
      ));
    }
  }

  BookingDetails? detailsAt(int index) => state.details[savedBookingId(index)];
  StudentGroup? groupById(String id) {
    final entry = _bookings.where((entry) => entry.id == id).firstOrNull;
    final details = state.details[id];
    if (entry == null || details == null || details.inviteCode == null) {
      return null;
    }
    return (id: id, booking: _effectiveBooking(entry), details: details);
  }

  Future<int> minimumForGroup({bool forceRefresh = false}) async {
    if (!liveGroups) return groupSettings.minimumStudents;
    if (forceRefresh) _settingsRequest = null;
    final request = _settingsRequest ??= store!.groupSettings();
    try {
      final settings = await request;
      if (_settingsRequest == request && !isClosed) {
        _settingsLoadedAt = _clock();
        _setSettings(settings);
      }
      return groupSettings.minimumStudents;
    } finally {
      if (_settingsRequest == request) _settingsRequest = null;
    }
  }

  bool canBorrow(StudentGroup group) =>
      group.details.isLeader &&
      (group.booking.status == BookingStatus.approved ||
          (!groupSettings.approvedOnly &&
              group.booking.status == BookingStatus.pending)) &&
      !hasStarted(group.booking.slot.date, group.booking.slot.index);

  Future<String> startStudentGroup(
    BookingSlot slot,
    BookingAsset asset,
    int count, {
    bool Function()? canSubmit,
  }) async {
    final minimum = await minimumForGroup(forceRefresh: true);
    if (isClosed) throw StateError('Booking session closed');
    if (asset.roomUnderMaintenance || canSubmit?.call() == false) {
      throw StateError('Room unavailable');
    }
    if (count < minimum || count > asset.capacity) {
      throw RangeError.range(count, minimum, asset.capacity, 'studentCount');
    }
    final group = await store!.createStudentGroup(slot, asset, count);
    if (!isClosed) {
      _historyRequest++;
      emit((
        entries: List.unmodifiable([
          ..._bookings.where((entry) => entry.id != group.id),
          (id: group.id, booking: group.booking),
        ]),
        hasHistory: hasHistory,
        details: Map.unmodifiable({...state.details, group.id: group.details}),
        settings: state.settings,
      ));
    }
    return group.id;
  }

  bool hasBooking(String id) => _bookings.any((entry) => entry.id == id);

  Future<GroupInvitePreview> previewStudentGroup(String code) {
    if (!liveGroups || isClosed) throw StateError('Inactive student session');
    return store!.previewStudentGroup(code);
  }

  Future<String> joinStudentGroup(String code) async {
    final id = await store!.joinStudentGroup(code);
    try {
      await refreshHistory();
    } catch (_) {
      // The RPC succeeded. Realtime/reconnect refresh will recover the list.
    }
    return id;
  }

  Future<void> restoreCachedHistory() async {
    if (hasHistory || !liveGroups) return;
    final request = _historyRequest;
    final snapshot = await store!.cachedHistory();
    if (snapshot == null ||
        isClosed ||
        hasHistory ||
        request != _historyRequest) {
      return;
    }
    emit((
      entries: List.unmodifiable(snapshot.entries),
      hasHistory: true,
      details: snapshot.details,
      settings: state.settings,
    ));
  }

  Set<BookingSlot> busy = {};

  ({int upcoming, int inUse, int used})? homeCounts() {
    if (store != null && !state.hasHistory) return null;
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
      final booking = _effectiveBooking(entry);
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
    catalog ??= initialCatalog;
    if (!isRoom) return catalog?.equipment ?? const [];
    final rooms = catalog?.rooms ?? const [];
    if (role != UserRole.teacher) return rooms;
    final blockedRooms = catalog?.roomsUnavailableToTeachers ?? const {};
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
    if (liveGroups) unawaited(_refreshSettingsIfNeeded());
    final snapshot = liveGroups
        ? await source.historySnapshot()
        : (
            entries: await source.history(),
            details: const <String, BookingDetails>{},
          );
    if (isClosed || request != _historyRequest) return;
    emit((
      entries: List.unmodifiable(snapshot.entries),
      hasHistory: true,
      details: snapshot.details,
      settings: state.settings,
    ));
  }

  @override
  void onChange(Change<BookingState> change) {
    super.onChange(change);
    _scheduleStatusUpdate(change.nextState);
  }

  void _scheduleStatusUpdate(BookingState snapshot) {
    _statusTimer?.cancel();
    _statusTimer = null;
    if (store == null || isClosed) return;
    final now = _clock();
    DateTime? nextDeadline;
    for (final entry in snapshot.entries) {
      final deadline = entry.booking.status.deadline(
        entry.booking.slot.date,
        expiresAt: snapshot.details[entry.id]?.expiresAt,
      );
      if (deadline != null &&
          deadline.isAfter(now) &&
          (nextDeadline == null || deadline.isBefore(nextDeadline))) {
        nextDeadline = deadline;
      }
    }
    if (nextDeadline == null) return;
    _statusTimer = Timer(nextDeadline.difference(now), () {
      if (isClosed) return;
      // The clock changes independently of Realtime. Notify all listeners even
      // when the server has not yet committed the expiry update.
      emit((
        entries: List.unmodifiable(state.entries),
        hasHistory: state.hasHistory,
        details: state.details,
        settings: state.settings,
      ));
      unawaited(_refreshAfterDeadline());
    });
  }

  Future<void> _refreshAfterDeadline() async {
    try {
      await refreshHistory();
    } catch (_) {
      // Keep the local expired status while offline. Reconnect will refresh it.
    }
  }

  @override
  Future<void> close() {
    _statusTimer?.cancel();
    _historyRequest++;
    return super.close();
  }

  String? savedBookingId(int index) => _bookings[index].id;

  Booking _effectiveBooking(_BookingEntry entry) {
    final booking = entry.booking;
    if (store == null) return booking;
    final status = booking.status.effectiveAt(
      booking.slot.date,
      _clock(),
      expiresAt: state.details[entry.id]?.expiresAt,
    );
    if (status == booking.status) return booking;
    return (
      slot: booking.slot,
      asset: booking.asset,
      section: booking.section,
      studentCount: booking.studentCount,
      status: status,
    );
  }

  Booking bookingAt(int index) => _effectiveBooking(_bookings[index]);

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
          booking.status == BookingStatus.expired ||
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
    if (asset.roomUnderMaintenance) {
      return false;
    }
    final source = store;
    if (source == null) {
      return register(slot, asset, section, studentCount: studentCount);
    }
    if (liveGroups && asset.capacity > 0) {
      if (studentCount == null) return false;
      await startStudentGroup(slot, asset, studentCount);
      return true;
    }
    await source.create(
      slot,
      asset,
      section: section,
      studentCount: studentCount,
    );
    return true;
  }

  Future<void> submitLinkedEquipment(String roomId, BookingAsset asset) async {
    final group = groupById(roomId);
    if (!liveGroups ||
        group == null ||
        !canBorrow(group) ||
        asset.id == null ||
        asset.capacity > 0) {
      throw StateError('Phiếu phòng hoặc thiết bị không hợp lệ.');
    }
    await store!.createLinkedEquipment(roomId, asset.id!);
  }

  Future<bool> cancelBooking(Booking booking, String? id) async {
    if (id != null) {
      final details = state.details[id];
      if (liveGroups && details?.inviteCode != null) {
        await store!.cancelStudentGroup(id);
      } else if (liveGroups && details?.linkedRoomId != null) {
        await store!.cancelLinkedEquipment(id);
      } else {
        await store!.cancel(id);
      }
      if (liveGroups && !isClosed) {
        _historyRequest++;
        emit((
          entries: List.unmodifiable([
            for (final entry in _bookings)
              if (entry.id == id ||
                  (details?.inviteCode != null &&
                      state.details[entry.id]?.linkedRoomId == id &&
                      entry.booking.status.holdsSlot))
                (
                  id: entry.id,
                  booking: (
                    slot: entry.booking.slot,
                    asset: entry.booking.asset,
                    section: entry.booking.section,
                    studentCount: entry.booking.studentCount,
                    status: BookingStatus.cancelled,
                  ),
                )
              else
                entry,
          ]),
          hasHistory: hasHistory,
          details: state.details,
          settings: state.settings,
        ));
      }
      return true;
    }
    final index = _bookings.indexWhere((entry) => entry.booking == booking);
    return index >= 0 && cancel(index);
  }

  List<int> indicesFor(
    DateTime? date, {
    bool cancelledLast = false,
    bool collectingFirst = false,
  }) {
    final collecting = <int>[];
    final indices = <int>[];
    final cancelled = <int>[];
    for (var index = _bookings.length - 1; index >= 0; index--) {
      final booking = bookingAt(index);
      if (date != null && booking.slot.date != date) continue;
      final target = switch (booking.status) {
        BookingStatus.collectingMembers when collectingFirst => collecting,
        BookingStatus.cancelled ||
        BookingStatus.expired when cancelledLast => cancelled,
        _ => indices,
      };
      target.add(index);
    }
    return [...collecting, ...indices, ...cancelled];
  }

  bool hasApprovedSchedule(DateTime day) => _bookings.any(
    (entry) =>
        entry.booking.slot.date == day &&
        entry.booking.status == BookingStatus.approved,
  );

  SlotStatus statusFor(DateTime date, BookingAsset asset, int index) {
    if (asset.capacity > 0 && asset.slots[index] == SlotStatus.maintenance) {
      return SlotStatus.maintenance;
    }
    final slot = (date: date, asset: asset.bookingKey, index: index);
    if (_bookings.any(
      (entry) =>
          entry.booking.slot == slot &&
          _effectiveBooking(entry).status.holdsSlot,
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
      (bookings ?? _bookings.map(_effectiveBooking)).any((booking) {
        return booking.asset.capacity > 0 &&
            booking.status.holdsSlot &&
            booking.slot.date == date &&
            booking.slot.index == index;
      });

  Future<
    ({
      List<({BookingSlot slot, BookingAsset asset})> assets,
      List<int> conflictingShifts,
    })
  >
  findAvailableAssets({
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
    final activeShifts = shifts
        .where((index) => !hasStarted(date, index))
        .toList();
    final conflicts = [
      if (isRoom)
        for (final index in activeShifts)
          if (hasStudentRoomBooking(date, index, bookings: own)) index,
    ];
    final candidates = assetsFor(assets, isRoom: isRoom)
        .where(
          (asset) =>
              (matches?.call(asset) ?? true) &&
              (!isRoom || asset.capacity >= people),
        )
        .toList();
    return (
      assets: [
        for (final index in activeShifts)
          if (!conflicts.contains(index))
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
      ],
      conflictingShifts: conflicts,
    );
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
              studentCount < groupSettings.minimumStudents ||
              studentCount > asset.capacity)) {
        return false;
      }
      if (role == UserRole.teacher &&
          (section == null ||
              (initialCatalog?.roomsUnavailableToTeachers.contains(
                    asset.bookingKey,
                  ) ??
                  false))) {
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
    emit((
      entries: List.unmodifiable([..._bookings, (id: null, booking: booking)]),
      hasHistory: hasHistory,
      details: state.details,
      settings: state.settings,
    ));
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
    final updated = [..._bookings]..[index] = (id: id, booking: cancelled);
    emit((
      entries: List.unmodifiable(updated),
      hasHistory: hasHistory,
      details: state.details,
      settings: state.settings,
    ));
    return true;
  }
}
