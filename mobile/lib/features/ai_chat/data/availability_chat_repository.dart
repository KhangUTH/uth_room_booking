import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

class AvailabilityChatRepository implements ChatRepository {
  const AvailabilityChatRepository(this.local, this.bookings, this.loadCatalog);

  final ChatRepository local;
  final BookingController bookings;
  final Future<AssetCatalog> Function() loadCatalog;

  static final _followUp = RegExp(
    r'^(?:(?:ban hay|hay|the|vay|con|doi sang|chuyen sang|chuyen qua|thu|xem thu|neu la|lay)\s+){0,3}'
    r'(?:(?:minh|toi|em)\s+)?(?:muon\s+)?(?:(?:xem|chon|doi sang)\s+)?'
    r'(?:ca\s*\d|ca cuoi|luot cuoi|(?:(?:buoi|ca)\s+)?(?:sang|trua|chieu)|ngay|mai|hom nay|thu|chu nhat|'
    r'(?:nhom (?:minh|toi|em) )?(?:co )?\d+\s*(?:nguoi|ban|sinh vien|sv))',
  );
  static final _unfinishedRequest = RegExp(
    r'^(?:(?:minh|toi|em)\s+)?muon(?:\s+(?:xem|chon))?[?.!… ]*$',
  );
  static final _otherTopic = RegExp(
    r'\b(?:lich (?:cua|da dang ky|dang ky cua)|bao cao|su co|thiet bi|cong viec|truong|(?:minh|toi) co ca)\b',
  );
  static final _directAvailability = RegExp(
    r'(?:^|\s)con (?:co )?(?:phong(?: may)?|may)(?:\s+(?:nao|khong|trong))*[?.! ]*$|'
    r'^phong may nao con trong[?.! ]*$',
  );
  static final _bookShift = RegExp(
    r'(?:^|\b(?:muon|can|xin)\s+)(?:dat|dang ky)\s+(?:ca|buoi)\b',
  );

  static bool _isFollowUp(ChatMessage message, String text) =>
      !message.asksBookingStatus &&
      message.previousRoomSearch != null &&
      (_followUp.hasMatch(text) || _unfinishedRequest.hasMatch(text)) &&
      !_otherTopic.hasMatch(text);

  static bool _wantsEquipment(String text) =>
      (text.contains('thiet bi') || equipmentKindIn(text) != null) &&
      RegExp(r'\b(?:con|trong|tim|dung duoc|su dung duoc|dang ky duoc)\b')
          .hasMatch(text) &&
      !RegExp(
        r'\b(?:bao cao|su co|hong|hu|huong dan|the nao|ra sao|duyet|tu choi)\b',
      ).hasMatch(text);

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    final folded = foldBookingShiftWords(message.text.trim());
    final text = RegExp(r'\bcon pm (?:nao )?trong\b').hasMatch(folded)
        ? folded.replaceFirst(RegExp(r'\bcon pm\b'), 'con phong may')
        : folded;
    if (message.image != null ||
        message.asksBookingStatus ||
        message.asksPersonalSchedule) {
      return local.replyTo(message);
    }
    final previous = message.previousRoomSearch;
    final teacher = bookings.role == UserRole.teacher;
    final course = teacher
        ? RegExp(r'\b(?:lop|lop hoc phan) ([a-z]+\d+[a-z0-9]*)\b')
              .firstMatch(text)
        : null;
    final followUp =
        _isFollowUp(message, text) || (course != null && previous != null);
    final wantsEquipment = _wantsEquipment(text);
    final wantsShift = _bookShift.hasMatch(text) && !_otherTopic.hasMatch(text);
    final wantsRoom =
        (_directAvailability.hasMatch(text) && !_otherTopic.hasMatch(text)) ||
        (RegExp(r'\b(?:phong|lab)\b').hasMatch(text) &&
            !RegExp(r'\b(?:bao cao|su co|huong dan|the nao|lam sao)\b')
                .hasMatch(text) &&
            RegExp(
              r'\b(?:trong|con phong|phong nao (?:dung|dat|su dung) duoc|con cho|phong nao phu hop|tim phong|(?:phong|lab) nao.*\bcho|'
              r'(?:muon|can)\s+(?:dat|dang ky)\s+(?:(?:mot|1)\s+)?phong)\b',
            ).hasMatch(text));
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    if (previous != null && _unfinishedRequest.hasMatch(text)) {
      return clarify(previous);
    }
    if (!wantsRoom && !wantsEquipment && !wantsShift && !followUp) {
      if (message.asksExplicitScheduleDate ||
          message.answersBookingSelection ||
          message.asksPreviousScheduleShift) {
        return local.replyTo(message);
      }
      final reply = await local.replyTo(message);
      if (reply.type != ChatReplyType.rooms &&
          reply.type != ChatReplyType.booking &&
          !(text.contains('phong') &&
              reply.type == ChatReplyType.schedule &&
              !RegExp(r'da dat|cua minh|cua toi|dang ky').hasMatch(text))) {
        return reply;
      }
    }

