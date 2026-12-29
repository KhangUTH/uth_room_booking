import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_plan.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_tool_call.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_help_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/uth_campus_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_privacy.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';

class GeminiChatRepository implements ChatRepository {
  GeminiChatRepository(this.client, this.local, {this.toolRole});

  final UserRole? toolRole;

  final SupabaseClient client;
  final ChatRepository local;
  DateTime? _retryAfter;
  bool _rateLimited = false;
  bool _providerRateLimited = false;

  static bool _isUniversityTopic(ChatTopic? topic) =>
      topic == ChatTopic.university || topic?.isUniversityCatalog == true;

  static bool _hasLocalAnswer(ChatReply reply) =>
      reply.topic != null ||
      reply.roomSearch != null ||
      reply.type == ChatReplyType.schedule ||
      reply.reportNumbers.isNotEmpty ||
      reply.reportStatus != null;

  static final _publicTerms = RegExp(
    r'\b(?:uth|dai hoc giao thong(?: van tai)?|truong minh|hieu truong|'
    r'ban giam hieu|tuyen sinh|xet tuyen|diem chuan|chuong trinh dao tao|'
    r'nganh|chuyen nganh|phong dao tao|hoc phi|co so|lich thi|tin chi|'
    r'giang duong|nghi tet|nghi le|thong bao cua truong|cntt|htttql|httt|mis|'
    r'khdl|mmt|qtkd|lscm|nna|tdh|dtvt|khhh|pdt)\b',
  );
  static final _appTerms = RegExp(
    r'\b(?:uth lab|bao cao|su co|ky thuat vien|cong viec|bao tri|'
    r'dang ky (?:su dung )?(?:phong|thiet bi)|dat (?:phong|thiet bi)|'
    r'lich cua (?:minh|toi|em)|ca dang ky|don dang ky|sc \d+)\b',
  );
  static final _resourceTerms = RegExp(
    r'\b(?:thiet bi|tai nghe|ban phim|phong may)\b',
  );
  static final _educationTerms = RegExp(
    r'\b(?:chuong trinh dao tao|nganh|chuyen nganh|mon hoc|tin chi|'
    r'hoc (?:ve|gi|mon)|mon (?:gi|nao))\b',
  );
  static final _publicFollowUp = RegExp(
    r'^(?:(?:the|vay) )?con\b|\b(?:liet ke|ke ten|danh sach|'
    r'chi tiet|tat ca|toan bo|cho minh biet them)\b',
  );
  static final _campusReference = RegExp(
    r'\b(?:o do|co so do|dia diem do|cho do|noi do|o day|co so nay)\b',
  );
  static final _catalogYearFollowUp = RegExp(
    r'\b(?:khoa|nam) 20\d{2}\b|^20\d{2}$',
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
    final hasPublicTopic = _publicTerms.hasMatch(question);
    final followsPublicTopic =
        _isUniversityTopic(message.previousTopic) &&
        message.previousSchedule == null &&
        message.previousRoomSearch == null;
    if (_resourceTerms.hasMatch(question)) {
      return _educationTerms.hasMatch(question) &&
          (hasPublicTopic || followsPublicTopic);
    }
    final changesCatalogYear =
        message.previousTopic?.isUniversityCatalog == true &&
        _catalogYearFollowUp.hasMatch(question);
    return hasPublicTopic ||
        (followsPublicTopic &&
            (_publicFollowUp.hasMatch(question) ||
                _campusReference.hasMatch(question) ||
                changesCatalogYear));
  }

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    final refusal = ChatHistoryPrivacy.refusal(
      message.text,
      afterPersonLookup: message.previousTopic == ChatTopic.personLookup,
      teacherContext: message.previousTopic == ChatTopic.personLookup,
    );
    if (refusal != null) return refusal;
    if (LabHelpChatRepository.personLookupReply(message) case final lookup?) {
      return lookup;
    }
    ChatReply? localAnswer;
    final plan = toolRole == null ? null : ChatPlan(message, toolRole!);
    final planning =
        plan != null &&
        plan.needsPlan &&
        !_canAskUniversity(message) &&
        !ChatHistoryPrivacy.containsSensitiveText(message.text);
    if (planning) {
      if (plan.ambiguousCalendar) return plan.clarification;
      if (plan.localEdit case final edit?) return local.replyTo(edit);
      localAnswer = plan.clarification;
    } else if (!_canAskUniversity(message)) {
      final answer = await local.replyTo(message);
      if (toolRole == null ||
          message.preferLocal ||
          message.image != null ||
          message.room != null ||
          message.hadImage ||
          message.isCancelled ||
          message.text.length > 500 ||
          message.text.trim().isEmpty ||
          ChatHistoryPrivacy.containsSensitiveText(message.text) ||
          answer.type != ChatReplyType.unknown ||
          answer.topic != null ||
          answer.retainsContext ||
          answer.courses.isNotEmpty ||
          answer.availableAssets.isNotEmpty ||
          message.answersBookingSelection ||
          message.asksPersonalSchedule ||
          message.asksBookingStatus ||
          message.previousTopic == ChatTopic.personLookup ||
          (answer.roomSearch != null && message.previousRoomSearch != null)) {
        return answer;
      }
      localAnswer = answer;
    }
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
    final history = [...message.history];
    if (referencedCampus != null && history.isEmpty) {
      history.add({
        'role': 'assistant',
        'content':
            'Cơ sở $referencedCampus, ${UthCampusChatRepository.campusNames[referencedCampus - 1]} của UTH',
      });
    }
    while (history.isNotEmpty &&
        utf8.encode(jsonEncode(history)).length +
                utf8.encode(jsonEncode(message.text)).length >
            3800) {
      history.removeRange(0, history.length >= 2 ? 2 : 1);
    }
    if (_retryAfter case final retryAfter?
        when DateTime.now().isBefore(retryAfter)) {
      if (localAnswer != null) return localAnswer;
      return _localAfterFailure(
        message,
        rateLimited: _rateLimited,
        providerRateLimited: _providerRateLimited,
      );
    }

