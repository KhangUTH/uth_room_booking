import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/data/availability_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/booking_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_plan.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_help_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/uth_campus_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_entry.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

import 'fixtures/mock_chat_repository.dart';

class _Store extends BookingStore {
  _Store(
    super.client, {
    this.assigned = const [(code: 'CN2302E', name: 'Lập trình Web')],
  });

  final List<CourseSection> assigned;

  @override
  Future<List<CourseSection>> courses() async => assigned;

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

  test('compound query validates both calls before reading and generates a local follow-up without a second request', () async {
    final now = BookingStore.campusNow;
    final day = DateTime(now.year, now.month, now.day + 2);
    var iso = day.toIso8601String().split('T').first;
    final requests = <Map>[];
    var invalid = true;
    var correcting = false;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((r) async {
        final body = jsonDecode(r.body) as Map;
        requests.add(body);
        if (body['mode'] == 'summary_v1') return http.Response('{}', 503);
        return http.Response(
          jsonEncode({
            'intent': 'read_plan',
            'steps': [
              {
                'intent': 'tool_call',
                'name': 'get_my_schedule',
                'args': {'date': iso},
              },
              {
                'intent': 'tool_call',
                'name': 'search_available_rooms',
                'args': {
                  'date': iso,
                  'onlyFree': true,
                  'shifts': correcting ? [2] : [1, 2, 4],
                  'people': invalid
                      ? -1
                      : correcting
                      ? 30
                      : 20,
                },
              },
            ],
          }),
          200,
          headers: {'Content-Type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final store = _Store(client);
    final controller = BookingController(
      today: DateTime(now.year, now.month, now.day),
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(controller.close);
    final asset = (
      id: 'free',
      name: 'Phòng H509',
      detail: '',
      capacity: 32,
      slots: List.filled(4, SlotStatus.free),
    );
    var reads = 0;
    final repo = GeminiChatRepository(
      client,
      AvailabilityChatRepository(
        BookingChatRepository(
          loadSchedule: (_) async => [],
          loadScheduleForDate: (date) async {
            reads++;
            return [
              (
                slot: (date: date, asset: 'free', index: 0),
                asset: asset,
                status: BookingStatus.pending,
                section: null,
                studentCount: 20,
              ),
            ];
          },
        ),
        controller,
        () async => (
          rooms: [asset],
          equipment: <BookingAsset>[],
          roomsUnavailableToTeachers: <String>{},
        ),
      ),
      toolRole: UserRole.student,
    );
    const text =
        'Ngày mốt mình có lịch gì, nếu rảnh thì tìm phòng cho 20 người ca 1, 2 và 4';
    expect((await repo.replyTo(ChatMessage(text))).type, ChatReplyType.unknown);
    expect(reads, 0);
    invalid = false;
    final wrongDay = await repo.replyTo(
      ChatMessage(text.replaceFirst('Ngày mốt', 'Ngày mai')),
    );
    expect(wrongDay.type, ChatReplyType.unknown);
    final numericDay = await repo.replyTo(
      ChatMessage(text.replaceFirst('Ngày mốt', 'Ngày 31/12/2020')),
    );
    expect(numericDay.type, ChatReplyType.unknown);
    expect(reads, 0);
    final reply = await repo.replyTo(ChatMessage(text));
    expect(requests.first['planVersion'], 2);
    expect(reads, 1);
    expect(reply.bookings, hasLength(1));
    expect(reply.availableAssets.map((e) => e.slot.index), [1, 3]);
    expect(requests, hasLength(4));
    expect(reply.text, contains('xem chi tiết'));
    correcting = true;
    const correction =
        'Không phải ngày mốt, ý mình là ngày mai. Xem lịch của mình rồi tìm phòng cho 30 người ca 2 nếu rảnh.';
    expect(
      (await repo.replyTo(ChatMessage(correction))).type,
      ChatReplyType.unknown,
    );
    expect(reads, 1);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    iso = tomorrow.toIso8601String().split('T').first;
    final corrected = await repo.replyTo(ChatMessage(correction));
    expect(corrected.roomSearch?.date, tomorrow);
    expect(reads, 2);
  });

  void conversation(
    String name,
    Future<void> Function(
      Future<ChatReply> Function(String) ask,
      ChatController chat,
      _Store store,
      DateTime tomorrow,
      BookingAsset room,
      BookingAsset library,
      AvailabilityChatRepository availability,
    )
    verify,
  ) {
    test(name, () async {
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
        ChatMessage(
          'Ở UTH ngày mai nhóm mình có 15 người, còn phòng nào trống?',
        ),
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

      await verify(ask, chat, store, tomorrow, room, library, availability);
    });
  }

  conversation(
    'local totals survive clarification and Gemini restores only the prior count',
    (_, _, _, tomorrow, _, _, availability) async {
      var calls = 0;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((r) async {
          final body = jsonDecode(r.body) as Map;
          calls++;
          expect(body['scope'], 'size');
          expect(body['canRestore'], true);
          return http.Response(
            jsonEncode({
              'intent': 'read_plan',
              'steps': [
                {
                  'intent': 'tool_call',
                  'name': 'search_available_rooms',
                  'args': {'reuse': true, 'restorePeople': true},
                },
              ],
            }),
            200,
            headers: {'Content-Type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final session = ChatController(
        GeminiChatRepository(client, availability, toolRole: UserRole.student),
      );
      addTearDown(session.close);
      Future<ChatReply> send(String text) async {
        session.send(text);
        while (session.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        return session.messages.last.reply!;
      }

      final initial = await send(
        'Ngày mai ca 3 còn phòng máy nào cho 20 người?',
      );
      expect(initial.roomSearch?.people, 20);
      final question = await send('Tìm giúp mình lịch phòng máy ngày mai');
      expect(question.text, contains('mã phòng'));
      expect(question.bookings, isEmpty);
      final edited = await send('Neu chi con 35 nguoi thi sao');
      expect(roomFields(edited.roomSearch), (
        date: tomorrow,
        shift: RoomSearchShift.ca3,
        people: 35,
      ));
      expect(edited.availableAssets, isEmpty);
      expect(calls, 0);
      final restored = await send('Lấy lại sĩ số cũ');
      expect(restored.roomSearch?.people, 20);
      expect(restored.availableAssets, isNotEmpty);
      final changed = await send('Nếu chỉ còn 25 người thì sao?');
      expect(changed.roomSearch?.people, 25);
      final shifts = await send('Ca 1, 2 và 4');
      expect(shifts.roomSearch?.selectedShifts, [0, 1, 3]);
      expect(shifts.roomSearch?.people, 25);
      expect(shifts.roomSearch?.date, tomorrow);
      expect(calls, 0);
      final semantic = await send('Cho mình trở về sĩ số trước đó');
      expect(calls, 1);
      expect(semantic.roomSearch?.people, 20);
    },
  );

  group('teacher plans', () {
    final now = BookingStore.campusNow;
    final day = DateTime(now.year, now.month, now.day + 1);
    final iso = day.toIso8601String().split('T').first;
    late AvailabilityChatRepository local;
    var reads = 0;
    setUp(() {
      reads = 0;
      final client = SupabaseClient('https://example.supabase.co', 'test-key');
      addTearDown(client.dispose);
      final controller = BookingController(
        today: DateTime(now.year, now.month, now.day),
        role: UserRole.teacher,
        initialBookings: [],
        store: _Store(
          client,
          assigned: const [
            (code: 'CN2302E', name: 'Lập trình Web'),
            (code: 'CN2302C', name: 'Lập trình mạng'),
          ],
        ),
      );
      addTearDown(controller.close);
      BookingAsset asset(String name, int capacity) => (
        id: name,
        name: name,
        detail: '',
        capacity: capacity,
        slots: List.filled(4, SlotStatus.free),
      );
      local = AvailabilityChatRepository(
        BookingChatRepository(
          loadSchedule: (_) async => [],
          loadScheduleForDate: (_) async {
            reads++;
            return [];
          },
        ),
        controller,
        () async => (
          rooms: [asset('H509', 32)],
          equipment: [asset('Micro TOA', 0), asset('Bàn phím', 0)],
          roomsUnavailableToTeachers: <String>{},
        ),
      );
    });

    Future<ChatReply> run(
      String text,
      Map<String, Object> args, {
      AvailabilitySearch? previous,
      bool combined = false,
      bool equipment = false,
    }) {
      final plan = ChatPlan(
        ChatMessage(text, previousRoomSearch: previous),
        UserRole.teacher,
      );
      return plan.execute({
        'intent': 'read_plan',
        'steps': [
          if (combined)
            {
              'intent': 'tool_call',
              'name': 'get_my_schedule',
              'args': {'date': iso},
            },
          {
            'intent': 'tool_call',
            'name': equipment ? 'search_equipment' : 'search_available_rooms',
            'args': args,
          },
        ],
      }, local);
    }

    test(
      'combined schedule keeps the assigned course on the first lookup',
      () async {
        final reply = await run(
          'Ngày mai tôi có lịch gì? Nếu rảnh tìm phòng cho lớp CN2302E có 30 sinh viên ca 2 và 4.',
          {
            'date': iso,
            'shifts': [2, 4],
            'people': 30,
            'onlyFree': true,
          },
          combined: true,
        );
        expect(reply.roomSearch?.courseCode, 'CN2302E');
        expect(reply.availableAssets.map((a) => a.slot.index), [1, 3]);
      },
    );

    test('explicit course replaces old course with or without reuse', () async {
      final prior = AvailabilitySearch(
        date: day,
        shift: RoomSearchShift.ca2,
        people: 30,
        courseCode: 'CN2302E',
      );
      for (final reuse in [true, false]) {
        final reply = await run(
          'Đổi sang lớp học phần cn2302c, sĩ số 28 sinh viên, chuyển sang ca 4.',
          {
            if (reuse) 'reuse': true,
            if (!reuse) 'date': iso,
            'people': 28,
            'shifts': [4],
          },
          previous: prior,
        );
        expect(reply.roomSearch?.courseCode, 'CN2302C');
        expect(reply.availableAssets.single.slot.index, 3);
      }
      final unknown = await run('Đổi sang lớp CN9999X, ca 4 cho 28 sinh viên', {
        'reuse': true,
        'people': 28,
        'shifts': [4],
      }, previous: prior);
      expect(unknown.availableAssets, isEmpty);
      expect(unknown.courses, hasLength(2));
      final changed = await run('Đổi sang lớp CN2302C, ca 4', {
        'reuse': true,
        'shifts': [4],
      }, previous: prior);
      expect(changed.roomSearch?.people, isNull);
      expect(changed.availableAssets, isEmpty);
    });

    test('named microphone combines with schedule without generic equipment noun', () async {
      const text =
          'Không phải ngày mốt, ý tôi là ngày mai. Kiểm tra lịch của tôi rồi tìm micro nếu rảnh ở ca 2 hoặc ca 4.';
      final args = {
        'date': iso,
        'shifts': [2, 4],
        'onlyFree': true,
      };
      await run(text, {...args, 'people': 28}, combined: true);
      expect(reads, 0);
      final result = await run(
        text,
        {...args, 'equipment': 'microphone'},
        combined: true,
        equipment: true,
      );
      expect(reads, 1);
      expect(result.availableAssets.map((a) => a.slot.index), [1, 3]);
      expect(
        result.availableAssets.every((a) => a.asset.name == 'Micro TOA'),
        isTrue,
      );
    });
  });

  conversation('projector calendar accepts equipment only', (
    _,
    _,
    _,
    tomorrow,
    _,
    _,
    availability,
  ) async {
    final plan = ChatPlan(
      ChatMessage('Lịch máy chiếu trống ngày mai ca 2'),
      UserRole.student,
    );
    expect(plan.assetCalendar, isTrue);
    Future<ChatReply> run(ChatPlan query, String name) => query.execute({
      'intent': 'read_plan',
      'steps': [
        {
          'intent': 'tool_call',
          'name': name,
          'args': {
            'date': tomorrow.toIso8601String().split('T').first,
            'shifts': [2],
            if (name == 'search_equipment') 'equipment': 'projector',
          },
        },
      ],
    }, availability);
    final result = await run(plan, 'search_equipment');
    expect(result.roomSearch?.isEquipment, isTrue);
    expect(result.roomSearch?.assetName, 'máy chiếu');
    expect(result.roomSearch?.date, tomorrow);
    expect(
      (await run(plan, 'search_available_rooms')).type,
      ChatReplyType.unknown,
    );
    final rooms = ChatPlan(
      ChatMessage('Lịch phòng máy trống ngày mai ca 2'),
      UserRole.student,
    );
    expect(
      (await run(rooms, 'search_available_rooms')).roomSearch?.isEquipment,
      isFalse,
    );
  });

  test(
    'asset calendar rejects personal schedule and never reads bookings',
    () async {
      var reads = 0;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((r) async {
          expect(jsonDecode(r.body)['scope'], 'availability');
          return http.Response(
            jsonEncode({
              'intent': 'read_plan',
              'steps': [
                {'intent': 'tool_call', 'name': 'get_my_schedule', 'args': {}},
              ],
            }),
            200,
            headers: {'Content-Type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final repo = GeminiChatRepository(
        client,
        BookingChatRepository(
          loadSchedule: (_) async {
            reads++;
            return [];
          },
        ),
        toolRole: UserRole.teacher,
      );
      final result = await repo.replyTo(
        ChatMessage('Tra lịch phòng trống ngày mai'),
      );
      expect(result.text, contains('mã phòng'));
      expect(reads, 0);
    },
  );

  conversation('chiều mai dùng ngày trường và hai ca chiều cho nhóm hai chục', (
    ask,
    _,
    store,
    tomorrow,
    room,
    _,
    _,
  ) async {
    final result = await ask(
      'Tui can cho code chung cho hai chuc dua chieu mai co may tinh',
    );
    expect(result.roomSearch?.people, 20);
    expect(result.roomSearch?.date, tomorrow);
    expect(store.requestedDay, tomorrow);
    expect(result.availableAssets.map((e) => e.slot.index), [2, 3]);
    expect(result.availableAssets.every((e) => e.asset == room), isTrue);
    final coding = await ask(
      'Kiem giup tui cho ngoi code cho hai chuc dua ngay mai luc 13h',
    );
    expect(coding.availableAssets.single.asset, room);
    expect(coding.roomSearch?.people, 20);
    expect(coding.roomSearch?.shift, RoomSearchShift.ca3);
  });
  conversation(
    'Function Calling tra phòng qua store mô phỏng, không gửi kết quả hoặc lịch sử',
    (_, _, store, tomorrow, room, _, availability) async {
      final requests = <Map>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          requests.add(jsonDecode(request.body) as Map);
          return http.Response(
            jsonEncode({
              'intent': 'tool_call',
              'name': 'search_available_rooms',
              'args': requests.length == 1
                  ? {
                      'date': tomorrow.toIso8601String().split('T').first,
                      'shifts': [1, 3],
                      'people': 20,
                      'computers': true,
                    }
                  : {'reuse': true, 'delta': 15},
            }),
            200,
            headers: {'Content-Type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final repo = GeminiChatRepository(
        client,
        LabHelpChatRepository(
          UthCampusChatRepository(availability),
          UserRole.student,
        ),
        toolRole: UserRole.student,
      );
      final chat = ChatController(repo);
      addTearDown(chat.close);
      Future<ChatReply> send(String text) async {
        chat.send(text);
        while (chat.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        return chat.messages.last.reply!;
      }

      final first = await send(
        'Tụi em hai chục đứa kiếm chỗ code chung mai đầu mỗi buổi',
      );
      expect(first.availableAssets.map((e) => e.asset), [room, room]);
      expect(first.availableAssets.map((e) => e.slot.index), [0, 2]);
      expect(store.requestedDay, tomorrow);
      final next = await send('Bạn bên câu lạc bộ nhập hội thêm mười lăm đứa');
      expect(next.roomSearch?.people, 35);
      expect(next.availableAssets, isEmpty);
      expect(requests, hasLength(2));
      expect(requests.last.keys.toSet(), {
        'mode',
        'message',
        'afterSchedule',
        'afterRoomSearch',
        'afterEquipmentSearch',
      });
      expect(requests.last['mode'], 'tools_v1');
      expect(requests.last['afterRoomSearch'], isTrue);
      expect(chat.messages.first.text, startsWith('Tụi em'));
      await send('Ca 4');
      expect(requests, hasLength(2));
    },
  );

  conversation(
    'đính chính, thay đổi nhóm, so sánh và tham chiếu theo thứ tự phòng',
    (ask, chat, store, tomorrow, room, library, _) async {
      final corrected = await ask(
        'Mai tìm phòng cho 15 người, à nhầm 25 người, ca 2',
      );
      expect(corrected.roomSearch?.people, 25);
      expect(corrected.availableAssets.single.asset, room);
      final changed = await ask('Không phải ca 2, mình muốn ca 3');
      expect(changed.availableAssets.single.slot.index, 2);
      final smaller = await ask('Bớt đi 5 người nha');
      expect(smaller.roomSearch?.people, 20);
      expect(smaller.availableAssets, hasLength(2));
      final second = await ask('Phòng thứ hai có bao nhiêu chỗ?');
      expect(second.availableAssets.single.asset, library);
      expect(second.roomSearch?.date, tomorrow);
      expect(second.text, contains('20 chỗ'));
      final multi = await ask('Ca 1 hoặc ca 3 thì sao?');
      expect(multi.availableAssets.map((e) => e.slot.index), [0, 0, 2, 2]);
      expect(multi.text, contains('Ca 3 có 2 phòng'));
      final archived = ChatHistoryEntry.decode(
        ChatHistoryEntry.encode(chat.messages.last),
      );
      expect(archived.followUpRoomSearch?.shiftIndices, [0, 2]);
      final largest = await ask('Cái nào rộng nhất?');
      expect(largest.availableAssets.map((e) => e.asset), [room, room]);
      final range = await ask('Từ ca 1 đến ca 3');
      expect(range.availableAssets.map((e) => e.slot.index).toSet(), {0, 1, 2});
      final except = await ask('Ca nào cũng được, trừ ca 2');
      expect(except.availableAssets.map((e) => e.slot.index).toSet(), {
        0,
        2,
        3,
      });
      final night = await ask('Vậy ngày mai buổi tối thì sao?');
      expect(night.roomSearch?.shift, isNull);
      expect(night.text, contains('chưa có ca tối'));
      expect(night.availableAssets, isEmpty);
      final next = await ask('Ca 4');
      expect(next.roomSearch?.people, 20);
      expect(next.availableAssets.first.slot.index, 3);
    },
  );
  conversation(
    'phủ định, sửa ngày, rút gọn ca và tra lại khi danh sách thay đổi',
    (ask, _, store, tomorrow, room, library, _) async {
      final initial = await ask(
        'Hôm nay à nhầm ngày mai tìm phòng ca 1 hoặc 3 cho 2 chục đứa',
      );
      expect(initial.roomSearch?.date, tomorrow);
      expect(initial.roomSearch?.shiftIndices, [0, 2]);
      expect(initial.roomSearch?.people, 20);
      final noCount = await ask('Không phải 20 người');
      expect(noCount.roomSearch?.people, isNull);
      expect(noCount.text, contains('bao nhiêu người'));
      final spoken = await ask('15 người, ý mình là hai mươi lăm người');
      expect(spoken.roomSearch?.people, 25);
      expect(spoken.availableAssets.map((e) => e.asset), [room, room]);
      final missing = await ask('Lấy cái thứ hai');
      expect(missing.type, ChatReplyType.unknown);
      final noShift = await ask('Không phải ca 3');
      expect(noShift.roomSearch?.shift, isNull);
      expect(noShift.availableAssets, isEmpty);
      final valid = await ask('Ca 2');
      expect(valid.availableAssets.single.asset, room);
      store.offline = true;
      final refresh = await ask('Phòng đó còn trống không?');
      expect(refresh.type, ChatReplyType.error);
      expect(refresh.availableAssets, isEmpty);
    },
  );
  conversation('chuyển từ lịch cá nhân sang tìm phòng và giữ ca hỏi tiếp', (
    ask,
    chat,
    store,
    tomorrow,
    room,
    library,
    availability,
  ) async {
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
    final microphone = await repository.replyTo(
      ChatMessage(
        'Thế còn micro thì sao?',
        previousRoomSearch: initial.roomSearch,
      ),
    );
    expect(microphone.roomSearch?.date, tomorrow);
    expect(microphone.roomSearch?.shift, RoomSearchShift.ca2);
    expect(microphone.roomSearch?.assetName, 'micro');
    expect(microphone.availableAssets, isEmpty);
    final switched = await repository.replyTo(
      ChatMessage(
        'Thế còn bàn phím thì sao?',
        previousRoomSearch: microphone.roomSearch,
      ),
    );
    expect(switched.availableAssets.single.asset, keyboard);
    expect(switched.availableAssets.single.slot.date, tomorrow);
    expect(switched.availableAssets.single.slot.index, 1);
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
    expect(
      morning.text,
      'Sáng mai, mình tìm được 4 lựa chọn cho nhóm 15 người.',
    );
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
    final initialClass = await teaching.replyTo(
      ChatMessage(
        'Ngày mai tôi cần chỗ code cho lớp 25 em lúc 13h có máy tính',
      ),
    );
    expect(initialClass.roomSearch?.people, 25);
    expect(initialClass.roomSearch?.shift, RoomSearchShift.ca3);
    for (final (text, count) in [
      ('Neu si so tang len 40 em thi sao', 40),
      ('Nếu sĩ số tăng thêm 5 em?', 30),
      ('Giảm còn 18 em', 18),
    ]) {
      final updated = await teaching.replyTo(
        ChatMessage(text, previousRoomSearch: initialClass.roomSearch),
      );
      expect(updated.roomSearch?.people, count, reason: text);
      expect(updated.roomSearch?.date, initialClass.roomSearch?.date);
      expect(updated.roomSearch?.shift, RoomSearchShift.ca3);
      expect(updated.roomSearch?.computerRoomsOnly, isTrue);
    }
    final classes = await teaching.replyTo(
      ChatMessage('Ngày mai 2pm còn phòng máy nào trống?'),
    );
    expect(classes.text, contains('Thầy cô'));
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
