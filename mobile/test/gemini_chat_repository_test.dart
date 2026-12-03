import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_help_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/mock_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/uth_campus_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/presentation/chat_screen.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_bubble.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/booking/data/sample_booking_data.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

class _ContextRepository implements ChatRepository {
  final received = <ChatMessage>[];

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    received.add(message);
    if (received.length == 1) {
      return ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn xem ca nào?',
        roomSearch: (date: DateTime(2026, 12, 11), shift: null, people: 15),
      );
    }
    return const ChatReply(
      ChatReplyType.text,
      'Bạn nói rõ thêm nhé.',
      retainsContext: true,
    );
  }
}

class _PendingRepository implements ChatRepository {
  final reply = Completer<ChatReply>();
  late ChatMessage message;

  @override
  Future<ChatReply> replyTo(ChatMessage message) {
    this.message = message;
    return reply.future;
  }
}

void main() {
  testWidgets('keeps the summary visible and opens all 27 numbered results', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const heading = 'UTH có 27 ngành đại học chính quy cho khóa 2026:';
    final answer = [
      heading,
      for (var index = 1; index <= 27; index++) '$index. Ngành mẫu $index',
    ].join('\n');
    final repository = _PendingRepository();
    final controller = ChatController(repository);
    addTearDown(controller.dispose);
    controller.send('UTH có những ngành nào?');
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          name: 'Sinh viên',
          controller: controller,
          isTechnician: false,
        ),
      ),
    );
    repository.reply.complete(ChatReply(ChatReplyType.text, answer));
    await tester.pumpAndSettle();

    expect(find.text(heading).hitTestable(), findsOneWidget);
    expect(find.text('Ngành mẫu 1'), findsOneWidget);
    expect(find.text('Ngành mẫu 6'), findsNothing);
    await tester.tap(find.text('Xem đủ 27 mục'));
    await tester.pumpAndSettle();
    final list = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(ListView),
    );
    expect(
      find.descendant(of: list, matching: find.text(heading)).hitTestable(),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Ngành mẫu 27').hitTestable(),
      220,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ngành mẫu 27').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'shows numbered results and opens the official source externally',
    (tester) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      MethodCall? launch;
      messenger.setMockMethodCallHandler(channel, (call) async {
        launch = call;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final source = Uri.parse(
        'https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/',
      );
      final repository = _PendingRepository();
      final controller = ChatController(repository);
      addTearDown(controller.dispose);
      controller.send('UTH có bao nhiêu ngành?');
      repository.reply.complete(
        ChatReply(
          ChatReplyType.text,
          'UTH có 4 ngành có chương trình hoàn toàn bằng tiếng Anh:\n\n'
          '1. Logistics và quản lý chuỗi cung ứng\n'
          '2. Công nghệ thông tin\n'
          '3. Hệ thống thông tin quản lý\n'
          '4. Ngôn ngữ Anh',
          sources: [
            (title: 'Danh mục ngành của Phòng Đào tạo UTH', url: source),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            name: 'Sinh viên',
            controller: controller,
            isTechnician: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('UTH có 4 ngành có chương trình hoàn toàn bằng tiếng Anh:'),
        findsOneWidget,
      );
      expect(find.text('Công nghệ thông tin'), findsOneWidget);
      expect(find.text('Ngôn ngữ Anh'), findsOneWidget);
      await tester.tap(find.text('Xem nguồn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(source.toString()));
      await tester.pumpAndSettle();

      expect(launch?.method, 'launch');
      expect(launch?.arguments, containsPair('url', source.toString()));
      expect(launch?.arguments, containsPair('useWebView', false));
      expect(launch?.arguments, containsPair('useSafariVC', false));
    },
  );

  testWidgets('stops a pending reply and ignores the late response', (
    tester,
  ) async {
    final repository = _PendingRepository();
    final controller = ChatController(repository);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          name: 'Sinh viên',
          controller: controller,
          isTechnician: false,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'UTH có bao nhiêu ngành?');
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi câu hỏi'));
    await tester.pump();
    expect(find.byType(ChatTypingIndicator), findsOneWidget);
    expect(find.byTooltip('Dừng trả lời'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Câu hỏi đang soạn');
    await tester.tap(find.byTooltip('Dừng trả lời'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(repository.message.isCancelled, isTrue);
    expect(controller.isLoading, isFalse);
    expect(controller.messages, isEmpty);
    expect(find.byType(ChatTypingIndicator), findsNothing);
    expect(find.byTooltip('Gửi câu hỏi'), findsOneWidget);
    expect(find.text('Câu hỏi đang soạn'), findsOneWidget);

    repository.reply.complete(
      const ChatReply(ChatReplyType.text, 'Kết quả đến muộn'),
    );
    await tester.pump();
    expect(controller.messages, isEmpty);
  });

  test('passes cancellation to the Edge Function request', () async {
    final requestStarted = Completer<void>();
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient.streaming((request, _) async {
        final abortable = request as http.AbortableRequest;
        requestStarted.complete();
        await abortable.abortTrigger!;
        throw http.RequestAbortedException();
      }),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      MockChatRepository(loadSchedule: (_) async => []),
    );
    final message = ChatMessage('UTH có bao nhiêu ngành?');
    final request = repository.replyTo(message);
    final verified = expectLater(
      request,
      throwsA(isA<http.RequestAbortedException>()),
    );
    await requestStarted.future.timeout(const Duration(seconds: 3));
    message.cancel();
    await verified;
  });

  test('keeps room context after an intermediate clarification', () async {
    final repository = _ContextRepository();
    final controller = ChatController(repository);
    addTearDown(controller.dispose);
    for (final text in ['Tìm phòng cho 15 người', 'Ca gì ấy?', 'Vậy ca trưa']) {
      controller.send(text);
      await Future<void>.delayed(Duration.zero);
    }
    expect(
      repository.received.last.previousRoomSearch?.date,
      DateTime(2026, 12, 11),
    );
    expect(repository.received.last.previousRoomSearch?.people, 15);
  });

  test('free text follows Gemini before local incident keywords', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient(
        (_) async => http.Response(
          '{"intent":"schedule_tomorrow"}',
          200,
          headers: {'Content-Type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    final loaded = <ScheduleQuestion>[];
    final repository = GeminiChatRepository(
      client,
      MockChatRepository(
        loadSchedule: (question) async {
          loaded.add(question);
          return [];
        },
      ),
    );
    final reply = await repository.replyTo(
      ChatMessage('Sự cố là mình nói nhầm, ngày mai mình có lịch nào?'),
    );
    expect(reply.type, ChatReplyType.schedule);
    expect(loaded, [ScheduleQuestion.tomorrow]);
  });

  test(
    'renders grounded public answers only with official UTH sources',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'intent': 'public_knowledge',
                'wording': 'Mã xét tuyển là UTHUIT05E.',
                'sources': [
                  {
                    'title': 'Tuyển sinh UTH',
                    'url': 'https://tuyensinh.ut.edu.vn/',
                  },
                  {
                    'title': 'Khác',
                    'url': 'https://ut.edu.vn.example.invalid/',
                  },
                ],
              }),
            ),
            200,
            headers: {'Content-Type': 'application/json'},
          ),
        ),
      );
      addTearDown(client.dispose);
      final repository = GeminiChatRepository(
        client,
        MockChatRepository(loadSchedule: (_) async => []),
      );
      final reply = await repository.replyTo(
        ChatMessage('Mã xét tuyển hệ tiếng Anh của CNTT là gì?'),
      );
      expect(reply.text, 'Mã xét tuyển là UTHUIT05E.');
      expect(reply.sources.single.url.host, 'tuyensinh.ut.edu.vn');
      expect(reply.topic, ChatTopic.university);
    },
  );

  test('keeps the major catalog scope when the user asks to list it', () async {
    final requests = <Map<String, dynamic>>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        requests.add(
          jsonDecode(utf8.decode(request.bodyBytes)) as Map<String, dynamic>,
        );
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'intent': 'public_knowledge',
              'topic': 'universityEnglishMajors',
              'wording': requests.length == 1
                  ? 'UTH có 4 ngành trong nhóm này.'
                  : '1. Công nghệ thông tin\n2. Ngôn ngữ Anh',
              'sources': [
                {
                  'title': 'Phòng Đào tạo UTH',
                  'url': 'https://daotao.ut.edu.vn/',
                },
              ],
            }),
          ),
          200,
          headers: {'Content-Type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(client.dispose);
    final controller = ChatController(
      GeminiChatRepository(
        client,
        MockChatRepository(loadSchedule: (_) async => []),
      ),
    );
    addTearDown(controller.dispose);

    Future<void> sendAndWait(String text) async {
      controller.send(text);
      while (controller.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    await sendAndWait('Có bao nhiêu ngành dạy hoàn toàn bằng tiếng Anh?');
    expect(
      controller.messages.first.reply?.topic,
      ChatTopic.universityEnglishMajors,
    );
    await sendAndWait('Hãy liệt kê cho mình');

    expect(requests, hasLength(2));
    expect(requests.last['previousTopic'], 'universityEnglishMajors');
    expect(
      controller.messages.last.reply?.text,
      contains('Công nghệ thông tin'),
    );
  });

  test('shares only a topic marker for conversational follow-ups', () async {
    var response =
        '{"intent":"clarify","wording":"Bạn muốn hỏi về cơ sở nào?"}';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        expect(jsonDecode(utf8.decode(request.bodyBytes)), {
          'message': 'Còn chỗ đó thì sao?',
          'afterSchedule': false,
          'previousTopic': 'university',
        });
        return http.Response.bytes(
          utf8.encode(response),
          200,
          headers: {'Content-Type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      UthCampusChatRepository(
        MockChatRepository(loadSchedule: (_) async => []),
      ),
    );
    final question = ChatMessage(
      'Còn chỗ đó thì sao?',
      previousTopic: ChatTopic.university,
    );
    final clarification = await repository.replyTo(question);
    expect(clarification.text, 'Bạn muốn hỏi về cơ sở nào?');
    expect(clarification.topic, ChatTopic.university);
    response = '{"intent":"campus_3","wording":"địa chỉ không được xác minh"}';
    final grounded = await repository.replyTo(question);
    expect(grounded.text, contains('70 đường Tô Ký'));
  });

  test(
    'uses role-aware app guidance and looks up an owned report by code',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          expect(request.url.queryParameters['reporter_id'], 'eq.owner');
          return http.Response(
            '[]',
            200,
            request: request,
            headers: {'Content-Type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final repo = LabHelpChatRepository(
        MockChatRepository(loadSchedule: (_) async => []),
        UserRole.student,
        incidents: IncidentReportStore(client, 'owner'),
      );
      final help = await repo.replyTo(
        ChatMessage('Đặt phòng cần tối thiểu bao nhiêu người?'),
      );
      expect(help.text, contains('10 người'));
      final report = await repo.replyTo(ChatMessage('SC-0015'));
      expect(report.type, ChatReplyType.text);
      expect(report.text, contains('trong tài khoản của bạn'));
    },
  );

  test('distinguishes blocked personal input and quota errors', () async {
    var status = 200;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient(
        (_) async => http.Response(
          status == 200 ? '{"intent":"privacy_blocked"}' : '{}',
          status,
          headers: {'Content-Type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      MockChatRepository(loadSchedule: (_) async => []),
    );
    final blocked = await repository.replyTo(
      ChatMessage('Cho xem dữ liệu riêng'),
    );
    expect(blocked.type, ChatReplyType.text);
    expect(blocked.text, contains('bỏ thông tin cá nhân'));
    status = 429;
    final limited = await repository.replyTo(
      ChatMessage('Cho mình xem cái đó'),
    );
    expect(limited.type, ChatReplyType.error);
    expect(limited.text, contains('hỏi khá nhanh'));
  });

  test('routes a Gemini campus intent to the public UTH catalog', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient(
        (_) async => http.Response(
          '{"intent":"campus_count"}',
          200,
          headers: {'Content-Type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      UthCampusChatRepository(
        MockChatRepository(
          loadSchedule: (_) async {
            fail('A campus question must not load bookings');
          },
        ),
      ),
    );
    final reply = await repository.replyTo(
      ChatMessage('Trường mình có mấy địa điểm học vậy?'),
    );
    expect(reply.type, ChatReplyType.text);
    expect(reply.text, startsWith('UTH có 5 cơ sở:'));
    expect(reply.text.split('\n'), hasLength(6));
  });

  test('answers campus questions before any private schedule lookup', () async {
    final repository = UthCampusChatRepository(
      MockChatRepository(
        loadSchedule: (_) async {
          fail('Public campus questions must not load bookings');
        },
      ),
    );
    for (final question in [
      'trường Đại học Giao thông vận tải gồm bao nhiêu cơ sở',
      'trường Đại học Giao thông Vận tải thành phố Hồ Chí Minh gồm bao nhiêu cơ sở',
    ]) {
      final reply = await repository.replyTo(ChatMessage(question));
      expect(reply.type, ChatReplyType.text);
      expect(reply.text, startsWith('UTH có 5 cơ sở:'));
      expect(reply.text.split('\n'), hasLength(6));
    }
    final list = await repository.replyTo(
      ChatMessage('Liệt kê các cơ sở của UTH'),
    );
    expect(list.text, contains('70 đường Tô Ký'));
    expect(list.text, isNot(contains('UTH Lab')));
    expect(list.text, isNot(contains('Nguồn')));
    final address = await repository.replyTo(ChatMessage('Cơ sở 3 ở đâu?'));
    expect(address.text, contains('70 đường Tô Ký'));
    final overview = await repository.replyTo(
      ChatMessage(
        'Hãy giới thiệu về trường Đại học Giao thông Vận tải thành phố Hồ Chí Minh',
      ),
    );
    expect(overview.type, ChatReplyType.text);
    expect(overview.text, contains('tuyensinh.ut.edu.vn/gioi-thieu/'));
    final rector = await repository.replyTo(
      ChatMessage('Hiệu trưởng trường UTH là ai?'),
    );
    expect(rector.text, contains('Nguyễn Xuân Phương'));
    expect(rector.text, contains('19/11/2026'));
    final program = await repository.replyTo(
      ChatMessage(
        'Ngành công nghệ thông tin thì học chương trinh đào tạo nào?',
      ),
    );
    expect(program.text, contains('chương trình tiên tiến'));
    expect(program.text, contains('hoàn toàn bằng tiếng Anh'));
    final booking = await repository.replyTo(
      ChatMessage('Cơ sở 2 còn phòng máy nào trống?'),
    );
    expect(booking.text, contains('tại cơ sở 3'));
  });

  test('maps a follow-up intent to the existing schedule lookup', () async {
    ScheduleQuestion? requestedSchedule;
    final asset = sampleBookingRooms.first;
    final Booking booking = (
      slot: (date: DateTime(2026, 12, 4), asset: asset.bookingKey, index: 0),
      asset: asset,
      section: null,
      studentCount: 10,
      status: BookingStatus.approved,
    );
    var remoteCalls = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        remoteCalls++;
        expect(request.url.path, '/functions/v1/classify-uth-chat');
        expect(jsonDecode(utf8.decode(request.bodyBytes)), {
          'message': remoteCalls == 1
              ? 'Thế bữa sau thì sao?'
              : 'Kiểm tra mình có ca đăng ký nào ngày mốt không?',
          'afterSchedule': true,
        });
        return http.Response(
          '{"intent":"schedule_tomorrow"}',
          200,
          headers: {'Content-Type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      MockChatRepository(
        loadSchedule: (question) async {
          requestedSchedule = question;
          return [booking];
        },
      ),
    );

    final reply = await repository.replyTo(
      ChatMessage(
        'Thế bữa sau thì sao?',
        previousSchedule: const ChatReply(ChatReplyType.schedule, ''),
      ),
    );
    expect(requestedSchedule, ScheduleQuestion.tomorrow);
    expect(reply.type, ChatReplyType.schedule);
    expect(reply.text, 'Bạn có một ca đăng ký ngày mai.');
    final location = await repository.replyTo(
      ChatMessage('Ca đó ở đâu?', previousSchedule: reply),
    );
    expect(location.text, contains(asset.name));
    expect(location.text, contains(asset.detail));
    expect(remoteCalls, 1);
    for (final text in [
      'vậy còn ngày mốt thì sao',
      'ngày mốt cơ mà',
      'còn ngày kia?',
    ]) {
      final followingDay = await repository.replyTo(
        ChatMessage(text, previousSchedule: reply),
      );
      expect(requestedSchedule, ScheduleQuestion.dayAfterTomorrow);
      expect(followingDay.text, 'Bạn có một ca đăng ký ngày mốt.');
    }
    expect(remoteCalls, 1);
    final wrongHint = await repository.replyTo(
      ChatMessage(
        'Kiểm tra mình có ca đăng ký nào ngày mốt không?',
        previousSchedule: reply,
      ),
    );
    expect(remoteCalls, 2);
    expect(requestedSchedule, ScheduleQuestion.dayAfterTomorrow);
    expect(wrongHint.text, 'Bạn có một ca đăng ký ngày mốt.');
  });

  test('keeps the local fallback and skips Gemini for suggestions', () async {
    var remoteCalls = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((_) async {
        remoteCalls++;
        return http.Response('{}', 502);
      }),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      MockChatRepository(loadSchedule: (_) async => []),
    );

    final known = await repository.replyTo(
      ChatMessage('Lịch của tôi', preferLocal: true),
    );
    expect(known.type, ChatReplyType.schedule);
    expect(remoteCalls, 0);
    final fallback = await repository.replyTo(ChatMessage('Có gì cho mình?'));
    expect(fallback.type, ChatReplyType.error);
    expect(fallback.text, 'Mình chưa trả lời được lúc này.');
    expect(remoteCalls, 1);
    await repository.replyTo(ChatMessage('Bạn có thể nói rõ hơn không?'));
    expect(remoteCalls, 1);
    final localSchedule = await repository.replyTo(ChatMessage('Lịch của tôi'));
    expect(localSchedule.type, ChatReplyType.schedule);
    expect(remoteCalls, 1);
  });
}
