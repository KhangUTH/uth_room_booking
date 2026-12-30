import 'dart:async';
import 'dart:typed_data';

import 'package:uth_room_booking/core/text/vietnamese_text.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

enum RoomSearchShift { all, morning, afternoon, ca1, ca2, ca3, ca4 }

enum ChatTopic {
  university,
  labHelp,
  universityMajors,
  universityEnglishMajors,
  universityStandardAdvancedMajors,
  labNotices,
  labReadNotices,
  labUnreadNotices,
  labMaintenance,
  equipmentProposal,
  personLookup;

  bool get isLabNotice => switch (this) {
    labNotices || labReadNotices || labUnreadNotices => true,
    _ => false,
  };

  bool get isUniversityCatalog => switch (this) {
    universityMajors ||
    universityEnglishMajors ||
    universityStandardAdvancedMajors => true,
    _ => false,
  };
}

typedef ChatSource = ({String title, Uri url});

typedef ChatReportStatus = ({
  int number,
  String title,
  IncidentStatus status,
  String asset,
  DateTime submittedAt,
});

class AvailabilitySearch {
  const AvailabilitySearch({
    this.date,
    this.shift,
    this.shiftIndices = const [],
    this.people,
    this.courseCode,
    this.isEquipment = false,
    this.computerRoomsOnly = false,
    this.assetName,
  });

  final DateTime? date;
  final RoomSearchShift? shift;

  List<int> get selectedShifts => shiftIndices.isNotEmpty
      ? shiftIndices
      : switch (shift) {
          null => const [],
          RoomSearchShift.all => const [0, 1, 2, 3],
          RoomSearchShift.morning => const [0, 1],
          RoomSearchShift.afternoon => const [2, 3],
          final value => [value.index - RoomSearchShift.ca1.index],
        };

  AvailabilitySearch withShifts(List<int> indices) => AvailabilitySearch(
    date: date,
    shift: RoomSearchShift.all,
    shiftIndices: List.unmodifiable(indices),
    people: people,
    courseCode: courseCode,
    isEquipment: isEquipment,
    computerRoomsOnly: computerRoomsOnly,
    assetName: assetName,
  );

  /// Explicit combinations use zero-based booking indices.
  final List<int> shiftIndices;
  final int? people;
  final String? courseCode;
  final bool isEquipment;
  final bool computerRoomsOnly;
  final String? assetName;
}

typedef ChatAvailabilitySlot = ({
  BookingSlot slot,
  bool isEquipment,
  int? studentCount,
  String? courseCode,
});

typedef ChatRoom = ({
  String name,
  String shift,
  String time,
  int capacity,
  int available,
});

enum ChatReplyType {
  schedule,
  availability,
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
    this.availableAssets = const [],
    this.courses = const [],
    this.jobs = const [],
    this.roomSearch,
    this.topic,
    this.sources = const [],
    this.retainsContext = false,
    this.needsBookingSelection = false,
    this.scheduleDay,
    this.reportNumbers = const [],
    this.reportStatus,
    this.campusNumber,
    this.catalogYear,
  });

  final ChatReplyType type;
  final String text;
  final List<ChatRoom> rooms;
  final List<Booking> bookings;
  final ChatRoom? room;
  final List<({BookingSlot slot, BookingAsset asset})> availableAssets;
  final AvailabilitySearch? roomSearch;
  final List<CourseSection> courses;
  final List<TechnicianTask> jobs;
  final ChatTopic? topic;
  final List<ChatSource> sources;
  final bool retainsContext;
  final bool needsBookingSelection;
  final DateTime? scheduleDay;
  final List<int> reportNumbers;
  final ChatReportStatus? reportStatus;
  final int? campusNumber;
  final int? catalogYear;
}

typedef TaskQuery = ({
  String? status,
  bool? urgent,
  String? room,
  DateTime? createdOn,
});

class ChatMessage {
  ChatMessage(
    this.text, {
    this.image,
    this.hadImage = false,
    this.room,
    this.previousSchedule,
    this.toolSearch,
    this.toolTasks,
    this.rank,
    this.recentSearch,
    this.previousPeople,
    this.memoryKinds = const [],
    this.previousRoomSearch,
    this.previousAssets = const [],
    this.previousTopic,
    this.previousReportNumbers = const [],
    this.previousCampusNumber,
    this.previousCatalogYear,
    this.history = const [],
    this.preferLocal = false,
  });

  final String text;
  Uint8List? image;
  final bool hadImage;
  bool get needsImage => hadImage && image == null;

  final ChatRoom? room;
  final ChatReply? previousSchedule;

  /// Transient, validated tool input. Never serialized to chat history.
  final AvailabilitySearch? toolSearch;
  final TaskQuery? toolTasks;
  final String? rank;
  final AvailabilitySearch? recentSearch;
  final int? previousPeople;
  final List<String> memoryKinds;
  final AvailabilitySearch? previousRoomSearch;
  final List<({BookingSlot slot, BookingAsset asset})> previousAssets;
  final ChatTopic? previousTopic;
  final List<int> previousReportNumbers;
  final int? previousCampusNumber;
  final int? previousCatalogYear;
  final List<Map<String, String>> history;
  final bool preferLocal;
  final _cancellation = Completer<void>();

  Future<void> get whenCancelled => _cancellation.future;
  bool get isCancelled => _cancellation.isCompleted;

  void cancel() {
    if (!isCancelled) _cancellation.complete();
  }

  bool get afterSchedule => previousSchedule != null;

  bool get _keepsPriorContext =>
      reply?.retainsContext == true ||
      reply?.type == ChatReplyType.unknown ||
      reply?.type == ChatReplyType.error;

  AvailabilitySearch? get followUpRoomSearch =>
      reply?.roomSearch ?? (_keepsPriorContext ? previousRoomSearch : null);

