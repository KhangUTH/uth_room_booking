import '../../booking/models/booking.dart';
import '../../booking/data/booking_store.dart';
import '../models/chat_message.dart';
import 'chat_repository.dart';

class MockChatRepository implements ChatRepository {
  const MockChatRepository({
    required this.loadSchedule,
    this.loadBookingForSlot,
    this.loadScheduleForDate,
    this.demo = true,
  });

  final Future<List<Booking>> Function(ScheduleQuestion) loadSchedule;
  final Future<Booking?> Function(BookingSlot)? loadBookingForSlot;
  final Future<List<Booking>> Function(DateTime)? loadScheduleForDate;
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
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final text = message.text.toLowerCase();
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
      return ChatReply(ChatReplyType.text, answer);
    }
    if (demo && text.contains('so sánh 2 phòng')) {
      return ChatReply(
        ChatReplyType.text,
        '${rooms.first.name} còn ${rooms.first.available} máy, '
        'còn ${rooms.last.name} có ${rooms.last.available} máy trong cùng ca mẫu.',
      );
    }
    var selectedRoom = message.room;
    if (selectedRoom == null && text.contains('đặt phòng')) {
      selectedRoom = rooms
          .where(
            (room) => text.contains(
              room.name.toLowerCase().replaceFirst('phòng ', ''),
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
    final asksApproval = RegExp(r'trạng thái|sao rồi|duyệt|từ chối')
        .hasMatch(text);
    final mentionsBooking = RegExp(r'đăng ký|đặt phòng|đặt thiết bị|\blịch\b')
        .hasMatch(text);
    if (message.image == null &&
        asksApproval &&
        (mentionsBooking ||
            message.afterSchedule ||
            text.contains('admin duyệt')) &&
        !RegExp(r'báo cáo|sự cố').hasMatch(text)) {
      final question = text.contains('thiết bị')
          ? ScheduleQuestion.latestEquipment
          : text.contains('phòng')
          ? ScheduleQuestion.latestRoom
          : ScheduleQuestion.latest;
      final previous = message.previousSchedule?.bookings;
      final referringBack =
          previous != null &&
          (RegExp(r'(?:đơn|ca|lịch) (?:đó|này)').hasMatch(text) ||
              !mentionsBooking);
      if (referringBack && previous.length > 1) {
        return const ChatReply(
          ChatReplyType.text,
          'Có nhiều đăng ký trong kết quả vừa rồi. Bạn cho mình biết đăng ký phòng hay thiết bị, hoặc mở Lịch → Của tôi để xem đúng đơn nhé.',
        );
      }
      final target = referringBack ? previous.singleOrNull : null;
      final bookings = target != null && loadBookingForSlot != null
          ? [?await loadBookingForSlot!(target.slot)]
          : await loadSchedule(question);
      final latest = bookings.firstOrNull;
      final status = switch (latest?.status) {
        BookingStatus.pending => 'đang chờ duyệt',
        BookingStatus.approved => 'đã được duyệt',
        BookingStatus.rejected => 'đã bị từ chối',
        BookingStatus.cancelled => 'đã bị hủy',
        BookingStatus.completed => 'đã hoàn tất',
        null => null,
      };
      return ChatReply(
        ChatReplyType.schedule,
        status == null
            ? 'Mình chưa tìm thấy đăng ký nào phù hợp của bạn.'
            : target == null
            ? 'Đăng ký gần nhất của bạn $status.'
            : 'Đăng ký bạn vừa hỏi $status.',
        bookings: bookings,
      );
    }
    if (asksApproval && RegExp(r'báo cáo|sự cố').hasMatch(text)) {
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
        text.contains('sự cố') ||
        RegExp(
          r'(?<![\p{L}\p{N}])(?:hư|hỏng)(?![\p{L}\p{N}])',
          unicode: true,
        ).hasMatch(text)) {
      return const ChatReply(
        ChatReplyType.incident,
        'Bạn kiểm tra mô tả và chọn phòng hoặc thiết bị trong form báo cáo.',
      );
    }
    if (text.contains('phòng trống') ||
        text.contains('phòng nào') ||
        text.contains('còn trống') ||
        text.contains('đặt phòng')) {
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
    if (message.asksExplicitScheduleDate && loadScheduleForDate != null) {
      final now = BookingStore.campusNow;
      final date = readBookingDate(
        text,
        DateTime(now.year, now.month, now.day),
      );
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
      );
    }
    final question =
        ScheduleQuestion.fromMessage(text) ??
        (text.contains('lịch của tôi') ? ScheduleQuestion.next : null);
    if (question != null) {
      final bookings = await loadSchedule(question);
      final when = switch (question) {
        ScheduleQuestion.today => 'hôm nay',
        ScheduleQuestion.tomorrow => 'ngày mai',
        ScheduleQuestion.dayAfterTomorrow => 'ngày mốt',
        ScheduleQuestion.next => 'sắp tới',
        _ => 'gần đây',
      };
      return ChatReply(ChatReplyType.schedule, switch (bookings.length) {
        0 => 'Bạn chưa có đăng ký nào $when.',
        1 when question == ScheduleQuestion.next =>
          'Đây là ca đăng ký gần nhất sắp tới của bạn.',
        1 => 'Bạn có một ca đăng ký $when.',
        _ => 'Bạn có ${bookings.length} ca đăng ký $when.',
      }, bookings: bookings);
    }
    if (text.contains('thiết bị')) {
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
}
