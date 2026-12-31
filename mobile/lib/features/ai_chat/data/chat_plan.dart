import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_tool_call.dart';
import 'package:uth_room_booking/features/ai_chat/models/availability_question.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

/// Classify by structure before a local repository can consume only one clause.
/// Keep simple requests, explicit UI selections and private drafts on device.
class ChatPlan {
  ChatPlan(this.message, this.role)
    : words = normalizeBookingQuestion(message.text).split(' ');
  final ChatMessage message;
  final UserRole role;
  final List<String> words;

  AvailabilitySearch? get active =>
      message.previousRoomSearch ?? message.recentSearch;

  late final String? _calendarTool = _readCalendarTool();

  String? _readCalendarTool() {
    final index = words.indexOf('lich');
    if (role == UserRole.technician ||
        index < 0 ||
        words
            .skip(index + 1)
            .any(const {'minh', 'toi', 'em', 'tui'}.contains)) {
      return null;
    }
    final subject = words
        .skip(index + 1)
        .skipWhile(const {'su', 'dung', 'cua', 'dat', 'muon'}.contains)
        .take(2);
    if (subject.firstOrNull == 'thiet' ||
        equipmentKindIn(subject.join(' ')) != null) {
      return 'search_equipment';
    }
    return const {'phong', 'lab', 'may'}.contains(subject.firstOrNull)
        ? 'search_available_rooms'
        : null;
  }

  bool get assetCalendar => _calendarTool != null;

  late final String? _namedEquipment = equipmentKindIn(message.text);

  bool get combined =>
      !assetCalendar &&
      words.contains('lich') &&
      (_namedEquipment != null ||
          words.any(const {'phong', 'lab', 'thiet', 'may'}.contains)) &&
      words.any(const {'va', 'roi', 'neu', 'thi', 'dong'}.contains);

  bool get ambiguousCalendar =>
      assetCalendar && !words.any(const {'trong', 'ranh', 'nguoi'}.contains);

  bool get sizeEdit =>
      active?.isEquipment == false &&
      role != UserRole.technician &&
      words.any(
        const {'nguoi', 'ban', 'dua', 'sv', 'si', 'nhom', 'lop'}.contains,
      ) &&
      (words.any((w) => int.tryParse(w) != null) ||
          words.any(const {'cu', 'truoc', 'dau', 'lai'}.contains)) &&
      !words.any(
        const {
          'lich',
          'don',
          'bao',
          'thiet',
          'phong',
          'ca',
          'ngay',
          'mai',
          'tuan',
          'sang',
          'chieu',
          'toi',
          'gio',
          'may',
          'thang',
          'thu',
        }.contains,
      );

  // Only handle complete, unambiguous edits locally. Validate them through
  // the same role and parameter checks as remote plans.
  ChatMessage? get localEdit {
    if (role == UserRole.technician) {
      if (words.contains('chua') &&
          words.contains('hoan') &&
          words.any(const {'thanh', 'tat'}.contains) &&
          words.every(
            const {
              'xem',
              'nhung',
              'cac',
              'viec',
              'cong',
              'chua',
              'hoan',
              'thanh',
              'tat',
            }.contains,
          )) {
        return ChatToolCall.decode(
          {
            'intent': 'tool_call',
            'name': 'get_technician_tasks',
            'args': {'status': 'unfinished'},
          },
          role,
          message,
          planned: true,
        );
      }
      return null;
    }
    if (active == null) return null;
    if (sizeEdit &&
        message.previousPeople != null &&
        words.any(const {'cu', 'truoc'}.contains) &&
        (words.contains('nguoi') ||
            words.contains('si') && words.contains('so')) &&
        words.every(
          const {
            'lay',
            'dung',
            'quay',
            've',
            'giu',
            'lai',
            'si',
            'so',
            'nguoi',
            'cu',
            'truoc',
            'do',
            'nhu',
            'nhe',
          }.contains,
        )) {
      return _edit({'restorePeople': true});
    }
    if (message.previousRoomSearch != null &&
        words.first == 'ca' &&
        !message.text.contains('-') &&
        !message.text.contains('–') &&
        !message.text.contains('/') &&
        !message.text.contains('→')) {
      final shifts = <int>[];
      for (final word in words) {
        if (const {'ca', 'va', 'hoac'}.contains(word)) continue;
        final value = int.tryParse(word);
        if (value == null || value < 1 || value > 4) return null;
        shifts.add(value);
      }
      if (shifts.length > 1 &&
          shifts.toSet().length == shifts.length &&
          (message.text.contains(',') ||
              words.contains('va') ||
              words.contains('hoac'))) {
        return _edit({'shifts': shifts});
      }
    }
    if (!sizeEdit ||
        !words.contains('nguoi') ||
        message.text.contains('-') ||
        message.text.contains('+') ||
        message.text.contains('/')) {
      return null;
    }
    final counts = words.map(int.tryParse).nonNulls.toList();
    if (counts.length != 1 ||
        words.any(
          (w) =>
              int.tryParse(w) == null &&
              !const {
                'neu',
                'chi',
                'con',
                'nguoi',
                'thi',
                'sao',
                'vay',
                'nhe',
                'thoi',
                'nhom',
                'minh',
                'la',
                'doi',
                'thanh',
                'si',
                'so',
                'co',
                'a',
                'duoc',
              }.contains(w),
        )) {
      return null;
    }
    return _edit({'people': counts.single});
  }

