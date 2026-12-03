import '../../auth/models/user_role.dart';
import '../../booking/controllers/booking_controller.dart';
import '../../booking/data/asset_catalog.dart';
import '../../booking/data/booking_store.dart';
import '../../booking/models/booking.dart';
import '../models/chat_message.dart';
import 'chat_repository.dart';

class RoomAvailabilityChatRepository implements ChatRepository {
  const RoomAvailabilityChatRepository(
    this.local,
    this.bookings,
    this.loadCatalog,
  );

  final ChatRepository local;
  final BookingController bookings;
  final Future<AssetCatalog> Function() loadCatalog;

  static final _followUp = RegExp(
    r'^(?:(?:bạn hãy|hãy|thế|vậy|còn|đổi sang|chuyển sang)\s+){0,2}'
    r'(?:(?:mình|tôi|em)\s+)?(?:muốn\s+)?(?:(?:xem|chọn|đổi sang)\s+)?'
    r'(?:ca\s*\d|(?:(?:buổi|ca)\s+)?(?:sáng|trưa|chiều)|ngày|mai|thứ|chủ nhật|\d+\s*(?:người|bạn))',
  );
  static final _unfinishedRequest = RegExp(
    r'^(?:(?:mình|tôi|em)\s+)?muốn(?:\s+(?:xem|chọn))?[?.!… ]*$',
  );
  static final _otherTopic = RegExp(
    r'lịch|báo cáo|thiết bị|công việc|trường|(?:mình|tôi) có ca',
  );
  static final _directAvailability = RegExp(
    r'(?:^|\s)còn (?:có )?(?:phòng(?: máy)?|máy)(?:\s+(?:nào|không|trống))*[?.! ]*$|'
    r'^phòng máy nào còn trống[?.! ]*$',
  );

  static bool _isFollowUp(ChatMessage message, String text) =>
      message.previousRoomSearch != null &&
      (_followUp.hasMatch(text) || _unfinishedRequest.hasMatch(text)) &&
      !_otherTopic.hasMatch(text);

  static bool canAnswerDirectly(ChatMessage message) {
    final text = message.text.trim().toLowerCase();
    return _isFollowUp(message, text) ||
        (_directAvailability.hasMatch(text) && !_otherTopic.hasMatch(text));
  }

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (message.image != null || message.asksExplicitScheduleDate) {
      return local.replyTo(message);
    }
    final text = message.text.trim().toLowerCase();
    final previous = message.previousRoomSearch;
    final followUp = _isFollowUp(message, text);
    final wantsRoom =
        (_directAvailability.hasMatch(text) && !_otherTopic.hasMatch(text)) ||
        (text.contains('phòng') &&
            RegExp(
              r'trống|còn phòng|phòng nào (?:dùng|đặt|sử dụng) được|còn chỗ|phòng nào phù hợp|tìm phòng|'
              r'(?:muốn|cần)\s+(?:đặt|đăng ký)\s+(?:(?:một|1)\s+)?phòng',
            ).hasMatch(text));
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    if (previous != null && _unfinishedRequest.hasMatch(text)) {
      return clarify(previous);
    }
    final suggested = message.roomSearch;
    if (suggested == null && !wantsRoom && !followUp) {
      final reply = await local.replyTo(message);
      if (reply.type != ChatReplyType.rooms &&
          reply.type != ChatReplyType.booking &&
          !(text.contains('phòng') &&
              reply.type == ChatReplyType.schedule &&
              !RegExp(r'đã đặt|của mình|của tôi|đăng ký').hasMatch(text))) {
        return reply;
      }
    }

