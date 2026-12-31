import 'dart:convert';

import 'package:uth_room_booking/core/network/paged_rows.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

typedef BookingHistorySnapshot = ({
  List<({String id, Booking booking})> entries,
  Map<String, BookingDetails> details,
});

class BookingStore {
  BookingStore(this._client, {this.studentGroups = false});

  final bool studentGroups;
  final _secure = const FlutterSecureStorage();
  int _historyGeneration = 0;
  Future<void> _cacheWrite = Future.value();

  final SupabaseClient _client;
  static const roomStatusTopic = 'uth-mobile-bookings';

  ForegroundRealtimeRefresh watchChanges(
    String topic,
    Future<void> Function() refresh, {
    required bool Function() isVisible,
  }) => ForegroundRealtimeRefresh(
    _client,
    topic,
    event: topic == roomStatusTopic ? 'room_status_changed' : 'changed',
    refresh: refresh,
    pollWhen: isVisible,
    fallbackInterval: const Duration(seconds: 30),
  )..start();

  static String slotsTopic(DateTime day, {required bool isRoom}) =>
      'uth-mobile-booking-slots:${isRoom ? 'rooms' : 'equipment'}:${_dayKey(day)}';

  String? get ownBookingsTopic => switch (_client.auth.currentUser?.id) {
    final String id => 'uth-mobile-booking-owner:$id',
    null => null,
  };

  static DateTime get campusNow =>
      DateTime.now().toUtc().add(const Duration(hours: 7));

  DateTime _campusTime(String value) =>
      DateTime.parse(value).toUtc().add(const Duration(hours: 7));

  DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

  int _index(DateTime time) => bookingStartTimes.indexOf(
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
  );

  static String _dayKey(DateTime day) => day.toIso8601String().split('T').first;

  String _timestamp(DateTime day, String clock) =>
      '${_dayKey(day)}T$clock:00+07:00';

  bool hasStarted(DateTime day, int index) =>
      !DateTime.parse(_timestamp(day, bookingStartTimes[index]))
          .isAfter(DateTime.now());

  static const _bookingFields =
      'id,room_id,equipment_id,start_time,status,student_count,rooms(name,location,capacity),'
      'equipment(name,location),teaching_sections(code,name)';

  String get _fields => studentGroups
      ? '$_bookingFields,user_id,invite_code,expires_at,joined_count,checkin_token,checkin_short_code,linked_room_booking_id'
      : _bookingFields;

  Future<Booking?> bookingById(String id) async {
    final row = await _client
        .from('bookings')
        .select(_fields)
        .eq('id', id)
        .maybeSingle()
        .timeout(const Duration(seconds: 10));
    return row == null ? null : _decode(row).booking;
  }

  String _cacheKey(String owner) =>
      'booking-history-v1:${Uri.parse(_client.rest.url).authority}:$owner';

  Future<List<({String id, Booking booking})>> history() async =>
      (await historySnapshot()).entries;

  Future<BookingHistorySnapshot> historySnapshot() async {
    final owner = _client.auth.currentUser?.id;
    if (owner == null) {
      return (
        entries: <({String id, Booking booking})>[],
        details: <String, BookingDetails>{},
      );
    }
    final generation = ++_historyGeneration;
    final newest = await readPagedRows((cursor, size) {
      var query = _client.from('bookings').select('$_fields,created_at');
      if (!studentGroups) query = query.eq('user_id', owner);
      if (cursor != null) {
        final time = cursor['created_at'];
        final id = cursor['id'];
        query = query.or(
          'created_at.lt.$time,and(created_at.eq.$time,id.lt.$id)',
        );
      }
      return query
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(size);
    });
    final rows = newest.reversed.toList();
    final result = [for (final row in rows) _decode(row)];
    final details = studentGroups
        ? Map<String, BookingDetails>.unmodifiable({
            for (final row in rows) row['id'] as String: _details(row, owner),
          })
        : const <String, BookingDetails>{};
    if (studentGroups &&
        generation == _historyGeneration &&
        _client.auth.currentUser?.id == owner) {
      final encoded = jsonEncode(rows);
      _cacheWrite = _cacheWrite.then((_) async {
        try {
          await _secure.write(key: _cacheKey(owner), value: encoded);
        } catch (_) {
          // Data already loaded remains usable if storage is unavailable.
        }
      });
    }
    return (entries: result, details: details);
  }

