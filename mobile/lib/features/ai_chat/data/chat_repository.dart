import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';

abstract interface class ChatRepository {
  Future<ChatReply> replyTo(ChatMessage message);
}
