import 'package:supabase_flutter/supabase_flutter.dart';

import '../../booking/models/booking.dart';
import '../models/chat_message.dart';
import 'chat_repository.dart';
import 'room_availability_chat_repository.dart';

class GeminiChatRepository implements ChatRepository {
  GeminiChatRepository(
    this.client,
    this.local, {
    this.enableDirectRoomLookup = false,
  });

  final SupabaseClient client;
  final ChatRepository local;
  final bool enableDirectRoomLookup;
  DateTime? _retryAfter;
  bool _rateLimited = false;

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (message.preferLocal ||
        message.asksPreviousScheduleLocation ||
        message.asksPreviousScheduleDay ||
        message.asksExplicitScheduleDate ||
        message.image != null ||
        message.room != null ||
        message.text.length > 500 ||
        (enableDirectRoomLookup &&
            RoomAvailabilityChatRepository.canAnswerDirectly(message))) {
      return local.replyTo(message);
    }
    if (_retryAfter case final retryAfter?
        when DateTime.now().isBefore(retryAfter)) {
      return _localAfterFailure(message, rateLimited: _rateLimited);
    }

    Map? classification;
    try {
      final response = await client.functions
          .invoke(
            'classify-uth-chat',
            abortSignal: message.whenCancelled,
            body: {
              'message': message.text,
              'afterSchedule': message.afterSchedule,
              if (message.previousRoomSearch != null) 'afterRoomSearch': true,
              if (message.previousTopic case final topic?)
                'previousTopic': topic.name,
            },
          )
          .timeout(const Duration(seconds: 11));
      final data = response.data;
      if (data is Map) classification = data;
    } on Exception catch (error) {
      if (message.isCancelled) rethrow;
      final status = error is FunctionException ? error.status : null;
      final rateLimited = status == 429;
      if (status == null || status >= 500 || rateLimited) {
        _rateLimited = rateLimited;
        _retryAfter = DateTime.now().add(
          Duration(seconds: rateLimited ? 60 : 8),
        );
      }
      return _localAfterFailure(message, rateLimited: rateLimited);
    }