  Future<BookingHistorySnapshot?> cachedHistory() async {
    final owner = _client.auth.currentUser?.id;
    if (!studentGroups || owner == null) return null;
    final generation = _historyGeneration;
    try {
      await _cacheWrite;
      final raw = await _secure.read(key: _cacheKey(owner));
      if (raw == null ||
          generation != _historyGeneration ||
          _client.auth.currentUser?.id != owner) {
        return null;
      }
      final rows = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      final result = [for (final row in rows) _decode(row)];
      final details = Map<String, BookingDetails>.unmodifiable({
        for (final row in rows) row['id'] as String: _details(row, owner),
      });
      return (entries: result, details: details);
    } catch (_) {
      return null;
    }
  }

  Future<List<({String id, Booking booking})>> bookingsOn(DateTime day) async {
    final owner = _client.auth.currentUser?.id;
    if (owner == null) return [];
    final nextDay = DateTime(day.year, day.month, day.day + 1);
    final query = _client.from('bookings').select(_fields);
    final rows = await (studentGroups ? query : query.eq('user_id', owner))
        .gte('start_time', _timestamp(day, '00:00'))
        .lt('start_time', _timestamp(nextDay, '00:00'))
        .order('start_time')
        .timeout(const Duration(seconds: 10));
    return [for (final row in rows) _decode(row)];
  }

  Future<List<({String id, Booking booking})>> upcomingBookings() async {
    final owner = _client.auth.currentUser?.id;
    if (owner == null) return [];
    final query = _client.from('bookings').select(_fields);
    final rows = await (studentGroups ? query : query.eq('user_id', owner))
        .gt('start_time', DateTime.now().toUtc().toIso8601String())
        .inFilter('status', [
          if (studentGroups) 'collecting_members',
          'pending',
          'approved',
        ])
        .order('start_time')
        .timeout(const Duration(seconds: 10));
    return [for (final row in rows) _decode(row)];
  }

  BookingDetails _details(Map<String, dynamic> row, String owner) => (
    isLeader: row['user_id'] == owner,
    inviteCode: row['invite_code'] as String?,
    expiresAt: DateTime.tryParse(row['expires_at'] as String? ?? ''),
    joinedCount: row['joined_count'] as int? ?? 0,
    checkinToken: row['checkin_token'] as String?,
    checkinShortCode: row['checkin_short_code'] as String?,
    linkedRoomId: row['linked_room_booking_id'] as String?,
  );

  BookingStatus _status(Map<String, dynamic> row, DateTime day) {
    final raw = row['status'] as String;
    final status = raw == 'collecting_members'
        ? BookingStatus.collectingMembers
        : BookingStatus.values.byName(raw);
    return status.effectiveAt(
      day,
      DateTime.now(),
      expiresAt: DateTime.tryParse(row['expires_at'] as String? ?? ''),
    );
  }

  Future<GroupBookingSettings> groupSettings() async {
    final row = await _client
        .from('booking_settings')
        .select('minimum_students,equipment_policy')
        .eq('singleton', true)
        .single()
        .timeout(const Duration(seconds: 10));
    return (
      minimumStudents: row['minimum_students'] as int,
      approvedOnly: row['equipment_policy'] == 'approved_only',
    );
  }

  Future<Map<String, dynamic>> _bookingRpc(
    String name,
    Map<String, dynamic> params,
  ) async {
    final result = await _client
        .rpc<dynamic>(name, params: params)
        .timeout(const Duration(seconds: 10));
    return Map<String, dynamic>.from(
      result is List ? result.single as Map : result as Map,
    );
  }

  Future<StudentGroup> createStudentGroup(
    BookingSlot slot,
    BookingAsset asset,
    int count,
  ) async {
    final row = await _bookingRpc('create_student_group_booking', {
      'p_room_id': asset.id,
      'p_start_time': _timestamp(slot.date, bookingStartTimes[slot.index]),
      'p_end_time': _timestamp(slot.date, bookingEndTimes[slot.index]),
      'p_student_count': count,
    });
    return (
      id: row['id'] as String,
      booking: (
        slot: slot,
        asset: asset,
        section: null,
        studentCount: row['student_count'] as int,
        status: _status(row, slot.date),
      ),
      details: _details(row, _client.auth.currentUser!.id),
    );
  }