  ChatMessage? _edit(Map<String, Object> changes) => ChatToolCall.decode(
    {
      'intent': 'tool_call',
      'name': active!.isEquipment
          ? 'search_equipment'
          : 'search_available_rooms',
      'args': {'reuse': true, ...changes},
    },
    role,
    message,
    planned: true,
  );

  ChatReply get clarification {
    if (_calendarTool == 'search_equipment') {
      return const ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn tìm thiết bị nào còn trống vào ngày và ca nào?',
        retainsContext: true,
      );
    }
    if (assetCalendar) {
      return const ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn xem lịch của phòng nào, hay tìm các phòng còn trống? Nếu đã chọn phòng, bạn gửi mình mã phòng nhé.',
        retainsContext: true,
      );
    }
    if (sizeEdit) {
      return ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn đổi tổng số người hay thêm bớt người trong nhóm${active?.people == null ? '' : ' đang có ${active!.people} người'}?',
        retainsContext: true,
      );
    }
    if (combined) {
      return const ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn mình kiểm tra lịch cá nhân rồi tìm chỗ trống cùng ngày cho ca nào?',
        retainsContext: true,
      );
    }
    return clarify;
  }

  bool get needsPlan {
    if (message.preferLocal ||
        message.hadImage ||
        message.image != null ||
        message.room != null ||
        message.isCancelled ||
        message.text.length > 500 ||
        message.previousTopic == ChatTopic.personLookup) {
      return false;
    }
    if (message.answersBookingSelection ||
        message.asksPreviousScheduleLocation) {
      return false;
    }
    if (combined || assetCalendar || sizeEdit) return true;
    final tech = role == UserRole.technician;
    final history = message.previousRoomSearch ?? message.recentSearch;
    final resource = words.any(
      const {'phong', 'lab', 'may', 'ca', 'nguoi', 'nhom', 'lich'}.contains,
    );
    if (!tech && !resource && history == null) return false;
    if (!tech &&
        history != null &&
        message.previousRoomSearch == null &&
        !resource &&
        !words.any(
          const {
            'cu',
            'truoc',
            'do',
            'doi',
            'tuan',
            'them',
            'bot',
            'tang',
            'giam',
            'nham',
            'nhat',
            'mai',
            'chieu',
            'sang',
          }.contains,
        )) {
      return false;
    }
    final modifiers = words
        .where(
          const {
            'them',
            'bot',
            'tang',
            'giam',
            'doi',
            'tru',
            'ngoai',
            'nham',
            'khong',
            'chua',
          }.contains,
        )
        .length;
    final numbers = words.where((w) => int.tryParse(w) != null).length;
    final periods = words
        .where(const {'sang', 'trua', 'chieu', 'toi'}.contains)
        .length;
    if (tech) {
      return words.contains('qua') ||
          words.contains('ngay') && numbers > 0 ||
          words.contains('chua') && words.contains('hoan') ||
          words.contains('tuan') ||
          modifiers > 1;
    }
    return words.contains('nham') ||
        words.contains('tru') ||
        words.contains('ngoai') ||
        modifiers > 1 ||
        periods > 1 && modifiers > 0 ||
        words.contains('khong') && words.contains('phai') ||
        history != null && words.contains('tuan') ||
        numbers >= 2 &&
            words.contains('ca') &&
            (message.text.contains(',') || words.contains('va')) ||
        history != null &&
            (message.previousRoomSearch == null || words.contains('nhat')) ||
        resource &&
            words.contains('nhat') &&
            words.any(const {'du', 'nho', 'lon', 'rong'}.contains);
  }

  static const clarify = ChatReply(
    ChatReplyType.unknown,
    'Mình chưa xác định được đầy đủ điều kiện. Bạn muốn kiểm tra mục nào trước?',
    retainsContext: true,
  );

  Future<ChatReply> execute(Map data, ChatRepository local) async {
    final steps = data['steps'];
    if (data['intent'] != 'read_plan' ||
        steps is! List ||
        steps.isEmpty ||
        steps.length > 2 ||
        message.isCancelled) {
      return clarification;
    }
    if (assetCalendar || sizeEdit) {
      if (steps.length != 1 || steps.first is! Map) return clarification;
      final step = steps.first as Map;
      if (step['name'] != (_calendarTool ?? 'search_available_rooms')) {
        return clarification;
      }
      final args = step['args'];
      if (args is! Map ||
          (assetCalendar &&
              args.keys.any(
                const {
                  'reuse',
                  'offsetDays',
                  'onlyFree',
                  'changes',
                  'delta',
                  'restorePeople',
                }.contains,
              ))) {
        return clarification;
      }
      if (sizeEdit &&
          (args['reuse'] != true ||
              args.length != 2 ||
              !args.keys.every(
                const {'reuse', 'people', 'changes', 'restorePeople'}.contains,
              ))) {
        return clarification;
      }
    }
    final commands = <ChatMessage>[];
    for (final step in steps) {
      if (step is! Map ||
          (step['args'] is Map &&
              step['args'].containsKey('restorePeople') &&
              !sizeEdit)) {
        return clarification;
      }
      final cmd = ChatToolCall.decode(step, role, message, planned: true);
      if (cmd == null) return clarification;
      commands.add(cmd);
    }
    if (commands.length == 1) {
      if (combined || steps.first['args']['onlyFree'] == true) {
        return clarification;
      }
      return local.replyTo(commands.single);
    }
    if (!combined) return clarification;
    final search = commands.last.toolSearch;
    final day = steps.first['args']['date'];
    if (steps.first['name'] != 'get_my_schedule' ||
        search == null ||
        (_namedEquipment != null &&
            !words.any(const {'phong', 'lab'}.contains) &&
            (!search.isEquipment ||
                equipmentKindIn(search.assetName ?? '') != _namedEquipment)) ||
        day == null ||
        search.date?.toIso8601String().split('T').first != day) {
      return clarify;
    }
    final text = foldBookingShiftWords(message.text);
    if (ChatToolCall.explicitDate.hasMatch(text)) {
      final dayText = text
          .split(AvailabilityQuestion.correction)
          .lastWhere(ChatToolCall.explicitDate.hasMatch);
      final now = BookingStore.campusNow;
      final requested = readBookingDate(
        dayText,
        DateTime(now.year, now.month, now.day),
      );
      if (requested != search.date) return clarification;
    }
    final schedule = await local.replyTo(commands.first);
    if (message.isCancelled ||
        schedule.type != ChatReplyType.schedule ||
        schedule.scheduleDay != search.date) {
      return schedule;
    }
    final busy = schedule.bookings
        .where((b) => b.status.holdsSlot && b.slot.date == search.date)
        .map((b) => b.slot.index)
        .toSet();
    final onlyFree =
        steps.last['args']['onlyFree'] == true ||
        words.contains('ranh') ||
        words.contains('neu');
    var command = commands.last;
    if (onlyFree && busy.isNotEmpty && search.shift != null) {
      final kept = search.selectedShifts
          .where((i) => !busy.contains(i))
          .toList();
      if (kept.isEmpty) {
        return ChatReply(
          ChatReplyType.schedule,
          '${schedule.text} Các ca bạn chọn đều trùng lịch.',
          bookings: schedule.bookings,
          scheduleDay: search.date,
          roomSearch: search,
        );
      }
      if (kept.length != search.selectedShifts.length) {
        command = ChatMessage(
          '',
          toolSearch: search.withShifts(kept),
          rank: command.rank,
        );
      }
    }
    final result = await local.replyTo(command);
    final options = result.availableAssets;
    final next =
        result.type != ChatReplyType.availability ||
            options.isEmpty ||
            result.text.trimRight().endsWith('?')
        ? null
        : options.length == 1
        ? 'Bạn muốn xem chi tiết lựa chọn này không?'
        : 'Bạn muốn xem chi tiết ${search.isEquipment ? 'thiết bị' : 'phòng'} nào?';
    return ChatReply(
      result.type,
      [schedule.text, result.text, ?next].join('\n'),
      bookings: schedule.bookings,
      scheduleDay: schedule.scheduleDay,
      roomSearch: result.roomSearch,
      availableAssets: result.availableAssets,
      courses: result.courses,
    );
  }
}
