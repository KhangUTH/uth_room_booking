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
    final request = message.toolTasks;
    final normal = request == null
        ? RegExp(r'\b(?:khong gap|khong khan|binh thuong)\b').hasMatch(question)
        : request.urgent == false;
    final urgent = request == null
        ? !normal && RegExp(r'\b(?:gap|khan|uu tien)\b').hasMatch(question)
        : request.urgent == true;
    final room = request == null
        ? (RegExp(r'\b(?:h|i|kr|dm)\d{2,4}\b').firstMatch(question)?[0])
        : request.room?.toLowerCase();
    final incomplete = request == null
        ? (question.contains('chua hoan thanh') ||
              question.contains('chua hoan tat'))
        : request.status == 'unfinished';
    final filter = request != null
        ? switch (request.status) {
            'active' => TaskFilter.active,
            'completed' => TaskFilter.completed,
            'pending' => TaskFilter.pending,
            _ => null,
          }
        : incomplete
        ? null
        : switch (question) {
            _
                when RegExp(r'\b(?:cho nhan|chua nhan|can nhan|chua ai nhan)\b')
                    .hasMatch(question) =>
              TaskFilter.pending,
            _
                when RegExp(
                  r'\b(?:dang xu ly|dang sua|dang lam|da nhan|dang (?:lo|phu trach|dam nhan)|(?:lam|lo|xu ly|sua) (?:dang )?do|do dang|chua xong)\b',
                ).hasMatch(question) =>
              TaskFilter.active,
            _
                when RegExp(
                  r'\b(?:hoan tat|hoan thanh|da xong|da sua xong|da xu ly)\b',
                ).hasMatch(question) =>
              TaskFilter.completed,
            _ => urgent ? TaskFilter.urgent : null,
          };
    if (request == null &&
        !incomplete &&
        filter == null &&
        !normal &&
        room == null) {
      return const ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn xem việc gấp, chờ nhận, đang xử lý hay đã hoàn tất?',
      );
    }

    final date = request?.createdOn;
    final jobs = (await loadJobs())
        .where((job) => filter?.matches(job) ?? true)
        .where((job) {
          if ((incomplete ||
                  urgent && request != null && request.status == null) &&
              job.status == TaskStatus.completed) {
            return false;
          }
          if (date != null) {
            final created = job.createdAt?.toUtc().add(
              const Duration(hours: 7),
            );
            if (created == null ||
                created.year != date.year ||
                created.month != date.month ||
                created.day != date.day) {
              return false;
            }
          }
          if (normal && job.isUrgent || urgent && !job.isUrgent) return false;
          if (room == null) return true;
          return normalizeBookingQuestion('${job.location} ${job.title}')
              .split(' ')
              .contains(room);
        })
        .toList();
    final status = switch (filter) {
      null => incomplete ? 'việc chưa hoàn thành' : 'việc',
      TaskFilter.urgent => 'việc cần xử lý gấp',
      TaskFilter.pending => 'việc đang chờ nhận',
      TaskFilter.active => 'việc đang xử lý',
      TaskFilter.completed => 'việc đã hoàn tất',
    };
    final description = [
      status,
      if (urgent && filter != TaskFilter.urgent) 'cần xử lý gấp',
      if (normal) 'không gấp',
      if (room != null) 'ở ${room.toUpperCase()}',
      if (date != null) 'được tạo ngày ${date.day}/${date.month}/${date.year}',
    ].join(' ');
    return ChatReply(
      ChatReplyType.text,
      [
        if (jobs.isEmpty &&
            incomplete &&
            date == null &&
            room == null &&
            !urgent &&
            !normal)
          'Hiện bạn không có việc nào đang chờ nhận hoặc đang xử lý.'
        else if (jobs.isEmpty)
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