    Map? classification;
    try {
      final response = await client.functions
          .invoke(
            'classify-uth-chat',
            abortSignal: message.whenCancelled,
            body: localAnswer != null
                ? {
                    'mode': 'tools_v1',
                    if (planning) ...{
                      'planVersion': 2,
                      'memory': message.memoryKinds,
                      if (plan.assetCalendar) 'scope': 'availability',
                      if (plan.sizeEdit) ...{
                        'scope': 'size',
                        'canRestore': message.previousPeople != null,
                      },
                    },
                    'message': message.text,
                    'afterSchedule': message.afterSchedule,
                    'afterRoomSearch':
                        message.previousRoomSearch != null ||
                        planning && message.recentSearch != null,
                    'afterEquipmentSearch':
                        (message.previousRoomSearch ??
                                (planning ? message.recentSearch : null))
                            ?.isEquipment ==
                        true,
                  }
                : {
                    'message': message.text,
                    if (history.isNotEmpty) 'history': history,
                    'afterSchedule': false,
                    if (_isUniversityTopic(message.previousTopic))
                      'previousTopic': message.previousTopic!.name,
                    if (message.previousTopic?.isUniversityCatalog == true &&
                        message.previousCatalogYear != null)
                      'previousCatalogYear': message.previousCatalogYear,
                  },
          )
          .timeout(const Duration(seconds: 11));
      final data = response.data;
      if (data is Map) classification = data;
    } on Exception catch (error) {
      if (message.isCancelled) rethrow;
      final status = error is FunctionException ? error.status : null;
      if (kDebugMode) {
        final failure = error is TimeoutException
            ? 'client timeout'
            : status == null
            ? error.runtimeType.toString()
            : 'HTTP $status';
        debugPrint('UTH AI classify-uth-chat: $failure');
      }
      final rateLimited = status == 429;
      final details = error is FunctionException ? error.details : null;
      final providerRateLimited =
          rateLimited && details is Map && details['upstream'] == true;
      final retrySeconds = switch (details) {
        {'retryAfterSeconds': final int seconds} =>
          seconds.clamp(1, 300).toInt(),
        _ => 60,
      };
      if (status == null || status >= 500 || rateLimited) {
        _rateLimited = rateLimited;
        _providerRateLimited = providerRateLimited;
        _retryAfter = DateTime.now().add(
          Duration(seconds: rateLimited ? retrySeconds : 8),
        );
      }
      if (localAnswer != null) return localAnswer;
      return _localAfterFailure(
        message,
        rateLimited: rateLimited,
        providerRateLimited: providerRateLimited,
      );
    }

