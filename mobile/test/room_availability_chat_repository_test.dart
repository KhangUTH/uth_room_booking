import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/data/availability_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/booking_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

import 'fixtures/mock_chat_repository.dart';

class _Store extends BookingStore {
  _Store(super.client);

  @override
  Future<List<CourseSection>> courses() async => [
    (code: 'CN2302E', name: 'Lập trình Web'),
  ];

  DateTime? requestedDay;
  DateTime? requestedBookingsDay;
  int historyCalls = 0;
  bool offline = false;
  List<({String id, Booking booking})> own = [];

  @override
  Future<Set<BookingSlot>> busySlots(DateTime day) async {
    if (offline) throw Exception('network');
    requestedDay = day;
    return {(date: day, asset: 'busy', index: 2)};
  }

  @override
  Future<List<({String id, Booking booking})>> history() async {
    historyCalls++;
    return own;
  }

  @override
  Future<List<({String id, Booking booking})>> bookingsOn(DateTime day) async {
    requestedBookingsDay = day;
    return own.where((entry) => entry.booking.slot.date == day).toList();
  }
}

void main() {
  ({DateTime? date, RoomSearchShift? shift, int? people}) roomFields(
    AvailabilitySearch? search,
  ) => (date: search?.date, shift: search?.shift, people: search?.people);

  test('chuyển từ lịch cá nhân sang tìm phòng và giữ ca hỏi tiếp', () async {
    var modelCalls = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/functions/v1/classify-uth-chat');
        modelCalls++;
        return http.Response('{}', 503);
      }),
    );
    addTearDown(client.dispose);
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final store = _Store(client);
    final bookings = BookingController(
      today: today,
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(bookings.close);
    const room = (
      id: 'free',
      name: 'Phòng máy H509',
      detail: 'Tầng 5',
      capacity: 32,
      slots: [
        SlotStatus.free,
        SlotStatus.free,
        SlotStatus.free,
        SlotStatus.free,
      ],
    );
    final library = (
      id: 'library',
      name: 'Phòng thư viện',
      detail: 'Tầng 1',
      capacity: 20,
      slots: room.slots,
    );
    final availability = AvailabilityChatRepository(
      BookingChatRepository(loadSchedule: (_) async => []),
      bookings,
      () async => (
        rooms: [room, library],
        equipment: <BookingAsset>[],
        roomsUnavailableToTeachers: <String>{},
      ),
    );
    final chat = ChatController(GeminiChatRepository(client, availability));
    addTearDown(chat.close);

    final fallback = await GeminiChatRepository(client, availability).replyTo(
      ChatMessage('Ở UTH ngày mai nhóm mình có 15 người, còn phòng nào trống?'),
    );
    expect(modelCalls, 1);
    expect(fallback.roomSearch?.date, tomorrow);
    expect(fallback.roomSearch?.people, 15);
    expect(fallback.text, contains('ca 3'));

    Future<ChatReply> ask(String text) async {
      chat.send(text);
      while (chat.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
      return chat.messages.last.reply!;
    }

    final personal = await ask('Ngày mai mình có lịch nào không?');
    expect(personal.type, ChatReplyType.schedule);
    expect(personal.scheduleDay, tomorrow);
    final morning = await ask(
      'Ngày mai tôi có 20 người và mình muốn đặt ca sáng',
    );
    expect(roomFields(morning.roomSearch), (
      date: tomorrow,
      shift: RoomSearchShift.morning,
      people: 20,
    ));
    expect(morning.availableAssets.map((entry) => entry.slot.index), [
      0,
      0,
      1,
      1,
    ]);
    expect(chat.messages.last.followUpSchedule, isNull);

    store.own = [
      (
        id: 'own',
        booking: (
          slot: (date: tomorrow, asset: 'library', index: 0),
          asset: library,
          status: BookingStatus.pending,
          studentCount: 15,
          section: null,
        ),
      ),
    ];
    final computerRoom = await ask(
      'Ngày mai mình có 15 người mình muốn đặt một phòng máy vào ca sáng',
    );
    expect(computerRoom.availableAssets.map((entry) => entry.asset.name), [
      room.name,
    ]);
    expect(computerRoom.text, contains('Ca 1 trùng với đăng ký phòng của bạn'));
    final spokenShift = await ask('ca một hiện tại đã có lịch rồi hả');
    expect(roomFields(spokenShift.roomSearch), (
      date: tomorrow,
      shift: RoomSearchShift.ca1,
      people: 15,
    ));
    expect(spokenShift.text, contains('Ca 1 trùng với đăng ký phòng của bạn'));
    store.own = [];
    final nowFree = await ask('Ca một còn trống không?');
    expect(nowFree.availableAssets.single.asset, room);
    expect(nowFree.availableAssets.single.slot.index, 0);

    await ask('Ngày mai mình có lịch nào không?');
    final missingPeople = await ask('Ngày mai ca 3 còn phòng máy nào trống?');
    expect(missingPeople.text, contains('bao nhiêu người'));
    final addedPeople = await ask('Nhóm mình có 15 người');
    expect(addedPeople.roomSearch?.date, tomorrow);
    expect(addedPeople.roomSearch?.shift, RoomSearchShift.ca3);
    expect(addedPeople.roomSearch?.people, 15);

    await ask('Ngày mai mình có lịch nào không?');
    final clarification = await ask(
      'Ngày mai tôi có 20 người và muốn đặt một phòng máy',
    );
    expect(clarification.text, contains('ca sáng, trưa, chiều'));
    expect(chat.messages.last.followUpSchedule, isNull);
    final noon = await ask('mình muốn xem ca 3');
    expect(roomFields(noon.roomSearch), (
      date: tomorrow,
      shift: RoomSearchShift.ca3,
      people: 20,
    ));
    expect(noon.availableAssets.single.slot, (
      date: tomorrow,
      asset: 'free',
      index: 2,
    ));
    expect(store.requestedDay, tomorrow);

    final restored = await availability.replyTo(
      ChatMessage(
        'mình muốn xem ca 3',
        previousRoomSearch: clarification.roomSearch,
        previousSchedule: personal,
      ),
    );
    expect(
      restored.availableAssets.single.slot,
      noon.availableAssets.single.slot,
    );
    expect(
      (await ask('Ngày mai mình có lịch nào không?')).type,
      ChatReplyType.schedule,
    );
    expect(chat.messages.last.followUpRoomSearch, isNull);
  });

  test('tra thiết bị theo ca, loại thiết bị và lịch bận', () async {
    final client = SupabaseClient('https://example.supabase.co', 'test-key');
    addTearDown(client.dispose);
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final store = _Store(client);
    final bookings = BookingController(
      today: today,
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(bookings.close);
    BookingAsset device(String id, String name, SlotStatus status) => (
      id: id,
      name: name,
      detail: 'H005',
      capacity: 0,
      slots: List.filled(4, status),
    );
    final headset = device('busy', 'Tai nghe Logitech H340', SlotStatus.free);
    final keyboard = device(
      'keyboard',
      'Bàn phím A4Tech KR-83',
      SlotStatus.free,
    );
    final broken = device('micro', 'Micro TOA DM-1100', SlotStatus.maintenance);
    final repository = AvailabilityChatRepository(
      MockChatRepository(loadSchedule: (_) async => []),
      bookings,
      () async => (
        rooms: <BookingAsset>[],
        equipment: [headset, keyboard, broken],
        roomsUnavailableToTeachers: <String>{},
      ),
    );
    final initial = await repository.replyTo(
      ChatMessage('Mai ca 2 còn tai nghe không?'),
    );
    final pm = await repository.replyTo(
      ChatMessage('2pm chiều nay còn pm nào trống k'),
    );
    expect(pm.roomSearch?.shift, RoomSearchShift.ca3);
    expect(pm.roomSearch?.computerRoomsOnly, isTrue);
    expect(pm.roomSearch?.date, tomorrow.subtract(const Duration(days: 1)));
    expect(initial.type, ChatReplyType.availability);
    expect(initial.availableAssets.single.asset, headset);
    expect(initial.availableAssets.single.slot, (
      date: tomorrow,
      asset: 'busy',
      index: 1,
    ));
    final next = await repository.replyTo(
      ChatMessage('Còn ca 3 thì sao?', previousRoomSearch: initial.roomSearch),
    );
    expect(next.roomSearch?.isEquipment, isTrue);
    expect(next.roomSearch?.date, tomorrow);
    expect(next.availableAssets, isEmpty);
    expect(next.text, contains('ca nào khác'));
    final retry = await repository.replyTo(
      ChatMessage('Thế thử ca 2 nhé', previousRoomSearch: next.roomSearch),
    );
    expect(retry.availableAssets.single.asset, headset);
    expect(retry.availableAssets.single.slot.date, tomorrow);
    final all = await repository.replyTo(
      ChatMessage('Mai ca 3 còn thiết bị nào?'),
    );
    expect(all.availableAssets.single.asset, keyboard);
  });

  test('tra đúng ngày, ca, sức chứa và quyền đặt phòng', () async {
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    final friday = DateTime(
      today.year,
      today.month,
      today.day + DateTime.friday - today.weekday + 7,
    );
    var remoteCalls = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        remoteCalls++;
        return http.Response('{}', 502, request: request);
      }),
    );
    addTearDown(client.dispose);
    final store = _Store(client);
    BookingAsset room(String id, int capacity, SlotStatus status) => (
      id: id,
      name: id,
      detail: '',
      capacity: capacity,
      slots: List.filled(4, status),
    );
    final free = room('free', 32, SlotStatus.free);
    final catalog = (
      rooms: [
        free,
        room('busy', 32, SlotStatus.free),
        room('small', 12, SlotStatus.free),
        room('maintenance', 60, SlotStatus.maintenance),
      ],
      equipment: <BookingAsset>[],
      roomsUnavailableToTeachers: {'free'},
    );
    AvailabilityChatRepository repository(UserRole role) {
      final controller = BookingController(
        today: today,
        role: role,
        initialBookings: [],
        store: store,
      );
      addTearDown(controller.close);
      return AvailabilityChatRepository(
        MockChatRepository(loadSchedule: (_) async => []),
        controller,
        () async => catalog,
      );
    }

    final question = ChatMessage(
      'Nhóm mình 15 người, chiều thứ Sáu tuần sau còn phòng nào?',
    );
    final student = repository(UserRole.student);
    final typedDate = await student.replyTo(
      ChatMessage(
        'nhóm mình có 15 người vào ngày 11 tháng 12 ca 3 còn phòng nào không',
      ),
    );
    final december11 = DateTime(today.year, 12, 11);
    if (december11.isBefore(today)) {
      expect(typedDate.text, contains('Ngày đó đã qua'));
    } else {
      expect(store.requestedDay, december11);
      expect(
        typedDate.availableAssets.every((entry) => entry.slot.index == 2),
        isTrue,
      );
    }
    final nextYear = today.year + 1;
    final dated = await student.replyTo(
      ChatMessage(
        'Ngày 11 tháng 12 năm $nextYear ca 3 còn phòng nào cho 15 người?',
      ),
    );
    expect(store.requestedDay, DateTime(nextYear, 12, 11));
    expect(dated.availableAssets.single.asset, free);
    final reply = await student.replyTo(question);
    expect(store.requestedDay, friday);
    expect(reply.type, ChatReplyType.availability);
    expect(reply.availableAssets.map((entry) => entry.slot.index), [2, 3, 3]);
    expect(reply.availableAssets.first.asset, free);
    final clarified = await student.replyTo(
      ChatMessage('Nhóm mình 15 người ca 3 còn phòng nào?'),
    );
    expect(clarified.text, 'Bạn muốn tìm phòng ngày nào?');
    final initial = await student.replyTo(
      ChatMessage('Ngày mai mình có 15 người mình muốn đặt phòng máy chưa'),
    );
    expect(initial.roomSearch?.people, 15);
    final dayAfterTomorrow = DateTime(today.year, today.month, today.day + 2);
    final spoken = await student.replyTo(
      ChatMessage(
        'ngày mốt mình có 15 Bạn muốn đăng ký phòng máy bạn vào ca chưa Bạn hãy sắp xếp cho mình',
      ),
    );
    expect(spoken.type, ChatReplyType.unknown);
    expect(spoken.roomSearch?.date, dayAfterTomorrow);
    expect(spoken.roomSearch?.people, 15);
    expect(spoken.text, contains('ca sáng, trưa, chiều'));
    final typed = await student.replyTo(
      ChatMessage(
        'ngày mốt mình có 15 bạn mình muốn đăng ký một phòng máy vào ca trưa bạn hãy sắp xếp cho mình',
      ),
    );
    expect(typed.type, ChatReplyType.availability);
    expect(typed.availableAssets.single.slot.date, dayAfterTomorrow);
    expect(typed.availableAssets.single.slot.index, 2);
    final demo = MockChatRepository(loadSchedule: (_) async => []);
    expect(
      (await demo.replyTo(ChatMessage('Có chưa?'))).type,
      ChatReplyType.unknown,
    );
    expect(
      (await demo.replyTo(ChatMessage('Máy chiếu bị hư'))).type,
      ChatReplyType.incident,
    );
    final morning = await student.replyTo(
      ChatMessage(
        'mình muốn xem ca sáng',
        previousRoomSearch: initial.roomSearch,
      ),
    );
    expect(morning.roomSearch?.date, initial.roomSearch?.date);
    expect(morning.roomSearch?.people, 15);
    expect(morning.text, 'Sáng mai có 4 lựa chọn cho nhóm 15 người.');
    expect(morning.availableAssets.map((entry) => entry.slot.index), [
      0,
      0,
      1,
      1,
    ]);
    final noon = await student.replyTo(
      ChatMessage('ca trưa thì sao?', previousRoomSearch: morning.roomSearch),
    );
    expect(noon.availableAssets.single.slot.index, 2);
    final continued = await student.replyTo(
      ChatMessage('Thế ca 4 thì sao?', previousRoomSearch: reply.roomSearch),
    );
    expect(continued.roomSearch?.date, friday);
    expect(continued.roomSearch?.people, 15);
    expect(continued.availableAssets.map((entry) => entry.slot.index), [3, 3]);
    final gemini = GeminiChatRepository(client, student);
    final extracted = await gemini.replyTo(
      ChatMessage(
        'Có lab nào vừa cho mười lăm bạn, buổi trưa thứ sáu tuần sau?',
      ),
    );
    expect(extracted.availableAssets.single.slot.index, 2);
    expect(extracted.roomSearch?.date, friday);
    expect(extracted.roomSearch?.people, 15);
    final natural = await gemini.replyTo(
      ChatMessage(
        'Chuyển qua lượt cuối buổi được không?',
        previousRoomSearch: reply.roomSearch,
      ),
    );
    expect(natural.availableAssets.map((entry) => entry.slot.index), [3, 3]);
    expect(natural.roomSearch?.date, friday);
    expect(natural.roomSearch?.people, 15);
    expect(remoteCalls, 0);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    Future<ChatReply> ask(ChatController conversation, String text) async {
      conversation.send(text);
      while (conversation.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return conversation.messages.last.reply!;
    }

    final conversation = ChatController(gemini);
    addTearDown(conversation.close);
    final questionAboutTomorrow = await ask(
      conversation,
      'Mai còn có máy không?',
    );
    expect(questionAboutTomorrow.roomSearch?.date, tomorrow);
    expect(questionAboutTomorrow.roomSearch?.shift, isNull);
    final morningForGroup = await ask(
      conversation,
      'Ca sáng nhóm mình có 15 người',
    );
    expect(roomFields(morningForGroup.roomSearch), (
      date: tomorrow,
      shift: RoomSearchShift.morning,
      people: 15,
    ));
    final movedToAnotherDay = await ask(
      conversation,
      'Bạn hãy đổi sang ngày mốt thử xem',
    );
    expect(roomFields(movedToAnotherDay.roomSearch), (
      date: dayAfterTomorrow,
      shift: RoomSearchShift.morning,
      people: 15,
    ));
    expect(store.requestedDay, dayAfterTomorrow);

    final directConversation = ChatController(
      GeminiChatRepository(client, student),
    );
    addTearDown(directConversation.close);
    final directClarification = await ask(
      directConversation,
      'Mai còn có máy không?',
    );
    expect(directClarification.roomSearch?.date, tomorrow);
    expect(directClarification.text, contains('ca sáng'));
    final unfinished = await ask(directConversation, 'mình muốn');
    expect(unfinished.roomSearch, directClarification.roomSearch);
    expect(unfinished.text, contains('ca sáng'));
    final directMorning = await ask(
      directConversation,
      'minh muon ca sang nhom minh co hai muoi nguoi',
    );
    expect(roomFields(directMorning.roomSearch), (
      date: tomorrow,
      shift: RoomSearchShift.morning,
      people: 20,
    ));
    final directReschedule = await ask(
      directConversation,
      'Bạn hãy đổi sang ngày mốt thử xem',
    );
    expect(roomFields(directReschedule.roomSearch), (
      date: dayAfterTomorrow,
      shift: RoomSearchShift.morning,
      people: 20,
    ));
    expect(remoteCalls, 0);

    store.own = [
      (
        id: 'own',
        booking: (
          slot: (date: friday, asset: 'free', index: 3),
          asset: free,
          section: null,
          studentCount: 15,
          status: BookingStatus.pending,
        ),
      ),
    ];
    final withBooking = await student.replyTo(question);
    expect(withBooking.availableAssets.single.slot.index, 2);
    expect(withBooking.text, contains('Ca 4 trùng'));
    final teaching = repository(UserRole.teacher);
    final classes = await teaching.replyTo(
      ChatMessage('Ngày mai 2pm còn phòng máy nào trống?'),
    );
    expect(classes.courses.single.code, 'CN2302E');
    expect(classes.roomSearch?.shift, RoomSearchShift.ca3);
    final selected = await teaching.replyTo(
      ChatMessage('Chọn lớp CN2302E', previousRoomSearch: classes.roomSearch),
    );
    expect(selected.text, contains('bao nhiêu sinh viên'));
    final sized = await teaching.replyTo(
      ChatMessage('18 sinh viên', previousRoomSearch: selected.roomSearch),
    );
    expect(sized.roomSearch?.people, 18);
    expect(sized.roomSearch?.courseCode, 'CN2302E');
    expect(sized.roomSearch?.shift, RoomSearchShift.ca3);
    for (final (time, shift) in [
      ('14:00', RoomSearchShift.ca3),
      ('2 giờ chiều', RoomSearchShift.ca3),
      ('15:30', RoomSearchShift.ca4),
      ('15:15', null),
    ]) {
      final atTime = await student.replyTo(
        ChatMessage('Mai $time còn phòng máy nào trống cho 18 người?'),
      );
      expect(atTime.roomSearch?.shift, shift, reason: time);
    }
    final teacher = await teaching.replyTo(question);
    expect(teacher.availableAssets.single.slot.asset, 'busy');
    expect(teacher.availableAssets.single.slot.index, 3);
    expect(store.requestedBookingsDay, friday);
    expect(store.historyCalls, 0);
    store.offline = true;
    final offline = await student.replyTo(question);
    expect(offline.type, ChatReplyType.error);
    expect(offline.text, contains('chưa tải được lịch phòng'));
  });
}
