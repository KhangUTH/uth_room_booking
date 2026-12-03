import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/booking_asset_mention.dart';
import '../models/chat_message.dart';
import 'chat_repository.dart';
import 'uth_campus_chat_repository.dart';

class GeminiChatRepository implements ChatRepository {
  GeminiChatRepository(this.client, this.local);

  final SupabaseClient client;
  final ChatRepository local;
  DateTime? _retryAfter;
  bool _rateLimited = false;

  static bool _isUniversityTopic(ChatTopic? topic) =>
      topic != null && topic != ChatTopic.labHelp;

  static final _publicTerms = RegExp(
    r'\b(?:uth|dai hoc giao thong(?: van tai)?|truong minh|hieu truong|'
    r'ban giam hieu|tuyen sinh|xet tuyen|diem chuan|chuong trinh dao tao|'
    r'nganh|chuyen nganh|phong dao tao|hoc phi|co so|lich thi|tin chi|giang duong)\b',
  );
  static final _appTerms = RegExp(
    r'\b(?:uth lab|bao cao|su co|ky thuat vien|cong viec|bao tri|'
    r'thiet bi|tai nghe|ban phim|phong may|dang ky phong|dat phong|'
    r'lich cua (?:minh|toi|em)|ca dang ky|don dang ky|sc \d+)\b',
  );
  static final _publicFollowUp = RegExp(
    r'^(?:(?:the|vay) )?con\b|\b(?:liet ke|ke ten|danh sach|'
    r'chi tiet|tat ca|toan bo|cho minh biet them)\b',
  );
  static final _campusReference = RegExp(
    r'\b(?:o do|co so do|dia diem do|cho do|noi do|o day|co so nay)\b',
  );

  bool _canAskUniversity(ChatMessage message) {
    if (message.preferLocal ||
        message.image != null ||
        message.room != null ||
        message.text.length > 500 ||
        message.asksBookingStatus ||
        message.answersBookingSelection ||
        message.asksPreviousScheduleLocation ||
        message.asksPreviousScheduleDay ||
        message.asksPreviousScheduleShift ||
        message.asksExplicitScheduleDate ||
        message.asksPersonalSchedule) {
      return false;
    }
    final question = normalizeBookingQuestion(message.text);
    if (_appTerms.hasMatch(question)) return false;
    return _publicTerms.hasMatch(question) ||
        (_isUniversityTopic(message.previousTopic) &&
            (_publicFollowUp.hasMatch(question) ||
                _campusReference.hasMatch(question)) &&
            message.previousSchedule == null &&
            message.previousRoomSearch == null);
  }

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (!_canAskUniversity(message)) return local.replyTo(message);
    final explicitCampus = UthCampusChatRepository.campusNumberIn(message.text);
    final previousCampus = message.previousCampusNumber;
    final referencedCampus =
        explicitCampus == null &&
            _isUniversityTopic(message.previousTopic) &&
            previousCampus != null &&
            previousCampus >= 1 &&
            previousCampus <= UthCampusChatRepository.campusNames.length &&
            _campusReference.hasMatch(normalizeBookingQuestion(message.text))
        ? previousCampus
        : null;
    final campus = explicitCampus ?? referencedCampus;
    final queryText = referencedCampus == null
        ? message.text
        : '${message.text} (Cơ sở $referencedCampus, '
              '${UthCampusChatRepository.campusNames[referencedCampus - 1]} của UTH)';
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
              'message': queryText,
              'afterSchedule': false,
              if (_isUniversityTopic(message.previousTopic))
                'previousTopic': message.previousTopic!.name,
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
    final topic = ChatTopic.values.asNameMap()[classification?['topic']];
    final previousTopic = message.previousTopic;
    final answerTopic = _isUniversityTopic(topic)
        ? topic
        : _isUniversityTopic(previousTopic)
        ? previousTopic
        : ChatTopic.university;
    final sources = _publicSources(classification?['sources']);
    if (intent == 'public_insufficient') {
      return ChatReply(
        ChatReplyType.text,
        'Mình chưa tìm được thông tin này trong nguồn chính thức của UTH.',
        topic: answerTopic,
        campusNumber: campus,
        sources: sources,
      );
    }
    final wording = classification?['wording'];
    if (wording is String && wording.trim().isNotEmpty) {
      if (intent == 'public_knowledge' &&
          wording.length <= 1000 &&
          sources.isNotEmpty) {
        return ChatReply(
          ChatReplyType.text,
          wording.trim(),
          topic: answerTopic,
          campusNumber: campus,
          sources: sources,
        );
      }
      if (intent == 'clarify' && wording.length <= 240) {
        return ChatReply(
          ChatReplyType.text,
          wording.trim(),
          topic: answerTopic,
          campusNumber: campus,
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

    final query = switch (intent) {
      'campus_list' || 'campus_count' => 'Các cơ sở của UTH',
      'university_overview' => 'Giới thiệu về UTH',
      'university_contact' => 'Liên hệ trường UTH',
      'university_rector' => 'Hiệu trưởng trường UTH là ai?',
      'university_it_programs' =>
        'Chương trình đào tạo ngành Công nghệ thông tin của UTH',
      'campus_1' => 'Cơ sở 1 ở đâu?',
      'campus_2' => 'Cơ sở 2 ở đâu?',
      'campus_3' => 'Cơ sở 3 ở đâu?',
      'campus_4' => 'Cơ sở 4 ở đâu?',
      'campus_5' => 'Cơ sở 5 ở đâu?',
      _ => null,
    };
    final fallback = await local.replyTo(
      query == null ? message : ChatMessage(query),
    );
    if (_isUniversityTopic(fallback.topic)) return fallback;
    return ChatReply(
      ChatReplyType.text,
      'Mình chưa tìm được thông tin này trong nguồn chính thức của UTH.',
      topic: answerTopic,
      campusNumber: campus,
    );
  }

  Future<ChatReply> _localAfterFailure(
    ChatMessage message, {
    bool rateLimited = false,
  }) async {
    final fallback = await local.replyTo(message);
    if (_isUniversityTopic(fallback.topic)) return fallback;
    return ChatReply(
      ChatReplyType.error,
      rateLimited
          ? 'Bạn vừa hỏi khá nhanh. Chờ một chút rồi thử lại nhé.'
          : 'Mình chưa trả lời được lúc này.',
      topic: _isUniversityTopic(message.previousTopic)
          ? message.previousTopic
          : ChatTopic.university,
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