    final intent = classification?['intent'];
    if (localAnswer != null &&
        intent != 'privacy_blocked' &&
        intent != 'restricted_data') {
      if (message.isCancelled || classification == null) return localAnswer;
      if (planning) {
        return plan.execute(classification, local);
      }
      if (intent == 'tool_call' &&
          classification['name'] == 'clarify' &&
          localAnswer.roomSearch == null) {
        final args = classification['args'];
        if (args is Map && args.length == 1) {
          final hint = switch (args['reason']) {
            'write' => 'Mình chỉ có thể tra cứu trong cuộc trò chuyện này. Bạn cần xác nhận thay đổi trong ứng dụng.',
            'unsupported' => 'Mình hỗ trợ tra cứu thông tin UTH và các chức năng của UTH Lab. Bạn muốn kiểm tra mục nào?',
            _ => null,
          };
          if (hint != null) {
            return ChatReply(ChatReplyType.unknown, hint, retainsContext: true);
          }
        }
      }
      final command = ChatToolCall.decode(classification, toolRole!, message);
      if (command == null) return localAnswer;
      return local.replyTo(command);
    }
    final topic = ChatTopic.values.asNameMap()[classification?['topic']];
    final previousTopic = message.previousTopic;
    final answerTopic = _isUniversityTopic(topic)
        ? topic
        : _isUniversityTopic(previousTopic)
        ? previousTopic
        : ChatTopic.university;
    final sources = _publicSources(classification?['sources']);
    final catalogYear = switch (classification?['catalogYear']) {
      final int year when year >= 2026 && year <= 2099 => year,
      _ => null,
    };
    if (intent == 'public_insufficient') {
      return ChatReply(
        ChatReplyType.text,
        catalogYear == null
            ? 'Mình chưa tìm được thông tin này trong nguồn chính thức của UTH.'
            : 'Mình chưa tìm được thông tin này cho khóa $catalogYear trong nguồn chính thức của UTH.',
        topic: answerTopic,
        campusNumber: campus,
        catalogYear: catalogYear,
        sources: sources,
      );
    }
    final wording = classification?['wording'];
    if (wording is String && wording.trim().isNotEmpty) {
      if (intent == 'public_knowledge' &&
          wording.length <= (catalogYear == null ? 1000 : 4000) &&
          sources.isNotEmpty) {
        return ChatReply(
          ChatReplyType.text,
          wording.trim(),
          topic: answerTopic,
          campusNumber: campus,
          catalogYear: catalogYear,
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
    if (intent == 'restricted_data') {
      if (wording is String &&
          wording.trim().isNotEmpty &&
          wording.length <= 240 &&
          !ChatHistoryPrivacy.containsSensitiveText(wording)) {
        return ChatReply(ChatReplyType.text, wording.trim());
      }
      return ChatHistoryPrivacy.otherAccountReply;
    }
    if (intent == 'out_of_scope') {
      return const ChatReply(
        ChatReplyType.text,
        'Mình chỉ hỗ trợ thông tin về UTH và các chức năng của UTH Lab. Bạn muốn hỏi gì về trường hoặc ứng dụng?',
      );
    }

    final query = switch (intent) {
      'campus_list' || 'campus_count' => 'Các cơ sở của UTH',
      'university_overview' => 'Giới thiệu về UTH',
      'university_contact' => 'Liên hệ trường UTH',
      'university_rector' => 'Hiệu trưởng trường UTH là ai?',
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
    if (_hasLocalAnswer(fallback)) return fallback;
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
    bool providerRateLimited = false,
  }) async {
    final fallback = await local.replyTo(message);
    if (_hasLocalAnswer(fallback)) return fallback;
    final seconds =
        ((_retryAfter?.difference(DateTime.now()).inMilliseconds ?? 0) / 1000)
            .ceil()
            .clamp(1, 300);
    return ChatReply(
      ChatReplyType.error,
      providerRateLimited
          ? 'UTH AI đang giới hạn lượt tra cứu thông tin trường. Bạn thử lại sau nhé.'
          : rateLimited
          ? 'Bạn đã đạt giới hạn tra cứu thông tin trường. Bạn thử lại sau $seconds giây nhé.'
          : 'Dịch vụ tra cứu thông tin trường chưa trả về kết quả. Bạn thử lại sau nhé.',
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