  Future<GroupInvitePreview> previewStudentGroup(String code) async {
    final row = await _bookingRpc('preview_student_group_booking', {
      'p_invite_code': code,
    });
    final start = _campusTime(row['start_time'] as String);
    final slot = _index(start);
    if (slot < 0) throw const FormatException('Invalid booking time');
    return (
      remaining: DateTime.parse(row['expires_at'] as String)
          .difference(DateTime.parse(row['server_now'] as String)),
      location: (row['location'] as String?)?.trim() ?? '',
      joined: row['joined_count'] as int,
      count: row['student_count'] as int,
      room: (row['room_name'] as String).trim(),
      leader: (row['leader_name'] as String).trim(),
      date: _day(start),
      slot: slot,
    );
  }

  Future<String> joinStudentGroup(String code) async {
    final row = await _bookingRpc('join_student_group_booking', {
      'p_invite_code': code,
    });
    return row['id'] as String;
  }

  Future<void> cancelStudentGroup(String id) async {
    await _bookingRpc('cancel_student_group_booking', {'p_booking_id': id});
  }

  Future<void> createLinkedEquipment(String roomId, String equipmentId) async {
    await _bookingRpc('create_linked_equipment_booking', {
      'p_room_booking_id': roomId,
      'p_equipment_id': equipmentId,
    });
  }

  Future<void> cancelLinkedEquipment(String id) async {
    await _bookingRpc('cancel_linked_equipment_booking', {'p_booking_id': id});
  }

  ({String id, Booking booking}) _decode(Map<String, dynamic> row) {
    final room = row['rooms'] as Map<String, dynamic>?;
    final asset = room ?? row['equipment'] as Map<String, dynamic>;
    final course = row['teaching_sections'] as Map<String, dynamic>?;
    final time = _campusTime(row['start_time'] as String);
    final name = asset['name'] as String;
    final assetId = (row['room_id'] ?? row['equipment_id']) as String;
    return (
      id: row['id'] as String,
      booking: (
        slot: (date: _day(time), asset: assetId, index: _index(time)),
        asset: (
          id: assetId,
          name: name,
          detail: asset['location'] as String? ?? '',
          capacity: room?['capacity'] as int? ?? 0,
          slots: const [],
        ),
        section: course == null
            ? null
            : (code: course['code'] as String, name: course['name'] as String),
        studentCount: row['student_count'] as int?,
        status: _status(row, _day(time)),
      ),
    );
  }

  Future<Set<BookingSlot>> busySlots(DateTime day) async {
    final rows = await _client
        .rpc<List<dynamic>>(
          'mobile_busy_booking_slots',
          params: {'day': _dayKey(day)},
        )
        .timeout(const Duration(seconds: 10));
    final slots = <BookingSlot>{};
    for (final row in rows) {
      final assetId = (row['room_id'] ?? row['equipment_id']) as String?;
      final index = _index(_campusTime(row['start_time'] as String));
      if (assetId != null && index >= 0) {
        slots.add((date: day, asset: assetId, index: index));
      }
    }
    return slots;
  }

  Future<List<CourseSection>> courses() async {
    final rows = await _client
        .from('teaching_sections')
        .select('code,name')
        .order('code')
        .timeout(const Duration(seconds: 10));
    return [
      for (final row in rows)
        (code: row['code'] as String, name: row['name'] as String),
    ];
  }

  Future<void> create(
    BookingSlot slot,
    BookingAsset asset, {
    CourseSection? section,
    int? studentCount,
  }) async {
    final assetId = asset.id;
    if (assetId == null || slot.asset != assetId) {
      throw StateError('Đăng ký thiếu ID tài sản hợp lệ.');
    }
    final sectionId = section == null
        ? null
        : (await _client
              .from('teaching_sections')
              .select('id')
              .eq('code', section.code)
              .single())['id'];
    await _client.from('bookings').insert({
      if (asset.capacity > 0) 'room_id': assetId else 'equipment_id': assetId,
      'start_time': _timestamp(slot.date, bookingStartTimes[slot.index]),
      'end_time': _timestamp(slot.date, bookingEndTimes[slot.index]),
      'student_count': studentCount,
      'teaching_section_id': sectionId,
    });
  }

  Future<void> cancel(String id) async {
    await _client
        .from('bookings')
        .update({'status': 'cancelled'})
        .eq('id', id)
        .eq('status', 'pending')
        .select('id')
        .single();
  }
}