    final mentionsDay = RegExp(
      r'ngày\s*(?:\d|mùng|mồng|mai|kia|mốt|hôm sau|kế tiếp|tiếp theo|sau|trước)|'
      r'\bmai\b|\bnay\b|thứ|chủ nhật|tuần|tháng|\d\s*/\s*\d',
    ).hasMatch(text);
    final activeSearch = followUp || message.reusePreviousRoomSearch
        ? previous
        : null;
    final ca = RegExp(r'\bca\s*(\d+)\b').firstMatch(text);
    final index = int.tryParse(ca?.group(1) ?? '') ?? 0;
    final shift = switch (text) {
      _ when ca != null && index >= 1 && index <= 4 =>
        RoomSearchShift.values[RoomSearchShift.ca1.index + index - 1],
      _
          when ca != null ||
              RegExp(r'buổi tối|tối nay|\d\s*(?:h\b|giờ)').hasMatch(text) =>
        null,
      _ when text.contains('cả ngày') || text.contains('mọi ca') =>
        RoomSearchShift.all,
      _ when text.contains('sáng') && !text.contains('chiều') =>
        RoomSearchShift.morning,
      _ when text.contains('trưa') => RoomSearchShift.ca3,
      _ when text.contains('chiều') && !text.contains('sáng') =>
        RoomSearchShift.afternoon,
      _ => null,
    };
    final count = RegExp(r'(\d+)\s*(?:người|bạn|sinh viên|sv)\b')
        .firstMatch(text);
    return _search((
      date: mentionsDay
          ? readBookingDate(text, today) ??
                suggested?.date ??
                activeSearch?.date
          : activeSearch?.date ?? suggested?.date,
      shift:
          (ca != null && (index < 1 || index > 4)) ||
              RegExp(r'\bca\s+chưa\b').hasMatch(text)
          ? null
          : shift ?? suggested?.shift ?? activeSearch?.shift,
      people: count == null
          ? suggested?.people ?? activeSearch?.people
          : int.tryParse(count.group(1)!),
    ), today);
  }

  Future<ChatReply> _search(RoomSearch query, DateTime today) async {
    final (:date, :shift, :people) = query;
    final student = bookings.role == UserRole.student;
    final minimum = BookingController.minimumStudentCount;
    if (people != null && people < (student ? minimum : 1)) {
      return ChatReply(
        ChatReplyType.text,
        student
            ? 'Sinh viên cần ít nhất $minimum người để đăng ký phòng máy.'
            : 'Bạn cho mình số người lớn hơn 0 nhé.',
        roomSearch: query,
      );
    }
    if (date != null && date.isBefore(today)) {
      return ChatReply(
        ChatReplyType.text,
        'Ngày đó đã qua. Bạn muốn tìm phòng cho ngày nào khác?',
        roomSearch: query,
      );
    }
    if (date == null || shift == null) {
      return clarify(query);
    }
    final shifts = switch (shift) {
      RoomSearchShift.all => [0, 1, 2, 3],
      RoomSearchShift.morning => [0, 1],
      RoomSearchShift.afternoon => [3],
      _ => [shift.index - RoomSearchShift.ca1.index],
    };
    if (shifts.every((index) => bookings.hasStarted(date, index))) {
      return ChatReply(
        ChatReplyType.text,
        'Ca bạn chọn đã bắt đầu hoặc đã qua. Bạn muốn xem ca khác không?',
        roomSearch: query,
      );
    }
    try {
      final results = await bookings.findAvailableRooms(
        catalog: loadCatalog(),
        date: date,
        shifts: shifts,
        people: people ?? (student ? minimum : 1),
      );
      final tomorrow = DateTime(today.year, today.month, today.day + 1);
      final day = date == today
          ? 'hôm nay'
          : date == tomorrow
          ? 'ngày mai'
          : 'ngày ${date.day}/${date.month}/${date.year}';
      final when = switch (shift) {
        RoomSearchShift.all => day,
        RoomSearchShift.morning =>
          date == today
              ? 'sáng nay'
              : date == tomorrow
              ? 'sáng mai'
              : 'sáng $day',
        RoomSearchShift.afternoon =>
          date == today
              ? 'chiều nay'
              : date == tomorrow
              ? 'chiều mai'
              : 'chiều $day',
        _ => 'ca ${shifts.single + 1} $day',
      };
      final opening = '${when[0].toUpperCase()}${when.substring(1)}';
      final group = people == null ? '' : ' cho nhóm $people người';
      return ChatReply(
        results.isEmpty ? ChatReplyType.text : ChatReplyType.availableRooms,
        results.isEmpty
            ? '$opening chưa có phòng trống phù hợp$group.'
            : '$opening có ${results.length} lựa chọn$group.',
        availableRooms: results,
        roomSearch: query,
      );
    } catch (_) {
      return ChatReply(
        ChatReplyType.error,
        'Mình chưa tải được lịch phòng.',
        roomSearch: query,
      );
    }
  }

  static ChatReply clarify(RoomSearch query) =>
      ChatReply(ChatReplyType.unknown, switch ((query.date, query.shift)) {
        (null, null) => 'Bạn muốn tìm phòng ngày nào và ca mấy?',
        (null, _) => 'Bạn muốn tìm phòng ngày nào?',
        (_, null) => 'Bạn muốn xem ca sáng, trưa, chiều hay cả ngày?',
        _ => 'Bạn muốn đổi ngày, ca hay số người?',
      }, roomSearch: query);
}
