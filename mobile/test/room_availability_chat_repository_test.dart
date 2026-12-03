import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/mock_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/room_availability_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

class _Store extends BookingStore {
  _Store(super.client);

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
  test('tra đúng ngày, ca, sức chứa và quyền đặt phòng', () async {
    final now = BookingStore.campusNow;
    final today = DateTime(now.year, now.month, now.day);
    final friday = DateTime(
      today.year,
      today.month,
      today.day + DateTime.friday - today.weekday + 7,
    );
    Map<String, dynamic>? sent;
    List<Map<String, dynamic>>? conversationResponses;
    var remoteCalls = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        remoteCalls++;
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode(
            conversationResponses?.removeAt(0) ??
                {
                  'intent': 'room_availability',
                  if (sent?['afterRoomSearch'] == true) ...{
                    'shift': 'ca4',
                    'reusePrevious': true,
                  } else ...{
                    'date': friday.toIso8601String().split('T').first,
                    'shift': 'ca3',
                    'people': 15,
                  },
                },
          ),
          200,
          headers: {'Content-Type': 'application/json'},
        );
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
    RoomAvailabilityChatRepository repository(UserRole role) {
      final controller = BookingController(
        today: today,
        role: role,
        initialBookings: [],
        store: store,
      );
      addTearDown(controller.dispose);
      return RoomAvailabilityChatRepository(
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
        typedDate.availableRooms.every((entry) => entry.slot.index == 2),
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
    expect(dated.availableRooms.single.room, free);
    final reply = await student.replyTo(question);
    expect(store.requestedDay, friday);
    expect(reply.type, ChatReplyType.availableRooms);
    expect(reply.availableRooms.map((entry) => entry.slot.index), [3, 3]);
    expect(reply.availableRooms.first.room, free);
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
    expect(typed.type, ChatReplyType.availableRooms);
    expect(typed.availableRooms.single.slot.date, dayAfterTomorrow);
    expect(typed.availableRooms.single.slot.index, 2);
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
    expect(morning.availableRooms.map((entry) => entry.slot.index), [
      0,
      0,
      1,
      1,
    ]);
    final noon = await student.replyTo(
      ChatMessage('ca trưa thì sao?', previousRoomSearch: morning.roomSearch),
    );
    expect(noon.availableRooms.single.slot.index, 2);
    final continued = await student.replyTo(
      ChatMessage('Thế ca 4 thì sao?', previousRoomSearch: reply.roomSearch),
    );
    expect(continued.roomSearch?.date, friday);
    expect(continued.roomSearch?.people, 15);
    expect(continued.availableRooms.map((entry) => entry.slot.index), [3, 3]);
    final gemini = GeminiChatRepository(client, student);
    final extracted = await gemini.replyTo(
      ChatMessage(
        'Có lab nào vừa cho mười lăm bạn, buổi trưa thứ sáu tuần sau?',
      ),
    );
    expect(extracted.availableRooms.single.slot.index, 2);
    expect(extracted.roomSearch?.date, friday);
    expect(extracted.roomSearch?.people, 15);
    final natural = await gemini.replyTo(
      ChatMessage(
        'Chuyển qua lượt cuối buổi được không?',
        previousRoomSearch: reply.roomSearch,
      ),
    );
    expect(natural.availableRooms.map((entry) => entry.slot.index), [3, 3]);
    expect(natural.roomSearch?.date, friday);
    expect(natural.roomSearch?.people, 15);
    expect(remoteCalls, 2);
    expect(
      sent?.keys,
      unorderedEquals(['message', 'afterSchedule', 'afterRoomSearch']),
    );

    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final todayIso = today.toIso8601String().split('T').first;
    conversationResponses = [
      {'intent': 'room_availability', 'date': todayIso},
      {
        'intent': 'room_availability',
        'date': todayIso,
        'shift': 'morning',
        'people': 15,
        'reusePrevious': false,
      },
      {'intent': 'room_availability', 'reusePrevious': true},
    ];
    Future<ChatReply> ask(ChatController conversation, String text) async {
      conversation.send(text);
      while (conversation.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return conversation.messages.last.reply!;
    }

    final conversation = ChatController(gemini);
    addTearDown(conversation.dispose);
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
    expect(morningForGroup.roomSearch, (
      date: tomorrow,
      shift: RoomSearchShift.morning,
      people: 15,
    ));
    final movedToAnotherDay = await ask(
      conversation,
      'Bạn hãy đổi sang ngày mốt thử xem',
    );
    expect(movedToAnotherDay.roomSearch, (
      date: dayAfterTomorrow,
      shift: RoomSearchShift.morning,
      people: 15,
    ));
    expect(store.requestedDay, dayAfterTomorrow);
    expect(conversationResponses, isEmpty);

    final callsBeforeDirectLookup = remoteCalls;
    final directConversation = ChatController(
      GeminiChatRepository(client, student, enableDirectRoomLookup: true),
    );
    addTearDown(directConversation.dispose);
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
      'mình muốn ca sáng nhóm mình có 20 người',
    );
    expect(directMorning.roomSearch, (
      date: tomorrow,
      shift: RoomSearchShift.morning,
      people: 20,
    ));
    final directReschedule = await ask(
      directConversation,
      'Bạn hãy đổi sang ngày mốt thử xem',
    );
    expect(directReschedule.roomSearch, (
      date: dayAfterTomorrow,
      shift: RoomSearchShift.morning,
      people: 20,
    ));
    expect(remoteCalls, callsBeforeDirectLookup);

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
    expect(withBooking.availableRooms, isEmpty);
    final teacher = await repository(UserRole.teacher).replyTo(question);
    expect(teacher.availableRooms.single.slot.asset, 'busy');
    expect(teacher.availableRooms.single.slot.index, 3);
    expect(store.requestedBookingsDay, friday);
    expect(store.historyCalls, 0);
    store.offline = true;
    final offline = await student.replyTo(question);
    expect(offline.type, ChatReplyType.error);
    expect(offline.text, contains('chưa tải được lịch phòng'));
  });
}
