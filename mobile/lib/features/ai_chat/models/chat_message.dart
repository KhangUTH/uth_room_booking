import 'dart:async';
import 'dart:typed_data';

import '../../booking/models/booking.dart';

enum RoomSearchShift { all, morning, afternoon, ca1, ca2, ca3, ca4 }

enum ChatTopic {
  university,
  labHelp,
  universityMajors,
  universityEnglishMajors,
  universityStandardAdvancedMajors,
}

typedef ChatSource = ({String title, Uri url});

typedef RoomSearch = ({DateTime? date, RoomSearchShift? shift, int? people});

typedef ChatRoom = ({
  String name,
  String shift,
  String time,
  int capacity,
  int available,
});

enum ChatReplyType {
  schedule,
  availableRooms,
  rooms,
  booking,
  report,
  incident,
  unknown,
  error,
  text,
}

class ChatReply {
  const ChatReply(
    this.type,
    this.text, {
    this.rooms = const [],
    this.bookings = const [],
    this.room,
    this.availableRooms = const [],
    this.roomSearch,
    this.topic,
    this.sources = const [],
    this.retainsContext = false,
  });

  final ChatReplyType type;
  final String text;
  final List<ChatRoom> rooms;
  final List<Booking> bookings;
  final ChatRoom? room;
  final List<({BookingSlot slot, BookingAsset room})> availableRooms;
  final RoomSearch? roomSearch;
  final ChatTopic? topic;
  final List<ChatSource> sources;
  final bool retainsContext;
}

class ChatMessage {
  ChatMessage(
    this.text, {
    this.image,
    this.room,
    this.previousSchedule,
    this.previousRoomSearch,
    this.roomSearch,
    this.reusePreviousRoomSearch = false,
    this.previousTopic,
    this.preferLocal = false,
  });

  final String text;
  final Uint8List? image;
  final ChatRoom? room;
  final ChatReply? previousSchedule;
  final RoomSearch? previousRoomSearch;
  final RoomSearch? roomSearch;
  final bool reusePreviousRoomSearch;
  final ChatTopic? previousTopic;
  final bool preferLocal;
  final _cancellation = Completer<void>();

  Future<void> get whenCancelled => _cancellation.future;
  bool get isCancelled => _cancellation.isCompleted;

  void cancel() {
    if (!isCancelled) _cancellation.complete();
  }

  bool get afterSchedule => previousSchedule != null;
  bool get asksPreviousScheduleLocation =>
      afterSchedule &&
      image == null &&
      RegExp(r'^(?:(?:ca|lịch) (?:đó|này) )?ở đâu[?!. ]*$')
          .hasMatch(text.trim().toLowerCase());
  bool get asksPreviousScheduleDay =>
      afterSchedule &&
      image == null &&
      RegExp(
        r'^(?:(?:vậy|thế|còn)\s+)*(?:hôm nay|(?:ngày\s+)?mai|ngày\s+(?:mốt|kia))'
        r'(?:\s+(?:thì sao|cơ mà|nha|nhé|đi))?[?.!… ]*$',
      ).hasMatch(text.trim().toLowerCase());
  bool get mentionsCalendarDate => RegExp(
    r'thứ\s*(?:hai|ba|tư|năm|sáu|bảy|[2-7])|chủ nhật|\d{1,2}\s*(?:/|tháng\s+)\s*\d{1,2}',
  ).hasMatch(text.toLowerCase());

  bool get asksExplicitScheduleDate {
    if (image != null || !mentionsCalendarDate) {
      return false;
    }
    final question = text.toLowerCase();
    return !RegExp(
          r'còn phòng|phòng nào|trống|tìm phòng|(?:muốn|cần) đặt phòng|báo cáo|sự cố|công việc',
        ).hasMatch(question) &&
        ((afterSchedule && previousRoomSearch == null) ||
            RegExp(
              r'lịch (?:(?:đăng ký|đặt phòng) )?của (?:mình|tôi|em)|'
              r'(?:mình|tôi|em)\s+có\s+(?:lịch|ca|đăng ký)',
            ).hasMatch(question));
  }

  ChatReply? reply;
  bool confirmed = false;
}
