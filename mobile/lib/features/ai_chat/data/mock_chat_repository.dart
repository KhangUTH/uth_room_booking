import '../../../core/text/vietnamese_text.dart';
import '../../booking/models/booking.dart';
import '../../booking/data/booking_store.dart';
import '../models/chat_message.dart';
import 'booking_status_chat_reply.dart';
import 'chat_repository.dart';

class MockChatRepository implements ChatRepository {
  const MockChatRepository({
    required this.loadSchedule,
    this.loadBookingForSlot,
    this.loadScheduleForDate,
    this.loadHistory,
    this.demo = true,
  });

  final Future<List<Booking>> Function(ScheduleQuestion) loadSchedule;
  final Future<Booking?> Function(BookingSlot)? loadBookingForSlot;
  final Future<List<Booking>> Function(DateTime)? loadScheduleForDate;
  final Future<List<Booking>> Function()? loadHistory;
  final bool demo;

  static const rooms = <ChatRoom>[
    (
      name: 'Phòng A2.03',
      shift: 'Ca chiều',
      time: '13:00 – 16:30',
      capacity: 40,
      available: 24,
    ),
    (
      name: 'Phòng B1.07',
      shift: 'Ca chiều',
      time: '13:00 – 16:30',
      capacity: 40,
      available: 18,
    ),
  ];

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (demo) await Future<void>.delayed(const Duration(milliseconds: 800));
    final text = foldVietnamese(message.text);
    if (message.previousSchedule case final previous?
        when message.asksPreviousScheduleLocation) {
      final bookings = previous.bookings;
      final answer = switch (bookings.length) {
        0 => 'Mình chưa tìm thấy ca nào để xem địa điểm.',
        1 =>
          bookings.single.asset.detail.trim().isEmpty
              ? 'Ca đó dùng ${bookings.single.asset.name}. Mình chưa có thông tin vị trí cụ thể.'
              : 'Ca đó dùng ${bookings.single.asset.name} tại ${bookings.single.asset.detail}.',
        _ => 'Có vài ca trong kết quả trên. Bạn muốn xem địa điểm của ca nào?',
      };
      return ChatReply(ChatReplyType.text, answer, retainsContext: true);
    }
    if (demo && text.contains('so sanh 2 phong')) {
      return ChatReply(
        ChatReplyType.text,
        '${rooms.first.name} còn ${rooms.first.available} máy, '
        'còn ${rooms.last.name} có ${rooms.last.available} máy trong cùng ca mẫu.',
      );
    }
    var selectedRoom = message.room;
    if (selectedRoom == null && text.contains('dat phong')) {
      selectedRoom = rooms
          .where(
            (room) => text.contains(
              foldVietnamese(room.name).replaceFirst('phong ', ''),
            ),
          )
          .firstOrNull;
    }
    if (demo && selectedRoom != null) {
      return ChatReply(
        ChatReplyType.booking,
        'Bạn kiểm tra lại ca mẫu trước khi xác nhận nhé.',
        room: selectedRoom,
        rooms: rooms,
      );
    }
    final asksApproval = RegExp(r'\b(?:trang thai|sao roi|duyet|tu choi)\b')
        .hasMatch(text);
    if (message.asksBookingStatus || message.answersBookingSelection) {
      return answerBookingStatus(
        message,
        loadSchedule: loadSchedule,
        loadHistory: loadHistory,
        loadBookingForSlot: loadBookingForSlot,
      );
    }
    if (message.asksPersonalSchedule ||
        message.asksExplicitScheduleDate ||
        message.asksPreviousScheduleDay ||
        message.asksPreviousScheduleShift) {
      final reply = await _schedule(message, text);
      if (reply != null) return reply;
    }
    if (asksApproval && RegExp(r'bao cao|su co').hasMatch(text)) {
      if (!demo) {
        return const ChatReply(
          ChatReplyType.report,
          'Mở Báo cáo để xem tiến độ các sự cố bạn đã gửi.',
        );
      }
      return const ChatReply(
        ChatReplyType.report,
        'Đây là trạng thái báo cáo mẫu.',
      );
    }
    if (message.image != null ||
        RegExp(r'\b(?:su co|bao loi|gui bao cao)\b').hasMatch(text) ||
        RegExp(r'\b(?:hu|hong|bi loi)\b', unicode: true).hasMatch(text)) {
      return const ChatReply(
        ChatReplyType.incident,
        'Bạn kiểm tra mô tả và chọn phòng hoặc thiết bị trong form báo cáo.',
      );
    }
    if (text.contains('phong trong') ||
        text.contains('phong nao') ||
        text.contains('con trong') ||
        text.contains('dat phong')) {
      if (!demo) {
        return const ChatReply(
          ChatReplyType.rooms,
          'Chọn ngày và ca trong Lịch để xem phòng còn trống.',
        );
      }
      return const ChatReply(
        ChatReplyType.rooms,
        'Chiều nay có 2 phòng trống trong danh sách mẫu. Phòng A2.03 còn nhiều máy nhất.',
        rooms: rooms,
      );
    }
    if (text.contains('thiet bi')) {
      return const ChatReply(
        ChatReplyType.text,
        'Vào Lịch → Thiết bị để chọn ngày, ca và thiết bị cần sử dụng.',
      );
    }
    return const ChatReply(
      ChatReplyType.unknown,
      'Mình chưa rõ ý bạn. Bạn nói thêm một chút nhé.',
    );
  }

  Future<ChatReply?> _schedule(ChatMessage message, String text) async {
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    final shift = message.requestedScheduleShift;
    final requestedDate = readBookingDate(text, today);
    if (message.asksPreviousScheduleShift ||
        (shift != null && requestedDate != null)) {
      final previous = message.previousSchedule;
      final dates = previous?.bookings
          .map((booking) => booking.slot.date)
          .toSet();
      final date =
          requestedDate ??
          previous?.scheduleDay ??
          (dates?.length == 1 ? dates!.single : null);
      if (date == null) {
        return ChatReply(
          ChatReplyType.unknown,
          'Bạn muốn xem ca ${shift! + 1} của ngày nào?',
          retainsContext: true,
        );
      }
      final rows =
          await (loadScheduleForDate?.call(date) ??
              (requestedDate == null
                  ? Future.value(previous?.bookings ?? const <Booking>[])
                  : loadSchedule(
                      ScheduleQuestion.fromMessage(text) ??
                          ScheduleQuestion.today,
                    )));
      final bookings = rows
          .where(
            (booking) =>
                booking.slot.date == date && booking.slot.index == shift,
          )
          .toList();
      final when = date == today
          ? 'hôm nay'
          : date == DateTime(today.year, today.month, today.day + 1)
          ? 'ngày mai'
          : 'ngày ${date.day}/${date.month}/${date.year}';
      return ChatReply(
        ChatReplyType.schedule,
        bookings.isEmpty
            ? 'Bạn chưa có đăng ký nào ở ca ${shift! + 1} $when.'
            : 'Bạn có ${bookings.length} đăng ký ở ca ${shift! + 1} $when.',
        bookings: bookings,
        scheduleDay: date,
      );
    }
    if ((message.asksExplicitScheduleDate ||
            (message.asksPersonalSchedule && message.mentionsCalendarDate)) &&
        loadScheduleForDate != null) {
      final date = requestedDate;
      if (date == null) {
        return const ChatReply(
          ChatReplyType.unknown,
          'Ngày bạn nhập chưa hợp lệ. Bạn cho mình ngày theo dạng ngày/tháng/năm nhé.',
          retainsContext: true,
        );
      }
      final bookings = await loadScheduleForDate!(date);
      final day = '${date.day}/${date.month}/${date.year}';
      return ChatReply(
        ChatReplyType.schedule,
        bookings.isEmpty
            ? 'Bạn chưa có đăng ký nào ngày $day.'
            : 'Bạn có ${bookings.length} ca đăng ký ngày $day.',
        bookings: bookings,
        scheduleDay: date,
      );
    }
    final question =
        ScheduleQuestion.fromMessage(text) ??
        (message.asksPersonalSchedule ? ScheduleQuestion.next : null);
    if (question != null) {
      final bookings = await loadSchedule(question);
      final when = switch (question) {
        ScheduleQuestion.today => 'hôm nay',
        ScheduleQuestion.tomorrow => 'ngày mai',
        ScheduleQuestion.dayAfterTomorrow => 'ngày mốt',
        ScheduleQuestion.next => 'sắp tới',
        _ => 'gần đây',
      };
      return ChatReply(
        ChatReplyType.schedule,
        switch (bookings.length) {
          0 => 'Bạn chưa có đăng ký nào $when.',
          1 when question == ScheduleQuestion.next =>
            'Đây là ca đăng ký gần nhất sắp tới của bạn.',
          1 => 'Bạn có một ca đăng ký $when.',
          _ => 'Bạn có ${bookings.length} ca đăng ký $when.',
        },
        bookings: bookings,
        scheduleDay: requestedDate,
      );
    }
    return null;
  }
}
