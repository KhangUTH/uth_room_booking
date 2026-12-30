import 'package:uth_room_booking/core/text/vietnamese_text.dart';
import 'package:uth_room_booking/features/ai_chat/data/booking_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';

class MockChatRepository extends BookingChatRepository {
  const MockChatRepository({
    required super.loadSchedule,
    super.loadBookingForSlot,
    super.loadScheduleForDate,
    super.loadHistory,
    this.demo = true,
  });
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
    if (!demo) return super.replyTo(message);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final text = foldVietnamese(message.text);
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
    final reply = await super.replyTo(message);
    if (reply.type == ChatReplyType.report) {
      return const ChatReply(
        ChatReplyType.report,
        'Đây là trạng thái báo cáo mẫu.',
      );
    }
    if (reply.type == ChatReplyType.rooms) {
      return const ChatReply(
        ChatReplyType.rooms,
        'Chiều nay có 2 phòng trống trong danh sách mẫu. Phòng A2.03 còn nhiều máy nhất.',
        rooms: rooms,
      );
    }
    return reply;
  }
}
