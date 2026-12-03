import '../../technician/models/task_filter.dart';
import '../../technician/models/technician_task.dart';
import '../models/chat_message.dart';
import '../models/booking_asset_mention.dart';
import 'chat_repository.dart';

class TechnicianChatRepository implements ChatRepository {
  const TechnicianChatRepository({required this.loadJobs});

  final Future<List<TechnicianTask>> Function() loadJobs;

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (message.image != null) {
      return const ChatReply(
        ChatReplyType.text,
        'Bạn có thể mở mục Công việc để xem ảnh và chi tiết sự cố.',
      );
    }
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
    );
  }
}
