import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/availability_question.dart';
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

  static bool _wantsEquipment(String text) =>
      (text.contains('thiet bi') || equipmentKindIn(text) != null) &&
      RegExp(r'\b(?:con|trong|tim|dung duoc|su dung duoc|dang ky duoc)\b')
          .hasMatch(text) &&
      !RegExp(
        r'\b(?:bao cao|su co|hong|hu|huong dan|the nao|ra sao|duyet|tu choi)\b',
      ).hasMatch(text);

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    if (message.toolSearch case final query?) {
      return _search(query, today, question: '', rank: message.rank);
    }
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
    final selectedCode = teacher ? courseCodeIn(text) : null;
    final sameTopic = previous != null && !_otherTopic.hasMatch(text);
    final reference = sameTopic && AvailabilityQuestion.referencesResult(text);
    final resizing =
        sameTopic &&
        !previous.isEquipment &&
        (AvailabilityQuestion.targetSize(text) != null ||
            RegExp(r'\bsi so (?:tang|giam|them|bot)\b').hasMatch(text));
    final followUp =
        sameTopic &&
        (reference ||
            resizing ||
            selectedCode != null ||
            _followUp.hasMatch(text) ||
            AvailabilityQuestion.correction.hasMatch(text) ||
            RegExp(
              r'^(?:tu ca|ca nao cung duoc|van nhu cu|bot|them|giam|tang|tru ca|buoi toi|toi mai|toi nay|doi thanh|doi sang|chuyen sang|hai muoi|\d+\s*(?:h|gio|chuc))\b',
            ).hasMatch(text));
    final wantsEquipment = _wantsEquipment(text);
    final wantsShift = _bookShift.hasMatch(text) && !_otherTopic.hasMatch(text);
    final computerSpace =
        RegExp(r'\b(?:can|kiem|tim|muon|con)\b').hasMatch(text) &&
        RegExp(r'\bcho (?:ngoi|code|hoc|lam|thuc hanh)\b').hasMatch(text) &&
        (RegExp(r'\b(?:may tinh|phong may|lab)\b').hasMatch(text) ||
            RegExp(r'\bcho ngoi (?:de )?(?:code|lap trinh)\b')
                .hasMatch(text)) &&
        !RegExp(r'\b(?:thu vien|laptop|may rieng|khong can may)\b')
            .hasMatch(text) &&
        !RegExp(r'\b(?:su co|bao cao|hong|hu|huong dan)\b').hasMatch(text);
    final wantsRoom =
        computerSpace ||
        (_directAvailability.hasMatch(text) && !_otherTopic.hasMatch(text)) ||
        (RegExp(r'\b(?:phong|lab)\b').hasMatch(text) &&
            !RegExp(r'\b(?:bao cao|su co|huong dan|the nao|lam sao)\b')
                .hasMatch(text) &&
            RegExp(
              r'\b(?:trong|con phong|phong nao (?:dung|dat|su dung) duoc|con cho|phong nao phu hop|tim (?:giup (?:minh|em) )?phong|can phong|con lab|(?:phong|lab) nao.*\bcho|'
              r'(?:muon|can)\s+(?:dat|dang ky)\s+(?:(?:mot|1)\s+)?phong)\b',
            ).hasMatch(text));
    if (previous != null && _unfinishedRequest.hasMatch(text)) {
      return clarify(previous, teacher: teacher);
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

    final dayText = reference
        ? text.replaceFirst(
            RegExp(
              r'\b(phong|cai|lua chon|phuong an|thiet bi)(?: may)? thu (?:hai|ba|tu|nam|[2-7])\b',
            ),
            '',
          )
        : text;
    final dayPattern = RegExp(
      r'ngay\s*(?:\d|mung|mong|mai|kia|mot|hom sau|ke tiep|tiep theo|sau|truoc)|'
      r'\bmai\b|\bnay\b|\bthu\s*(?:hai|ba|tu|nam|sau|bay|[2-7])\b|chu nhat|tuan|thang|\d\s*/\s*\d',
    );
    final days = dayText
        .split(AvailabilityQuestion.correction)
        .where(dayPattern.hasMatch);
    final requestedDay = days.lastOrNull;
    final switchDevice =
        previous?.isEquipment == true &&
        wantsEquipment &&
        RegExp(r'^(?:the|vay) con\b').hasMatch(text);
    final activeSearch =
        followUp ||
            wantsShift ||
            switchDevice ||
            (wantsEquipment && text.startsWith('con '))
        ? previous
        : null;
    final isEquipment =
        wantsEquipment || (!wantsRoom && activeSearch?.isEquipment == true);
    final computerRoomsOnly =
        !isEquipment &&
        (wantsRoom
            ? (computerSpace ||
                      RegExp(r'\b(?:phong may|lab)\b').hasMatch(text)) &&
                  !text.contains('thu vien')
            : activeSearch?.computerRoomsOnly == true);
    final question = AvailabilityQuestion(
      isEquipment ? text.replaceAll('may chieu', 'thiet bi') : text,
      activeSearch,
    );
    final selection = question.selection;
    final changedClass =
        selectedCode != null && selectedCode != activeSearch?.courseCode;
    final people = question.people;
    final query = AvailabilitySearch(
      date: requestedDay != null
          ? readBookingDate(requestedDay, today)
          : activeSearch?.date,
      shift: selection.shift,
      shiftIndices: selection.indices,
      people: isEquipment
          ? null
          : people ??
                (question.rejectsCount ||
                        changedClass && activeSearch?.courseCode != null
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
    );
    final who = teacher ? 'Thầy cô' : 'Bạn';
    if (question.evening) {
      return ChatReply(
        ChatReplyType.unknown,
        'Hiện chưa có ca tối. $who muốn xem ca 4 (${bookingStartTimes.last}–${bookingEndTimes.last}) hay chọn ca khác?',
        roomSearch: query,
      );
    }
    Set<String>? keys;
    if (reference) {
      // The cards group slots by booking key, preserving first appearance.
      final prior = message.previousAssets.map((e) => e.slot.asset).toSet();
      final ordinal = question.ordinal;
      final position = switch (ordinal) {
        -1 => prior.length,
        0 when prior.length == 1 => 1,
        _ => ordinal,
      };
      if (prior.isEmpty ||
          (position != null && (position < 1 || position > prior.length))) {
        return ChatReply(
          ChatReplyType.unknown,
          prior.isEmpty
              ? '$who muốn xem tài nguyên nào? Hãy tìm lại để có danh sách mới nhé.'
              : '$who muốn xem lựa chọn số mấy trong danh sách vừa rồi?',
          roomSearch: query,
          availableAssets: message.previousAssets,
        );
      }
      keys = position == null ? prior : {prior.elementAt(position - 1)};
    }
    return _search(query, today, keys: keys, question: text);
  }

  Future<ChatReply> _search(
    AvailabilitySearch query,
    DateTime today, {
    Set<String>? keys,
    required String question,
    String? rank,
  }) async {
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
    final who = student ? 'Bạn' : 'Thầy cô';
    final listener = student ? 'bạn' : 'thầy cô';
    var minimum = bookings.groupSettings.minimumStudents;
    if (student && !isEquipment && people != null && bookings.liveGroups) {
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
    if (!isEquipment && people != null && people < (student ? minimum : 1)) {
      return ChatReply(
        ChatReplyType.text,
        student
            ? 'Sinh viên cần ít nhất $minimum người để đăng ký phòng máy.'
            : 'Thầy cô cho em biết sĩ số lớn hơn 0 nhé.',
        roomSearch: query,
      );
    }
    if (date != null && date.isBefore(today)) {
      return ChatReply(
        ChatReplyType.text,
        'Ngày đó đã qua. $who muốn tìm $resource cho ngày nào khác?',
        roomSearch: query,
      );
    }
    if (date == null || shift == null) {
      return clarify(query, teacher: !student);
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
            'Thầy cô muốn tìm phòng cho lớp học phần nào ạ?',
            courses: courses,
            roomSearch: query,
          );
        }
        if (selected == null) {
          return ChatReply(
            ChatReplyType.text,
            'Em chưa thấy lớp học phần được phân công. Thầy cô có thể cho biết số người để xem phòng trống.',
            roomSearch: query,
          );
        }
        if (people == null) {
          return ChatReply(
            ChatReplyType.text,
            'Lớp ${selected.code} có bao nhiêu sinh viên? Em sẽ lọc phòng đủ chỗ.',
            roomSearch: query,
          );
        }
      } catch (_) {
        return ChatReply(
          ChatReplyType.error,
          'Em chưa tải được lớp học phần. Thầy cô thử lại nhé.',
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
    final shifts = query.selectedShifts;
    if (shifts.every((index) => bookings.hasStarted(date, index))) {
      return ChatReply(
        ChatReplyType.text,
        'Ca $listener chọn đã bắt đầu hoặc đã qua. $who muốn xem ca khác không?',
        roomSearch: query,
      );
    }
    try {
      final (assets: found, :conflictingShifts) = await bookings
          .findAvailableAssets(
            catalog: loadCatalog(),
            date: date,
            shifts: shifts,
            people: people ?? (student ? minimum : 1),
            isRoom: !isEquipment,
            matches: (asset) =>
                (keys == null || keys.contains(asset.bookingKey)) &&
                (!computerRoomsOnly ||
                    !bookingAssetNameMatches(asset.name, 'thu vien')) &&
                (assetName == null ||
                    bookingAssetNameMatches(asset.name, assetName)),
          );
      var results = found;
      if (!isEquipment &&
          found.isNotEmpty &&
          (rank != null ||
              keys != null &&
                  RegExp(r'\b(?:rong|lon|nhieu cho|nho) nhat\b')
                      .hasMatch(question))) {
        final smallest = rank == 'smallest' || question.contains('nho nhat');
        final capacity = found
            .map((e) => e.asset.capacity)
            .reduce((a, b) => (smallest ? a < b : a > b) ? a : b);
        results = found.where((e) => e.asset.capacity == capacity).toList();
      }
      final tomorrow = DateTime(today.year, today.month, today.day + 1);
      final day = date == today
          ? 'hôm nay'
          : date == tomorrow
          ? 'ngày mai'
          : 'ngày ${date.day}/${date.month}/${date.year}';
      final numbers = shifts.map((i) => i + 1).join(', ');
      final when = query.shiftIndices.isNotEmpty
          ? 'ca $numbers $day'
          : switch (shift) {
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
      final group = people == null
          ? ''
          : student
          ? ' cho nhóm $people người'
          : ' cho lớp $people người';
      final assistant = student ? 'mình' : 'em';
      final summary = results.isEmpty
          ? '$opening chưa có $resource trống phù hợp$group. '
                '${shifts.length == 1 ? "$who muốn xem ca nào khác trong ngày?" : "$who muốn tìm vào ngày nào khác?"}'
          : '$opening, $assistant tìm được ${results.length} lựa chọn${isEquipment ? ' thiết bị' : ''}$group.';
      final details = <String>[
        if (keys != null && !isEquipment)
          for (final asset in {
            for (final row in results) row.slot.asset: row.asset,
          }.values)
            '${asset.name} · ${asset.capacity} chỗ',
        if (query.shiftIndices.isNotEmpty && !isEquipment && results.isNotEmpty)
          for (final i in shifts)
            if (!conflictingShifts.contains(i) && !bookings.hasStarted(date, i))
              'Ca ${i + 1} có ${results.where((row) => row.slot.index == i).length} phòng trống phù hợp.',
      ];
      final answer = [summary, ...details].join('\n');
      final blocked = conflictingShifts
          .map((index) => 'Ca ${index + 1}')
          .join(', ');
      final conflictDetail = '$blocked trùng với đăng ký phòng của $listener';
      return ChatReply(
        results.isEmpty ? ChatReplyType.text : ChatReplyType.availability,
        switch (conflictingShifts.length) {
          0 => answer,
          final count when count == shifts.length =>
            '$conflictDetail $day. $who muốn xem ca khác không?',
          _ => '$answer\n$conflictDetail.',
        },
        availableAssets: results,
        roomSearch: query,
      );
    } catch (_) {
      return ChatReply(
        ChatReplyType.error,
        '${student ? 'Mình' : 'Em'} chưa tải được lịch $resource. $who thử lại sau một lát nhé.',
        roomSearch: query,
      );
    }
  }

  static ChatReply clarify(AvailabilitySearch query, {bool teacher = false}) {
    final who = teacher ? 'Thầy cô' : 'Bạn';
    return ChatReply(ChatReplyType.unknown, switch ((query.date, query.shift)) {
      (null, null) =>
        '$who muốn tìm ${query.isEquipment ? 'thiết bị' : 'phòng'} ngày nào và ca mấy?',
      (null, _) =>
        '$who muốn tìm ${query.isEquipment ? 'thiết bị' : 'phòng'} ngày nào?',
      (_, null) =>
        '$who muốn xem ca sáng, trưa, chiều hay cả ngày? '
            '$who cũng có thể nói số ca, ví dụ “ca 3”.',
      _ =>
        query.isEquipment
            ? '$who muốn đổi thiết bị, ngày hay ca?'
            : '$who muốn đổi ngày, ca hay số người?',
    }, roomSearch: query);
  }
}
