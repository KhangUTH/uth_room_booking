import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/technician/models/task_filter.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

class TechnicianChatRepository implements ChatRepository {
  const TechnicianChatRepository({required this.loadJobs});

  final Future<List<TechnicianTask>> Function() loadJobs;

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    final question = normalizeBookingQuestion(message.text);
    final filter = switch (question) {
      _ when RegExp(r'\b(?:gap|khan|uu tien)\b').hasMatch(question) =>
        TaskFilter.urgent,
      _
          when RegExp(r'\b(?:cho nhan|chua nhan|can nhan|chua ai nhan)\b')
              .hasMatch(question) =>
        TaskFilter.pending,
      _
          when RegExp(r'\b(?:dang xu ly|dang sua|dang lam|da nhan)\b')
              .hasMatch(question) =>
        TaskFilter.active,
      _
          when RegExp(
            r'\b(?:hoan tat|hoan thanh|da xong|da sua xong|da xu ly)\b',
          ).hasMatch(question) =>
        TaskFilter.completed,
      _ => null,
    };
    if (filter == null) {
      return const ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn xem việc gấp, chờ nhận, đang xử lý hay đã hoàn tất?',
      );
    }

    final jobs = (await loadJobs()).where(filter.matches).toList();
    final description = switch (filter) {
      TaskFilter.urgent => 'việc cần xử lý gấp',
      TaskFilter.pending => 'việc đang chờ nhận',
      TaskFilter.active => 'việc đang xử lý',
      TaskFilter.completed => 'việc đã hoàn tất',
    };
    return ChatReply(
      ChatReplyType.text,
      [
        if (jobs.isEmpty)
          'Hiện chưa có $description.'
        else
          'Có ${jobs.length} $description.',
        for (final (index, job) in jobs.take(5).indexed)
          '${index + 1}. ${job.title}${job.location.isEmpty ? '' : ' · ${job.location}'}',
        if (jobs.length > 5) '\nMở tab Công việc để xem tất cả.',
      ].join('\n'),
      jobs: jobs.take(5).toList(),
    );
  }
}
