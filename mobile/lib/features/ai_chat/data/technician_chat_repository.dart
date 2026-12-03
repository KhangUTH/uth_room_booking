import '../../technician/models/task_filter.dart';
import '../../technician/models/technician_task.dart';
import '../models/chat_message.dart';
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
    final question = message.text.toLowerCase();
    final filter = switch (question) {
      _ when question.contains('gấp') || question.contains('khẩn') =>
        TaskFilter.urgent,
      _ when question.contains('chờ nhận') || question.contains('chưa nhận') =>
        TaskFilter.pending,
      _ when question.contains('đang xử lý') || question.contains('đang sửa') =>
        TaskFilter.active,
      _ when question.contains('hoàn tất') || question.contains('hoàn thành') =>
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