    final mentionsDay = RegExp(
      r'ngay\s*(?:\d|mung|mong|mai|kia|mot|hom sau|ke tiep|tiep theo|sau|truoc)|'
      r'\bmai\b|\bnay\b|\bthu\s*(?:hai|ba|tu|nam|sau|bay|[2-7])\b|chu nhat|tuan|thang|\d\s*/\s*\d',
    ).hasMatch(text);
    final activeSearch =
        followUp || wantsShift || (wantsEquipment && text.startsWith('con '))
        ? previous
        : null;
    final isEquipment =
        wantsEquipment || (!wantsRoom && activeSearch?.isEquipment == true);
    final computerRoomsOnly =
        !isEquipment &&
        (wantsRoom
            ? RegExp(r'\b(?:phong may|lab)\b').hasMatch(text) &&
                  !text.contains('thu vien')
            : activeSearch?.computerRoomsOnly == true);
    final ca = RegExp(r'\bca\s*(\d+)\b').firstMatch(text);
    final index = int.tryParse(ca?.group(1) ?? '') ?? 0;
    final timeWords = text.replaceAll(RegExp(r'\b(?:doi|chuyen) sang\b'), ' ');
    final morning = RegExp(r'\bsang\b').hasMatch(timeWords);
    final afternoon = RegExp(r'\bchieu\b').hasMatch(timeWords);
    final clock = RegExp(
      r'\b(\d{1,2})(?:(?::|h)(\d{2})|h| gio)?\s*(am|pm)\b|\b(\d{1,2})(?:h|:| gio)(\d{2})?\b',
    ).firstMatch(timeWords);
    int? clockShift;
    if (clock != null) {
      var hour = int.parse(clock[1] ?? clock[4]!);
      final minute = int.parse(clock[2] ?? clock[5] ?? '0');
      final period = clock[3];
      if (period == 'pm' && hour < 12 ||
          period == null && afternoon && hour < 7) {
        hour += 12;
      }
      if (period == 'am' && hour == 12) hour = 0;
      final time = hour * 60 + minute;
      int minutes(String value) =>
          int.parse(value.substring(0, 2)) * 60 + int.parse(value.substring(3));
      if (minute < 60) {
        for (var i = 0; i < bookingStartTimes.length; i++) {
          if (time >= minutes(bookingStartTimes[i]) &&
              time < minutes(bookingEndTimes[i])) {
            clockShift = i;
            break;
          }
        }
      }
    }
    final shift = switch (text) {
      _ when ca != null && index >= 1 && index <= 4 =>
        RoomSearchShift.values[RoomSearchShift.ca1.index + index - 1],
      _ when clockShift != null =>
        RoomSearchShift.values[RoomSearchShift.ca1.index + clockShift],
      _ when clock != null => null,
      _
          when ca != null ||
              RegExp(r'buoi toi|toi nay|\d\s*(?:h\b|gio)').hasMatch(text) =>
        null,
      _ when text.contains('ca ngay') || text.contains('moi ca') =>
        RoomSearchShift.all,
      _ when RegExp(r'\b(?:ca cuoi|luot cuoi buoi)\b').hasMatch(text) =>
        RoomSearchShift.ca4,
      _ when morning && !afternoon => RoomSearchShift.morning,
      _ when text.contains('trua') => RoomSearchShift.ca3,
      _ when afternoon && !morning => RoomSearchShift.afternoon,
      _ => null,
    };
    final selectedCode = course?[1]?.toUpperCase();
    final changedClass =
        selectedCode != null && selectedCode != activeSearch?.courseCode;
    final people = _peopleIn(text);
    return _search(
      AvailabilitySearch(
        date: mentionsDay ? readBookingDate(text, today) : activeSearch?.date,
        shift:
            (clock != null && clockShift == null && ca == null) ||
                (ca != null && (index < 1 || index > 4)) ||
                RegExp(r'\bca\s+chua\b').hasMatch(text)
            ? null
            : shift ?? activeSearch?.shift,
        people: isEquipment
            ? null
            : people ??
                  (changedClass && activeSearch?.courseCode != null
                      ? null
                      : activeSearch?.people),
        courseCode: teacher && !isEquipment
            ? selectedCode ?? activeSearch?.courseCode
            : null,
        isEquipment: isEquipment,
        computerRoomsOnly: computerRoomsOnly,
        assetName: isEquipment
            ? (wantsEquipment
                      ? bookingAssetMention(text, equipmentOnly: true)
                      : null) ??
                  activeSearch?.assetName
            : null,
      ),
      today,
    );
  }

  static int? _peopleIn(String text) {
    final numeric = RegExp(r'\b(\d+)\s*(?:nguoi|ban|sinh vien|sv)\b')
        .firstMatch(text);
    if (numeric != null) return int.tryParse(numeric[1]!);
    const values = {
      'mot': 1,
      'hai': 2,
      'ba': 3,
      'bon': 4,
      'tu': 4,
      'nam': 5,
      'lam': 5,
      'sau': 6,
      'bay': 7,
      'tam': 8,
      'chin': 9,
      'muoi': 10,
    };
    final units = values.keys.where((word) => word != 'muoi').join('|');
    final spoken = RegExp(
      '\\b(?:($units) muoi(?: ($units))?|muoi(?: ($units))?|($units)) '
      '(?:nguoi|ban|sinh vien|sv)\\b',
    ).firstMatch(text);
    if (spoken == null) return null;
    return (values[spoken[1]] ?? (spoken[4] == null ? 1 : 0)) * 10 +
        (values[spoken[2] ?? spoken[3] ?? spoken[4]] ?? 0);
  }

  Future<ChatReply> _search(AvailabilitySearch query, DateTime today) async {
    final AvailabilitySearch(
      :date,
      :shift,
      :people,
      :isEquipment,
      :assetName,
      :computerRoomsOnly,
    ) = query;
    final resource = isEquipment ? 'thiết bị' : 'phòng';
    final student = bookings.role == UserRole.student;
    var minimum = BookingController.minimumStudentCount;
    if (student && !isEquipment && bookings.liveGroups) {
      try {
        minimum = await bookings.minimumForGroup();
      } catch (_) {
        return ChatReply(
          ChatReplyType.text,
          'Chưa tải được quy định đặt phòng. Bạn thử lại nhé.',
          roomSearch: query,
        );
      }
    }
    if (people != null && people < (student ? minimum : 1)) {
      return ChatReply(
        ChatReplyType.text,
        student
            ? 'Sinh viên cần ít nhất $minimum người để đăng ký phòng máy.'
            : 'Bạn cho mình số người lớn hơn 0 nhé.',
        roomSearch: query,
      );
    }
    if (date != null && date.isBefore(today)) {
      return ChatReply(
        ChatReplyType.text,
        'Ngày đó đã qua. Bạn muốn tìm $resource cho ngày nào khác?',
        roomSearch: query,
      );
    }
    if (date == null || shift == null) {
      return clarify(query);
    }
    if (!isEquipment &&
        bookings.role == UserRole.teacher &&
        (people == null || query.courseCode != null)) {
      try {
        final courses =
            await (bookings.store?.courses() ??
                Future.value(bookings.initialCourses));
        final selected = courses
            .where((c) => c.code.toUpperCase() == query.courseCode)
            .firstOrNull;
        if (selected == null && courses.isNotEmpty) {
          return ChatReply(
            ChatReplyType.text,
            'Thầy cô chọn lớp học phần để tìm phòng nhé.',
            courses: courses,
            roomSearch: query,
          );
        }
        if (selected == null) {
          return ChatReply(
            ChatReplyType.text,
            'Mình chưa thấy lớp học phần được phân công. Thầy cô có thể cho biết số người để xem phòng trống.',
            roomSearch: query,
          );
        }
        if (people == null) {
          return ChatReply(
            ChatReplyType.text,
            'Lớp ${selected.code} có bao nhiêu sinh viên? Mình sẽ lọc phòng đủ chỗ.',
            roomSearch: query,
          );
        }
      } catch (_) {
        return ChatReply(
          ChatReplyType.error,
          'Mình chưa tải được lớp học phần. Thầy cô thử lại nhé.',
          roomSearch: query,
        );
      }
    }
    if (!isEquipment && people == null) {
      return ChatReply(
        ChatReplyType.unknown,
        shift == RoomSearchShift.afternoon && date == today
            ? 'Chiều nay nhóm bạn có bao nhiêu người để mình tìm phòng máy đủ chỗ?'
            : 'Nhóm bạn có bao nhiêu người để mình lọc phòng đủ chỗ?',
        roomSearch: query,
      );
    }
    final shifts = switch (shift) {
      RoomSearchShift.all => [0, 1, 2, 3],
      RoomSearchShift.morning => [0, 1],
      RoomSearchShift.afternoon => [2, 3],
      _ => [shift.index - RoomSearchShift.ca1.index],
    };
    if (shifts.every((index) => bookings.hasStarted(date, index))) {
      return ChatReply(
        ChatReplyType.text,
        'Ca bạn chọn đã bắt đầu hoặc đã qua. Bạn muốn xem ca khác không?',
        roomSearch: query,
      );
    }
    try {
      final (assets: results, :conflictingShifts) = await bookings
          .findAvailableAssets(
            catalog: loadCatalog(),
            date: date,
            shifts: shifts,
            people: people ?? (student ? minimum : 1),
            isRoom: !isEquipment,
            matches: (asset) =>
                (!computerRoomsOnly ||
                    !bookingAssetNameMatches(asset.name, 'thu vien')) &&
                (assetName == null ||
                    bookingAssetNameMatches(asset.name, assetName)),
          );
      final tomorrow = DateTime(today.year, today.month, today.day + 1);
      final day = date == today
          ? 'hôm nay'
          : date == tomorrow
          ? 'ngày mai'
          : 'ngày ${date.day}/${date.month}/${date.year}';
      final when = switch (shift) {
        RoomSearchShift.all => day,
        RoomSearchShift.morning =>
          date == today
              ? 'sáng nay'
              : date == tomorrow
              ? 'sáng mai'
              : 'sáng $day',
        RoomSearchShift.afternoon =>
          date == today
              ? 'chiều nay'
              : date == tomorrow
              ? 'chiều mai'
              : 'chiều $day',
        _ => 'ca ${shifts.single + 1} $day',
      };
      final opening = '${when[0].toUpperCase()}${when.substring(1)}';
      final group = people == null ? '' : ' cho nhóm $people người';
      final summary = results.isEmpty
          ? '$opening chưa có $resource trống phù hợp$group. '
                '${shifts.length == 1 ? "Bạn muốn xem ca nào khác trong ngày?" : "Bạn muốn mình tìm vào ngày nào khác?"}'
          : '$opening có ${results.length} lựa chọn${isEquipment ? ' thiết bị' : ''}$group.';
      final blocked = conflictingShifts
          .map((index) => 'Ca ${index + 1}')
          .join(', ');
      final conflictDetail = '$blocked trùng với đăng ký phòng của bạn';
      return ChatReply(
        results.isEmpty ? ChatReplyType.text : ChatReplyType.availability,
        switch (conflictingShifts.length) {
          0 => summary,
          final count when count == shifts.length =>
            '$conflictDetail $day. Bạn muốn xem ca khác không?',
          _ => '$summary\n$conflictDetail.',
        },
        availableAssets: results,
        roomSearch: query,
      );
    } catch (_) {
      return ChatReply(
        ChatReplyType.error,
        'Mình chưa tải được lịch $resource. Bạn thử lại sau một lát nhé.',
        roomSearch: query,
      );
    }
  }

  static ChatReply clarify(
    AvailabilitySearch query,
  ) => ChatReply(ChatReplyType.unknown, switch ((query.date, query.shift)) {
    (null, null) =>
      'Bạn muốn tìm ${query.isEquipment ? 'thiết bị' : 'phòng'} ngày nào và ca mấy?',
    (null, _) =>
      'Bạn muốn tìm ${query.isEquipment ? 'thiết bị' : 'phòng'} ngày nào?',
    (_, null) =>
      'Bạn muốn xem ca sáng, trưa, chiều hay cả ngày? '
          'Bạn cũng có thể nói số ca, ví dụ “ca 3”.',
    _ =>
      query.isEquipment
          ? 'Bạn muốn đổi thiết bị, ngày hay ca?'
          : 'Bạn muốn đổi ngày, ca hay số người?',
  }, roomSearch: query);
}
