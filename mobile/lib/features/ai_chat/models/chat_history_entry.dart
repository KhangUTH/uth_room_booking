import 'dart:math';

import 'package:uth_room_booking/features/ai_chat/models/chat_history_privacy.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';

typedef ChatHistorySummary = ({String id, String title, DateTime lastSentAt});
typedef ChatHistoryTurn = ({String id, DateTime sentAt, ChatMessage message});
typedef ChatHistoryCursor = ({DateTime time, String id});
typedef ChatHistoryPage<T> = ({List<T> items, ChatHistoryCursor? next});
typedef ChatHistoryResult = ({
  List<ChatHistorySummary> items,
  ChatHistoryCursor? next,
  bool syncFailed,
});

final _random = Random.secure();

String newChatHistoryId() {
  final bytes = List.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

abstract final class ChatHistoryEntry {
  static Map<String, Object?> encode(ChatMessage message) =>
      ChatHistoryPrivacy.scrub({
        'text': message.text,
        if (message.image != null || message.hadImage) 'hadImage': true,
        if (message.preferLocal) 'preferLocal': true,
        'context': {
          if (message.previousTopic case final topic?) 'topic': topic.name,
          if (message.previousRoomSearch case final search?)
            'search': _searchJson(search),
          if (message.recentSearch case final search?
              when message.previousRoomSearch == null)
            'recentSearch': _searchJson(search),
          if (message.memoryKinds.isNotEmpty)
            'memoryKinds': message.memoryKinds,
          if (message.previousSchedule case final schedule?)
            'schedule': _replyJson(schedule, includeText: false),
          'reports': message.previousReportNumbers,
          'campus': message.previousCampusNumber,
          'catalogYear': message.previousCatalogYear,
        },
        if (message.reply case final reply?) 'reply': _replyJson(reply),
      });

  static ChatMessage decode(
    Map<String, dynamic> data, {
    ChatMessage? previousTurn,
  }) {
    data = ChatHistoryPrivacy.scrub(data);
    final context = data['context'] as Map<String, dynamic>?;
    return ChatMessage(
        data['text'] as String,
        hadImage: data['hadImage'] == true,
        preferLocal: data['preferLocal'] == true,
        previousTopic: context == null
            ? previousTurn?.followUpTopic
            : ChatTopic.values.asNameMap()[context['topic']],
        recentSearch: _searchFromJson(context?['recentSearch']),
        memoryKinds: [
          if (context?['memoryKinds'] case final List kinds)
            ...kinds
                .whereType<String>()
                .where(
                  const {
                    'room',
                    'equipment',
                    'jobs',
                    'reports',
                    'schedule',
                  }.contains,
                )
                .take(4),
        ],
        previousAssets: previousTurn?.reply?.availableAssets ?? const [],
        previousRoomSearch: context == null
            ? previousTurn?.followUpRoomSearch
            : _searchFromJson(context['search']),
        previousSchedule: switch (context) {
          {'schedule': final Map<String, dynamic> schedule} => _replyFromJson(
            schedule,
          ),
          null => previousTurn?.followUpSchedule,
          _ => null,
        },
        previousReportNumbers: context?.containsKey('reports') == true
            ? _reportNumbers(context!['reports'])
            : (previousTurn?.followUpReportNumbers ?? const []),
        previousCampusNumber: context?.containsKey('campus') == true
            ? context!['campus'] as int?
            : previousTurn?.followUpCampusNumber,
        previousCatalogYear: context?.containsKey('catalogYear') == true
            ? context!['catalogYear'] as int?
            : previousTurn?.followUpCatalogYear,
      )
      ..reply = switch (data['reply']) {
        final Map<String, dynamic> reply => _replyFromJson(reply),
        _ => const ChatReply(ChatReplyType.error, 'Câu trả lời chưa hoàn tất.'),
      };
  }

  static Map<String, Object?> _replyJson(
    ChatReply reply, {
    bool includeText = true,
  }) => {
    'type': reply.type.name,
    if (includeText) 'text': reply.text,
    if (reply.topic case final topic?) 'topic': topic.name,
    if (reply.retainsContext) 'retainsContext': true,
    if (reply.needsBookingSelection) 'needsBookingSelection': true,
    if (reply.scheduleDay case final day?)
      'day': day.toIso8601String().split('T').first,
    if (reply.reportNumbers.isNotEmpty) 'reports': reply.reportNumbers,
    if (reply.reportStatus case final report?)
      'reportStatus': {
        'number': report.number,
        'title': report.title,
        'status': report.status.name,
        'asset': report.asset,
        'submittedAt': report.submittedAt.toIso8601String(),
      },
    'campus': ?reply.campusNumber,
    'catalogYear': ?reply.catalogYear,
    if (reply.sources.isNotEmpty)
      'sources': [
        for (final source in reply.sources)
          {'title': source.title, 'url': source.url.toString()},
      ],
    if (reply.bookings.isNotEmpty)
      'bookings': [
        for (final row in reply.bookings)
          {
            ..._assetAndSlot(row.asset, row.slot),
            'status': row.status.name,
            'studentCount': ?row.studentCount,
            if (row.section case final section?)
              'section': {'code': section.code, 'name': section.name},
          },
      ],
    if (reply.availableAssets.isNotEmpty)
      'availableAssets': [
        for (final row in reply.availableAssets)
          _assetAndSlot(row.asset, row.slot),
      ],
    if (reply.roomSearch case final search?) 'search': _searchJson(search),
  };

  static ChatReply _replyFromJson(Map<String, dynamic> data) {
    return ChatReply(
      ChatReplyType.values.asNameMap()[data['type']] ?? ChatReplyType.text,
      data['text'] as String? ?? '',
      topic: ChatTopic.values.asNameMap()[data['topic']],
      retainsContext: data['retainsContext'] == true,
      needsBookingSelection: data['needsBookingSelection'] == true,
      scheduleDay: DateTime.tryParse(data['day'] as String? ?? ''),
      reportNumbers: _reportNumbers(
        data['reports'],
        legacyText: data['text'] as String?,
      ),
      reportStatus: _reportStatusFromJson(data['reportStatus']),
      campusNumber: data['campus'] as int?,
      catalogYear: data['catalogYear'] as int?,
      sources: [
        for (final source in _maps(data['sources']))
          if (Uri.tryParse(source['url'] as String) case final uri?
              when uri.scheme == 'https')
            (title: source['title'] as String, url: uri),
      ],
      bookings: _maps(data['bookings']).map(_bookingFromJson).toList(),
      availableAssets: [
        for (final row in _maps(data['availableAssets']))
          (asset: _assetFromJson(row), slot: _slotFromJson(row)),
      ],
      roomSearch: _searchFromJson(data['search']),
    );
  }

  static ChatReportStatus? _reportStatusFromJson(Object? value) {
    if (value case {
      'number': final int number,
      'title': final String title,
      'status': final String statusName,
      'asset': final String asset,
      'submittedAt': final String submittedAtText,
    }) {
      final status = IncidentStatus.values.asNameMap()[statusName];
      final submittedAt = DateTime.tryParse(submittedAtText);
      if (number > 0 && status != null && submittedAt != null) {
        return (
          number: number,
          title: title,
          status: status,
          asset: asset,
          submittedAt: submittedAt,
        );
      }
    }
    return null;
  }

  static List<int> _reportNumbers(Object? value, {String? legacyText}) {
    if (value is List) return value.whereType<int>().toList();
    if (legacyText == null ||
        !(legacyText.startsWith('Bạn muốn xem báo cáo nào?') ||
            legacyText.startsWith('Báo cáo SC-'))) {
      return const [];
    }
    return RegExp(r'\bSC-(\d+)\b')
        .allMatches(legacyText)
        .map((match) => int.parse(match[1]!))
        .toList();
  }

  static Map<String, Object?> _searchJson(AvailabilitySearch search) => {
    'date': search.date?.toIso8601String(),
    'shift': search.shift?.name,
    if (search.shiftIndices.isNotEmpty) 'shiftIndices': search.shiftIndices,
    'people': search.people,
    'courseCode': ?search.courseCode,
    'isEquipment': search.isEquipment,
    if (search.computerRoomsOnly) 'computerRoomsOnly': true,
    'assetName': search.assetName,
  };

  static AvailabilitySearch? _searchFromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    return AvailabilitySearch(
      date: DateTime.tryParse(value['date'] as String? ?? ''),
      shiftIndices: [
        if (value['shiftIndices'] case final List indices)
          ...indices.whereType<int>().where((i) => i >= 0 && i < 4).toSet(),
      ],
      shift: RoomSearchShift.values.asNameMap()[value['shift']],
      people: value['people'] as int?,
      courseCode: value['courseCode'] as String?,
      isEquipment: value['isEquipment'] == true,
      computerRoomsOnly: value['computerRoomsOnly'] == true,
      assetName: value['assetName'] as String?,
    );
  }

  static Iterable<Map<String, dynamic>> _maps(Object? value) =>
      (value as List? ?? const []).whereType<Map<String, dynamic>>();

  static Map<String, Object?> _assetAndSlot(
    BookingAsset asset,
    BookingSlot slot,
  ) => {
    'assetId': asset.id,
    'name': asset.name,
    'detail': asset.detail,
    'capacity': asset.capacity,
    'slotAsset': slot.asset,
    'day': slot.date.toIso8601String().split('T').first,
    'index': slot.index,
  };

  static BookingAsset _assetFromJson(Map<String, dynamic> row) => (
    id: row['assetId'] as String?,
    name: row['name'] as String,
    detail: row['detail'] as String,
    capacity: row['capacity'] as int,
    slots: const [],
  );

  static BookingSlot _slotFromJson(Map<String, dynamic> row) => (
    date: DateTime.parse(row['day'] as String),
    asset: row['slotAsset'] as String,
    index: row['index'] as int,
  );

  static Booking _bookingFromJson(Map<String, dynamic> row) {
    final section = row['section'] as Map<String, dynamic>?;
    return (
      asset: _assetFromJson(row),
      slot: _slotFromJson(row),
      studentCount: row['studentCount'] as int?,
      status: BookingStatus.values.byName(row['status'] as String),
      section: section == null
          ? null
          : (code: section['code'] as String, name: section['name'] as String),
    );
  }
}