    final intent = classification?['intent'];
    if (intent is! String) return _localAfterFailure(message);
    if (intent == 'public_insufficient') {
      return ChatReply(
        ChatReplyType.text,
        'Mình chưa tìm được thông tin này trong nguồn chính thức của UTH.',
        topic: ChatTopic.university,
        sources: _publicSources(classification?['sources']),
      );
    }
    if (intent == 'public_knowledge') {
      final wording = classification?['wording'];
      final sources = _publicSources(classification?['sources']);
      if (wording is String &&
          wording.trim().isNotEmpty &&
          wording.length <= 1000 &&
          sources.isNotEmpty) {
        return ChatReply(
          ChatReplyType.text,
          wording.trim(),
          topic:
              ChatTopic.values.asNameMap()[classification?['topic']] ??
              ChatTopic.university,
          sources: sources,
        );
      }
    }
    if (intent == 'conversation' || intent == 'clarify') {
      if (intent == 'clarify') {
        final localReply = await local.replyTo(message);
        if (localReply.roomSearch != null) return localReply;
      }
      final wording = classification?['wording'];
      if (wording is String &&
          wording.trim().isNotEmpty &&
          wording.length <= 240) {
        return ChatReply(
          ChatReplyType.text,
          wording.trim(),
          topic: message.previousTopic,
          retainsContext: true,
        );
      }
    }
    if (intent == 'privacy_blocked') {
      return const ChatReply(
        ChatReplyType.text,
        'Bạn hãy bỏ thông tin cá nhân hoặc mã bí mật khỏi câu hỏi rồi thử lại nhé.',
      );
    }
    if (intent == 'incident_draft') {
      return const ChatReply(
        ChatReplyType.incident,
        'Mình có thể giúp bạn chuẩn bị báo cáo. Bạn kiểm tra mô tả và chọn đúng phòng hoặc thiết bị nhé.',
      );
    }
    if (intent == 'room_availability' && classification != null) {
      final day = classification['date'];
      final date = day is String ? DateTime.tryParse(day) : null;
      final validDate =
          day is String &&
          date != null &&
          RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) &&
          date.toIso8601String().startsWith('${day}T');
      final shift = RoomSearchShift.values
          .where((value) => value.name == classification?['shift'])
          .firstOrNull;
      final people = classification['people'];
      return local.replyTo(
        ChatMessage(
          message.text,
          previousRoomSearch: message.previousRoomSearch,
          reusePreviousRoomSearch: classification['reusePrevious'] == true,
          roomSearch: (
            date: validDate ? date : null,
            shift: shift,
            people: people is int && people > 0 && people <= 10000
                ? people
                : null,
          ),
        ),
      );
    }

    final query = switch (intent) {
      _ when intent.startsWith('schedule_') && message.mentionsCalendarDate =>
        'Lịch của tôi ${message.text}',
      _
          when intent.startsWith('schedule_') &&
              ScheduleQuestion.fromMessage(message.text) ==
                  ScheduleQuestion.dayAfterTomorrow =>
        'Lịch của tôi ngày mốt',
      'schedule_today' => 'Lịch của tôi hôm nay',
      'schedule_tomorrow' => 'Lịch của tôi ngày mai',
      'schedule_day_after_tomorrow' => 'Lịch của tôi ngày mốt',
      'schedule_next' => 'Lịch của tôi tiếp theo',
      'booking_status' => 'Trạng thái đăng ký của tôi',
      'room_booking_status' => 'Trạng thái đăng ký phòng của tôi',
      'equipment_booking_status' => 'Trạng thái đăng ký thiết bị của tôi',
      'jobs_urgent' => 'Công việc gấp',
      'jobs_pending' => 'Công việc chờ nhận',
      'jobs_active' => 'Công việc đang xử lý',
      'jobs_completed' => 'Công việc hoàn tất',
      'campus_list' || 'campus_count' => 'Các cơ sở của UTH',
      'university_overview' => 'Giới thiệu về UTH',
      'university_contact' => 'Liên hệ trường UTH',
      'university_rector' => 'Hiệu trưởng trường UTH là ai?',
      'university_it_programs' =>
        'Chương trình đào tạo ngành Công nghệ thông tin của UTH',
      'help_rooms' => 'Hướng dẫn đăng ký phòng',
      'help_equipment' => 'Hướng dẫn đăng ký thiết bị',
      'help_cancel' => 'Hướng dẫn hủy đăng ký',
      'help_report' => 'Hướng dẫn báo cáo sự cố',
      'help_notifications' => 'Hướng dẫn nhận thông báo',
      'help_jobs' => 'Hướng dẫn nhận việc kỹ thuật',
      'help_maintenance' => 'Hướng dẫn đề xuất bảo trì',
      'incident_status' => 'Trạng thái báo cáo sự cố ${message.text}',
      'campus_1' => 'Cơ sở 1 ở đâu?',
      'campus_2' => 'Cơ sở 2 ở đâu?',
      'campus_3' => 'Cơ sở 3 ở đâu?',
      'campus_4' => 'Cơ sở 4 ở đâu?',
      'campus_5' => 'Cơ sở 5 ở đâu?',
      'lab_coverage' => 'UTH Lab hỗ trợ bao nhiêu cơ sở?',
      _ => null,
    };
    return query == null
        ? _answerLocally(message)
        : local.replyTo(
            ChatMessage(query, previousSchedule: message.previousSchedule),
          );
  }

  Future<ChatReply> _answerLocally(ChatMessage message) async {
    final reply = await local.replyTo(message);
    final search = message.previousRoomSearch;
    if (reply.type != ChatReplyType.unknown ||
        reply.roomSearch != null ||
        search == null) {
      return reply;
    }
    return RoomAvailabilityChatRepository.clarify(search);
  }

  Future<ChatReply> _localAfterFailure(
    ChatMessage message, {
    bool rateLimited = false,
  }) async {
    final fallback = await local.replyTo(message);
    if (fallback.roomSearch != null ||
        (fallback.type != ChatReplyType.unknown &&
            fallback.type != ChatReplyType.incident &&
            fallback.type != ChatReplyType.report)) {
      return fallback;
    }
    return ChatReply(
      ChatReplyType.error,
      rateLimited
          ? 'Bạn vừa hỏi khá nhanh. Chờ một chút rồi thử lại nhé.'
          : 'Mình chưa trả lời được lúc này.',
      roomSearch: fallback.roomSearch ?? message.previousRoomSearch,
    );
  }

  List<ChatSource> _publicSources(Object? value) {
    if (value is! List) return [];
    final sources = <ChatSource>[];
    for (final row in value.take(3)) {
      if (row case {'title': final String title, 'url': final String address}) {
        final url = Uri.tryParse(address);
        if (url != null &&
            url.scheme == 'https' &&
            (url.host == 'ut.edu.vn' || url.host.endsWith('.ut.edu.vn'))) {
          sources.add((title: title, url: url));
        }
      }
    }
    return sources;
  }
}