  ChatTopic? get followUpTopic =>
      reply?.topic ?? (_keepsPriorContext ? previousTopic : null);

  ChatReply? get followUpSchedule => reply?.type == ChatReplyType.schedule
      ? reply
      : (_keepsPriorContext && reply?.roomSearch == null
            ? previousSchedule
            : null);

  List<int> get followUpReportNumbers {
    final reports = reply?.reportNumbers ?? const <int>[];
    return reports.isNotEmpty
        ? reports
        : (_keepsPriorContext ? previousReportNumbers : const []);
  }

  int? get followUpCampusNumber =>
      reply?.campusNumber ?? (_keepsPriorContext ? previousCampusNumber : null);

  int? get followUpCatalogYear =>
      reply?.catalogYear ?? (_keepsPriorContext ? previousCatalogYear : null);

  int? get requestedScheduleShift {
    final shift = RegExp(r'\bca\s*([1-4])\b')
        .firstMatch(foldBookingShiftWords(text))?[1];
    return shift == null ? null : int.parse(shift) - 1;
  }

  bool get asksPreviousScheduleShift =>
      image == null &&
      previousSchedule != null &&
      !previousSchedule!.needsBookingSelection &&
      RegExp(
        r'^(?:(?:vay|the|con|xem|doi sang|minh muon xem)\s+)*ca\s*[1-4]'
        r'(?:\s+(?:ngay\s+)?(?:hom nay|mai|mot|kia|\d{1,2}/\d{1,2}(?:/\d{4})?))?'
        r'(?:\s+(?:thi sao|nha|nhe|a|co gi))?[?.!… ]*$',
      ).hasMatch(foldBookingShiftWords(text.trim()));

  bool get answersBookingSelection =>
      image == null &&
      previousSchedule?.needsBookingSelection == true &&
      RegExp(
        r'^(?:(?:vay|the|con|minh chon|minh hoi|cai|don|vao)\s+)*'
        r'(?:ca\s*[1-4](?:\s+(?:ngay\s+)?(?:mai|mot|kia|\d{1,2}/\d{1,2}(?:/\d{4})?))?'
        r'|(?:ngay\s+)?(?:mai|mot|kia|hom nay|'
        r'\d{1,2}(?:\s*/\s*|\s+thang\s+)\d{1,2}(?:(?:\s*/\s*|\s+nam\s+)\d{4})?'
        r'|thu\s*(?:hai|ba|tu|nam|sau|bay|[2-7])|chu nhat)'
        r'(?:\s+ca\s*[1-4])?)(?:\s+(?:nha|nhe|a|thi sao))?[?.! ]*$',
      ).hasMatch(foldBookingShiftWords(text.trim()));

  bool get asksBookingStatus {
    if (image != null) return false;
    final question = normalizeBookingQuestion(text);
    return RegExp(r'\b(?:trang thai|sao roi|ket qua|duyet|tu choi|bi huy)\b')
            .hasMatch(question) &&
        !RegExp(r'\b(?:bao cao|su co|huong dan|lam sao|the nao)\b')
            .hasMatch(question) &&
        (afterSchedule ||
            equipmentKindIn(question) != null ||
            RegExp(
              r'\b(?:don|dang ky|dat phong|dat thiet bi|lich|admin duyet|phong [hi]\d{3})\b',
            ).hasMatch(question));
  }

  bool get asksPreviousScheduleLocation =>
      afterSchedule &&
      image == null &&
      RegExp(r'^(?:(?:ca|lich) (?:do|nay) )?o dau[?!. ]*$')
          .hasMatch(foldVietnamese(text.trim()));
  bool get asksPreviousScheduleDay =>
      afterSchedule &&
      image == null &&
      RegExp(
        r'^(?:(?:vay|the|con)\s+)*(?:hom nay|(?:ngay\s+)?mai|ngay\s+(?:mot|kia)|bua sau)'
        r'(?:\s+(?:thi sao|co ma|nha|nhe|di))?[?.!… ]*$',
      ).hasMatch(foldVietnamese(text.trim()));
  bool get mentionsCalendarDate => RegExp(
    r'thu\s*(?:hai|ba|tu|nam|sau|bay|[2-7])|chu nhat|\d{1,2}\s*(?:/|thang\s+)\s*\d{1,2}',
  ).hasMatch(foldVietnamese(text));

  bool get asksPersonalSchedule =>
      image == null &&
      RegExp(
        r'\b(?:lich (?:(?:dang ky|dat phong) )?cua (?:minh|toi|em)|'
        r'lich ngay \d{1,2} \d{1,2}(?: \d{4})? cua (?:minh|toi|em)|'
        r'(?:minh|toi|em) (?:da )?(?:co|dat|dang ky) (?:lich|ca|dang ky)|'
        r'(?:da dat|da dang ky) (?:ca|phong|thiet bi) nao|'
        r'(?:hom nay|ngay mai|mai|ngay mot) co (?:lich|ca)|'
        r'ca (?:dang ky )?(?:tiep theo|ke tiep|sap toi)|chung nao toi luot|'
        r'lich sap toi|da dat gi)\b',
      ).hasMatch(normalizeBookingQuestion(text));

  bool get asksExplicitScheduleDate {
    if (image != null || !mentionsCalendarDate || asksBookingStatus) {
      return false;
    }
    final question = normalizeBookingQuestion(text);
    return !RegExp(
          r'con phong|phong nao|trong|tim phong|(?:muon|can) dat phong|bao cao|su co|cong viec',
        ).hasMatch(question) &&
        ((afterSchedule && previousRoomSearch == null) || asksPersonalSchedule);
  }

  ChatReply? reply;
  bool confirmed = false;
}
