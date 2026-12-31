import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';

/// Decode the small read-only protocol again on the device. No model-generated
/// text, database identifiers or arbitrary routes are passed to repositories.
abstract final class ChatToolCall {
  static final explicitDate = RegExp(
    r'\b(?:mai|hom nay|bua nay|ngay kia|ngay mot|bua sau)\b|\d\s*(?:/|thang)\s*\d',
  );

  static const _equipment = {
    'headset': 'tai nghe',
    'keyboard': 'bàn phím',
    'mouse': 'chuột',
    'microphone': 'micro',
    'socket': 'ổ cắm',
    'projector': 'máy chiếu',
    'speaker': 'loa',
  };

  static bool _validDay(String value) =>
      value.length == 10 &&
      value.startsWith('20') &&
      DateTime.tryParse(value)?.toIso8601String().split('T').first == value;

  static ChatMessage? decode(
    Map data,
    UserRole role,
    ChatMessage original, {
    bool planned = false,
  }) {
    if (data['intent'] != 'tool_call') return null;
    final name = data['name'];
    final args = data['args'];
    if (args is! Map) return null;
    bool only(Set<String> keys) => args.keys.every(keys.contains);
    if (role == UserRole.technician) {
      if (name != 'get_technician_tasks' ||
          args.isEmpty ||
          !only({'status', 'urgent', 'room', 'date'})) {
        return null;
      }
      const states = {
        'pending': 'chờ nhận',
        'active': 'đang xử lý',
        'completed': 'đã hoàn tất',
        'unfinished': 'chưa hoàn thành',
      };
      final room = args['room'];
      if (args.containsKey('room') &&
          (room is! String ||
              !RegExp(r'^(H|I|KR|DM)\d{2,4}$').hasMatch(room))) {
        return null;
      }
      if (args.containsKey('status') && !states.containsKey(args['status'])) {
        return null;
      }
      if (args.containsKey('urgent') && args['urgent'] is! bool) return null;
      final created = args['date'];
      if (args.containsKey('date') &&
          (created is! String || !_validDay(created))) {
        return null;
      }
      final normalized = normalizeBookingQuestion(original.text).split(' ');
      final now = BookingStore.campusNow;
      final yesterday =
          normalized.contains('hom') && normalized.contains('qua');
      final unfinished =
          normalized.contains('chua') && normalized.contains('hoan');
      return ChatMessage(
        [
          'Công việc',
          ?states[args['status']],
          if (args['urgent'] case final bool urgent)
            urgent ? 'gấp' : 'không gấp',
          if (room != null) '$room',
        ].join(' '),
        toolTasks: (
          status: unfinished && args['status'] == 'completed'
              ? 'unfinished'
              : args['status'] as String?,
          urgent: args['urgent'] as bool?,
          room: room as String?,
          createdOn: yesterday
              ? DateTime(now.year, now.month, now.day - 1)
              : created == null
              ? null
              : DateTime.parse(created as String),
        ),
      );
    }
    DateTime? date;
    if (args.containsKey('date')) {
      final raw = args['date'];
      if (raw is! String || !RegExp(r'^20\d\d-\d\d-\d\d$').hasMatch(raw)) {
        return null;
      }
      date = DateTime.tryParse(raw);
      if (date == null || date.toIso8601String().split('T').first != raw) {
        return null;
      }
    }
    final text = foldBookingShiftWords(original.text);
    // Reconcile dates in Vietnam time even if the provider guessed another day.
    if (!planned && explicitDate.hasMatch(text)) {
      final now = BookingStore.campusNow;
      date = readBookingDate(text, DateTime(now.year, now.month, now.day));
      if (date == null) return null;
    }
    switch (name) {
      case 'get_my_schedule':
        if (!only({'date'})) return null;
        return ChatMessage(
          date == null
              ? 'Lịch sắp tới'
              : 'Lịch của mình ngày ${date.day}/${date.month}/${date.year}',
        );
      case 'get_booking_status':
        if (!only({'resource'})) return null;
        return switch (args['resource']) {
          'room' => ChatMessage('Trạng thái đơn đặt phòng'),
          'equipment' => ChatMessage('Trạng thái đơn đặt thiết bị'),
          null when args.isEmpty => ChatMessage('Trạng thái đơn đăng ký'),
          _ => null,
        };
      case 'get_my_reports':
        return args.isEmpty ? ChatMessage('Tiến độ báo cáo của mình') : null;
      case 'search_equipment':
      case 'search_available_rooms':
        final equipment = name == 'search_equipment';
        if (!only({
          'date',
          'shifts',
          'reuse',
          if (planned) ...{
            'exclude',
            'offsetDays',
            'onlyFree',
            if (!equipment) ...{'changes', 'rank', 'restorePeople'},
          },
          if (equipment) 'equipment' else ...{'people', 'delta', 'computers'},
        })) {
          return null;
        }
        for (final flag in ['reuse', 'computers']) {
          if (args.containsKey(flag) && args[flag] is! bool) return null;
        }
        final prior = args['reuse'] == true
            ? original.previousRoomSearch ??
                  (planned ? original.recentSearch : null)
            : null;
        if (args['reuse'] == true && prior?.isEquipment != equipment) {
          return null;
        }
        if (args.containsKey('equipment') &&
            !_equipment.containsKey(args['equipment'])) {
          return null;
        }
        // Course codes come from the teacher's message, never from tool args.
        final course = !equipment && role == UserRole.teacher
            ? courseCodeIn(original.text) ?? prior?.courseCode
            : null;
        final changedClass =
            prior?.courseCode != null && prior?.courseCode != course;
        int? people = changedClass ? null : prior?.people;
        if (args.containsKey('restorePeople')) {
          final previous = original.previousPeople;
          if (changedClass ||
              args['restorePeople'] != true ||
              args['reuse'] != true ||
              args.length != 2 ||
              previous == null ||
              previous < 1 ||
              previous > 9999) {
            return null;
          }
          people = previous;
        }
        if (args.containsKey('people')) {
          final count = args['people'];
          if (count is! int || count < 1 || count > 9999) return null;
          people = count;
        }
        if (args.containsKey('delta')) {
          final delta = args['delta'];
          if (people == null ||
              args.containsKey('people') ||
              delta is! int ||
              delta == 0 ||
              delta.abs() > 9999) {
            return null;
          }
          people += delta;
          if (people < 1 || people > 9999) return null;
        }
        if (args.containsKey('changes')) {
          final changes = args['changes'];
          if (people == null ||
              changes is! List ||
              changes.isEmpty ||
              changes.length > 8 ||
              args.containsKey('delta')) {
            return null;
          }
          for (final change in changes) {
            if (change is! int || change == 0 || change.abs() > 9999) {
              return null;
            }
            people = people! + change;
            if (people < 1 || people > 9999) return null;
          }
        }
        if (args.containsKey('rank') &&
            !const {'smallest', 'largest'}.contains(args['rank'])) {
          return null;
        }
        if (args.containsKey('onlyFree') && args['onlyFree'] is! bool) {
          return null;
        }
        if (args.containsKey('offsetDays')) {
          final offset = args['offsetDays'];
          final base = prior?.date;
          if (base == null ||
              date != null ||
              offset is! int ||
              offset == 0 ||
              offset.abs() > 366) {
            return null;
          }
          date = DateTime(base.year, base.month, base.day + offset);
        }
        var shift = prior?.shift;
        var indices = prior?.shiftIndices ?? const <int>[];
        if (args.containsKey('shifts')) {
          final shifts = args['shifts'];
          if (shifts is! List ||
              shifts.isEmpty ||
              shifts.length > 4 ||
              shifts.toSet().length != shifts.length ||
              shifts.any((i) => i is! int || i < 1 || i > 4)) {
            return null;
          }
          final selected = shifts.cast<int>().map((i) => i - 1).toList()
            ..sort();
          shift = switch (selected) {
            [final index] =>
              RoomSearchShift.values[RoomSearchShift.ca1.index + index],
            [0, 1] => RoomSearchShift.morning,
            [2, 3] => RoomSearchShift.afternoon,
            _ => RoomSearchShift.all,
          };
          indices = shift == RoomSearchShift.all && selected.length < 4
              ? selected
              : const [];
        }
        if (!planned &&
            !RegExp(
              r'\bca\s*\d|\d\s*(?:h|gio|:)|\b(?:tru|ngoai|sang va chieu)\b',
            ).hasMatch(text)) {
          if (RegExp(r'\bchieu mai\b').hasMatch(text)) {
            shift = RoomSearchShift.afternoon;
            indices = const [];
          } else if (RegExp(r'\bsang mai\b').hasMatch(text)) {
            shift = RoomSearchShift.morning;
            indices = const [];
          }
        }
        var search = AvailabilitySearch(
          date: date ?? prior?.date,
          shift: shift,
          shiftIndices: indices,
          people: people,
          isEquipment: equipment,
          assetName: _equipment[args['equipment']] ?? prior?.assetName,
          computerRoomsOnly:
              args['computers'] as bool? ?? prior?.computerRoomsOnly ?? false,
          courseCode: course,
        );
        if (args.containsKey('exclude')) {
          final exclude = args['exclude'];
          if (exclude is! List ||
              exclude.isEmpty ||
              exclude.length > 4 ||
              exclude.toSet().length != exclude.length ||
              exclude.any((i) => i is! int || i < 1 || i > 4)) {
            return null;
          }
          final kept =
              (shift == null ? const [0, 1, 2, 3] : search.selectedShifts)
                  .where((i) => !exclude.contains(i + 1))
                  .toList();
          if (kept.isEmpty) return null;
          search = search.withShifts(kept);
        }
        return ChatMessage(
          '',
          toolSearch: search,
          rank: args['rank'] as String?,
        );
      default:
        return null;
    }
  }
}
