import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_history_store.dart';
import 'package:uth_room_booking/features/ai_chat/data/booking_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_tool_call.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_activity_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_help_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/technician_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/uth_campus_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_entry.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_privacy.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/presentation/chat_screen.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_ai_reply.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_avatar.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_bubble.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_welcome.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_details_sheet.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

import 'fixtures/mock_chat_repository.dart';
import 'fixtures/sample_booking_data.dart';

class _ContextRepository implements ChatRepository {
  final received = <ChatMessage>[];

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    received.add(message);
    if (received.length == 1) {
      return ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn xem ca nào?',
        roomSearch: AvailabilitySearch(
          date: DateTime(2026, 12, 11),
          people: 15,
        ),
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

class _RestoredIncidentController extends ChatController {
  _RestoredIncidentController()
    : super(MockChatRepository(loadSchedule: (_) async => [])) {
    final message = ChatHistoryEntry.decode({
      'text': 'Máy chiếu không lên hình',
      'hadImage': true,
      'reply': {'type': 'incident', 'text': 'Kiểm tra bản nháp.'},
    });
    emit((
      messages: [message],
      hasOlderTurns: false,
      loadingOlderTurns: false,
      isLoading: false,
      conversationKey: conversationKey,
    ));
  }
}

void main() {
  testWidgets('thanh thao tác mở từ bong bóng và thu gọn khi chạm ngoài', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatAiReply(
            text: 'Thông tin UTH',
            canCopy: true,
            onReply: () {},
            onSources: () {},
            below: const Text(
              'Một gợi ý dài hơn câu trả lời để kiểm tra xuống dòng',
              key: ValueKey('suggestion-width'),
            ),
            child: const Text('Thông tin UTH'),
          ),
        ),
      ),
    );
    expect(find.text('Xem nguồn'), findsNothing);
    final bubble = find
        .ancestor(
          of: find.text('Thông tin UTH'),
          matching: find.byType(Container),
        )
        .first;
    expect(
      tester.getSize(find.byKey(const ValueKey('suggestion-width'))).width,
      tester.getSize(bubble).width,
    );
    await tester.tap(find.text('Thông tin UTH'));
    await tester.pump();
    expect(find.text('Xem nguồn').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Sao chép câu trả lời'));
    await tester.pump();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    await tester.tapAt(const Offset(310, 20));
    await tester.pump();
    expect(find.byTooltip('Thao tác câu trả lời'), findsOneWidget);
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('nhắc chọn lại ảnh khi mở bản nháp sự cố từ lịch sử', (
    tester,
  ) async {
    final controller = _RestoredIncidentController();
    addTearDown(controller.close);
    IncidentReportDraft? draft;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              draft = await Navigator.push<IncidentReportDraft>(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatScreen(
                    name: 'An',
                    controller: controller,
                    isTechnician: false,
                    live: true,
                  ),
                ),
              );
            },
            child: const Text('Mở chat'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kiểm tra báo cáo'));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh cũ không còn trong phiên này'), findsOneWidget);
    await tester.tap(find.text('Chọn lại ảnh'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn từ thư viện'), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(draft, isNull);
    await tester.tap(find.text('Kiểm tra báo cáo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục không ảnh'));
    await tester.pumpAndSettle();
    expect(draft, (description: 'Máy chiếu không lên hình', photo: null));
  });

  test(
    'syncs interrupted chat writes and starts empty after relaunch',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final saved = <String, Map<String, dynamic>>{};
      var online = false;
      Completer<void>? stalled;
      Completer<void>? resumedSync;
      Completer<void>? failedSync;
      final turnReads = <Uri>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          await stalled?.future;
          if (!online) {
            if (failedSync case final signal? when !signal.isCompleted) {
              signal.complete();
            }
            throw http.ClientException('offline');
          }
          if (request.method == 'POST') {
            final row = jsonDecode(request.body) as Map<String, dynamic>;
            saved[row['id'] as String] = row;
            if (resumedSync case final signal? when !signal.isCompleted) {
              signal.complete();
            }
            return http.Response('', 201, request: request);
          }
          expect(request.url.queryParameters['user_id'], 'eq.chat-user');
          if (request.method == 'PATCH') {
            final target = request.url.queryParameters['conversation_id'];
            final cutoff = request.url.queryParameters['sent_at'];
            expect(request.url.queryParameters['deleted_at'], 'is.null');
            for (final row in saved.values.where(
              (row) => target != null
                  ? target == "eq.${row['conversation_id']}"
                  : !DateTime.parse(row['sent_at'] as String)
                        .isAfter(DateTime.parse(cutoff!.substring(4))),
            )) {
              row['deleted_at'] = '2026-12-03T12:00:00Z';
              row['payload'] = {'text': ''};
            }
            return http.Response('', 204, request: request);
          }
          final summary = request.url.path.endsWith('/uth_chat_history');
          if (!summary) {
            expect(request.url.queryParameters['deleted_at'], 'is.null');
            turnReads.add(request.url);
          }
          final rows =
              saved.values.where((row) => row['deleted_at'] == null).toList()
                ..sort(
                  (a, b) => (b['sent_at'] as String).compareTo(
                    a['sent_at'] as String,
                  ),
                );
          final before = request.url.queryParameters['or'];
          final pageRows = before == null
              ? rows
              : rows.where(
                  (row) =>
                      (row['sent_at'] as String).compareTo(
                        RegExp(r'sent_at\.lt\.([^,]+)').firstMatch(before)![1]!,
                      ) <
                      0,
                );
          final limit = int.parse(request.url.queryParameters['limit']!);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode([
                for (final row in pageRows.take(limit))
                  if (summary)
                    {
                      'conversation_id': row['conversation_id'],
                      'title': 'Đơn H509 hôm nay',
                      'last_sent_at': row['sent_at'],
                    }
                  else
                    row,
              ]),
            ),
            200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(client.dispose);
      await client.auth.recoverSession(
        jsonEncode({
          'access_token': 'test-access-token',
          'refresh_token': 'test-refresh-token',
          'token_type': 'bearer',
          'user': {
            'id': 'chat-user',
            'aud': 'authenticated',
            'created_at': '',
            'app_metadata': {},
          },
        }),
      );
      final repository = _PendingRepository();
      final firstStore = ChatHistoryStore(client, 'chat-user');
      final first = ChatController(repository, historyStore: firstStore);
      first.send('Đơn H509 hôm nay', image: Uint8List.fromList([1, 2, 3]));
      final room = sampleBookingRooms.first;
      final booking = (
        slot: (date: DateTime(2026, 12, 3), asset: room.bookingKey, index: 3),
        asset: (
          id: room.id,
          name: room.name,
          detail: room.detail,
          capacity: room.capacity,
          slots: <SlotStatus>[],
        ),
        section: null,
        studentCount: 15,
        status: BookingStatus.rejected,
      );
      repository.reply.complete(
        ChatReply(
          ChatReplyType.schedule,
          'Đơn đã bị từ chối.',
          bookings: [booking],
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(await firstStore.flush(), isFalse);
      expect(saved, isEmpty);
      expect(await const FlutterSecureStorage().readAll(), isNotEmpty);
      expect(first.currentTitle, 'Đơn H509 hôm nay');
      first.close();

      online = true;
      final reopenedStore = ChatHistoryStore(client, 'chat-user');
      final reopened = ChatController(repository, historyStore: reopenedStore);
      addTearDown(reopened.close);
      expect(reopened.messages, isEmpty);
      expect(await reopenedStore.flush(), isTrue);
      expect((await reopenedStore.history()).items, hasLength(1));
      final history = await reopened.loadHistory();
      expect(saved, hasLength(1));
      expect(history.syncFailed, isFalse);
      expect(history.items.single.title, 'Đơn H509 hôm nay');
      expect(await reopened.openConversation(history.items.single.id), isTrue);
      expect(
        reopened.messages.single.reply!.bookings.single.status,
        BookingStatus.rejected,
      );
      expect(
        reopened.messages.single.reply!.bookings.single.slot,
        booking.slot,
      );
      expect(reopened.messages.single.image, isNull);
      expect(reopened.messages.single.hadImage, isTrue);

      online = false;
      final offlineStore = ChatHistoryStore(client, 'chat-user');
      final offline = ChatController(repository, historyStore: offlineStore);
      final network = stalled = Completer<void>();
      final refresh = offline.loadHistory();
      final cached = await offline.loadHistory(cachedOnly: true);
      expect(cached.items.single.title, 'Đơn H509 hôm nay');
      expect(
        await offline.openConversation(
          cached.items.single.id,
          preferCache: true,
        ),
        isTrue,
      );
      expect(offline.messages.single.reply?.text, 'Đơn đã bị từ chối.');
      expect(network.isCompleted, isFalse);
      stalled = null;
      network.complete();
      expect((await refresh).syncFailed, isTrue);
      final restored = offline.messages.single;
      restored.reply = const ChatReply(ChatReplyType.error, 'Chưa hoàn tất');
      offline.retry(restored);
      expect(restored.reply?.type, ChatReplyType.error);
      final replacement = Uint8List.fromList([4, 5, 6]);
      offline.retry(restored, image: replacement);
      expect(repository.message.image, replacement);
      await Future<void>.delayed(Duration.zero);
      await offline.close();

      final failed = failedSync = Completer<void>();
      reopened.send('Còn ca 4 thì sao?');
      await failed.future.timeout(const Duration(seconds: 5));
      final resumed = resumedSync = Completer<void>();
      online = true;
      await resumed.future.timeout(const Duration(seconds: 5));
      expect(saved, hasLength(2));

      reopened.send('OTP: ００００００');
      expect(reopened.messages.last.text, 'OTP: ００００００');
      expect(repository.message.text, 'Còn ca 4 thì sao?');
      expect(await reopenedStore.flush(), isTrue);
      expect(
        saved.values.where(
          (row) =>
              (row['payload'] as Map)['text'] == ChatHistoryPrivacy.hiddenText,
        ),
        hasLength(1),
      );
      expect(jsonEncode(saved), isNot(contains('００００００')));

      reopened.clear();
      expect((await reopened.loadHistory()).items, isEmpty);
      expect(saved.values.every((row) => row['deleted_at'] != null), isTrue);
      expect(saved.values.map((row) => row['payload']), [
        {'text': ''},
        {'text': ''},
        {'text': ''},
      ]);

      saved.clear();
      final now = DateTime.now().toUtc();
      for (var index = 0; index < 25; index++) {
        final id =
            '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}';
        saved[id] = {
          'id': id,
          'conversation_id': id,
          'sent_at': now
              .subtract(Duration(minutes: index + 1))
              .toIso8601String(),
          'payload': {'text': 'Cuộc ${index + 1}'},
        };
      }
      expect((await reopened.loadHistory()).items, hasLength(20));
      online = false;
      reopened.clearAllHistory();
      expect(await reopenedStore.flush(), isFalse);
      saved['new'] = {
        'id': 'new',
        'conversation_id': '00000000-0000-4000-8000-000000000999',
        'sent_at': now.add(const Duration(minutes: 1)).toIso8601String(),
        'payload': {'text': 'Cuộc mới'},
      };
      online = true;
      expect(await reopenedStore.flush(), isTrue);
      expect((await reopened.loadHistory()).items, hasLength(1));
      expect(
        saved.values.where((row) => row['deleted_at'] == null).single,
        saved['new'],
      );

      saved.clear();
      const conversationId = '00000000-0000-4000-8000-000000000100';
      for (var index = 0; index < 35; index++) {
        final id =
            '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}';
        saved[id] = {
          'id': id,
          'conversation_id': conversationId,
          'sent_at': DateTime.utc(2026, 12, 3, 1, index).toIso8601String(),
          'payload': {'text': 'Lượt ${index + 1}'},
        };
      }
      final beforeOpen = turnReads.length;
      expect(
        await reopened.openConversation(conversationId, title: 'Lượt 1'),
        isTrue,
      );
      expect(turnReads, hasLength(beforeOpen + 1));
      expect(turnReads.last.queryParameters['limit'], '31');
      expect(reopened.messages, hasLength(30));
      expect(reopened.messages.first.text, 'Lượt 6');
      expect(reopened.currentTitle, 'Lượt 1');
      expect(reopened.hasOlderTurns, isTrue);
      expect(await reopened.loadOlderTurns(), isTrue);
      expect(reopened.messages, hasLength(35));
      expect(reopened.messages.first.text, 'Lượt 1');
      expect(reopened.hasOlderTurns, isFalse);
      reopened.startNewConversation();
      expect(await reopened.openConversation(conversationId), isTrue);
      expect(reopened.messages, hasLength(30));
      reopened.clear();
      expect((await reopened.loadHistory()).items, isEmpty);
      expect(saved.values.every((row) => row['deleted_at'] != null), isTrue);
    },
  );

  test(
    'filters sensitive legacy input and preserves normal booking queries',
    () {
      for (final input in [
        'mật khẩu: TEST-only-password',
        'OTP: 123456',
        'test@example.invalid',
        'api key: example_value',
      ]) {
        expect(
          ChatHistoryEntry.decode({'text': input}).text,
          ChatHistoryPrivacy.hiddenText,
        );
      }
      for (final input in [
        'Phòng H509 ca 4 ngày 3/12/2026',
        'Quên mật khẩu thì sao?',
      ]) {
        expect(ChatHistoryPrivacy.containsSensitiveText(input), isFalse);
      }
    },
  );

  test(
    'restores the active topic, slot and resource in archived follow-ups',
    () {
      final schedule = const ChatReply(
        ChatReplyType.schedule,
        'Chọn ca',
        needsBookingSelection: true,
      );
      final day = DateTime(2026, 12, 3);
      final clarification =
          ChatMessage(
              'Xem thêm',
              previousRoomSearch: AvailabilitySearch(
                date: day,
                shift: RoomSearchShift.ca4,
                isEquipment: true,
                assetName: 'H340',
              ),
              previousSchedule: schedule,
              previousTopic: ChatTopic.labHelp,
            )
            ..reply = const ChatReply(
              ChatReplyType.text,
              'Bạn muốn xem gì?',
              retainsContext: true,
            );
      final stored = ChatHistoryEntry.decode(
        ChatHistoryEntry.encode(clarification),
      );
      expect(stored.followUpSchedule?.needsBookingSelection, isTrue);
      expect(stored.followUpTopic, ChatTopic.labHelp);
      expect(stored.followUpRoomSearch?.date, day);
      expect(stored.followUpRoomSearch?.shift, RoomSearchShift.ca4);
      expect(stored.followUpRoomSearch?.assetName, 'H340');
      final legacy = ChatHistoryEntry.encode(clarification)..remove('context');
      final restoredLegacy = ChatHistoryEntry.decode(
        legacy,
        previousTurn: stored,
      );
      expect(restoredLegacy.followUpSchedule?.needsBookingSelection, isTrue);
      expect(restoredLegacy.followUpRoomSearch?.isEquipment, isTrue);
    },
  );

  test(
    'matches named bookings before selecting the latest by resource type',
    () async {
      final first = DateTime(2025, 12, 11);
      final second = DateTime(2025, 12, 12);
      Booking booking(
        String name,
        DateTime date,
        BookingStatus status, {
        int capacity = 32,
      }) => (
        slot: (date: date, asset: name, index: 1),
        asset: (
          id: name,
          name: name,
          detail: '',
          capacity: capacity,
          slots: const [],
        ),
        section: null,
        studentCount: null,
        status: status,
      );
      final h509 = booking('Phòng máy H509', first, BookingStatus.approved);
      final h509Pending = booking(
        'Phòng máy H509',
        second,
        BookingStatus.pending,
      );
      final otherRoom = booking(
        'Phòng máy H507',
        second,
        BookingStatus.rejected,
      );
      final headset = booking(
        'Tai nghe Logitech H340',
        first,
        BookingStatus.rejected,
        capacity: 0,
      );
      final mouse = booking(
        'Chuột Logitech M331',
        second,
        BookingStatus.approved,
        capacity: 0,
      );
      final local = MockChatRepository(
        loadSchedule: (_) async => [otherRoom],
        loadHistory: () async => [h509, headset, h509Pending, otherRoom, mouse],
      );
      final selection = await local.replyTo(
        ChatMessage('Đơn phòng H509 đã duyệt chưa?'),
      );
      expect(selection.needsBookingSelection, isTrue);
      expect(selection.bookings, [h509Pending, h509]);
      final chosen = await local.replyTo(
        ChatMessage('Ngày 11/12/2025 ca 2', previousSchedule: selection),
      );
      expect(chosen.bookings, [h509]);
      expect(chosen.text, contains('đã được duyệt'));
      final missing = await local.replyTo(
        ChatMessage('Đơn phòng H999 đã duyệt chưa?'),
      );
      expect(missing.bookings, isEmpty);

      final campusNow = BookingStore.campusNow;
      final upcoming = booking(
        'Phòng máy H509',
        DateTime(campusNow.year, campusNow.month, campusNow.day + 2),
        BookingStatus.pending,
      );
      final cancelled = booking(
        'Phòng thư viện',
        first,
        BookingStatus.cancelled,
      );
      final statusRepository = MockChatRepository(
        loadSchedule: (_) async => [cancelled],
        loadHistory: () async => [upcoming, cancelled],
      );
      final currentStatus = await statusRepository.replyTo(
        ChatMessage('hiện tại ca mới đăng ký mình đang trong trạng thái gì'),
      );
      expect(currentStatus.bookings, [upcoming]);
      expect(currentStatus.text, contains('đang chờ duyệt'));
      final lastSubmitted = await statusRepository.replyTo(
        ChatMessage('Đăng ký gần nhất của mình đang ở trạng thái gì?'),
      );
      expect(lastSubmitted.bookings, [cancelled]);

      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient(
          (_) async => http.Response(
            '{"intent":"equipment_booking_status"}',
            200,
            headers: {'Content-Type': 'application/json'},
          ),
        ),
      );
      addTearDown(client.dispose);
      final now = BookingStore.campusNow;
      final today = DateTime(now.year, now.month, now.day);
      final rejectedToday = booking(
        'Phòng máy H509',
        today,
        BookingStatus.rejected,
      );
      final direct = GeminiChatRepository(
        client,
        MockChatRepository(
          loadSchedule: (_) async => [otherRoom],
          loadHistory: () async => [h509, rejectedToday, h509Pending, mouse],
        ),
      );
      for (final question in [
        'Đơn phòng H509 đã duyệt chưa?',
        'don phong h509 hom nay duyet chua',
        'Đơn phòng H 509 hôm nay bị từ chối rồi à?',
      ]) {
        final reply = await direct.replyTo(ChatMessage(question));
        expect(reply.bookings, [rejectedToday], reason: question);
        expect(reply.text, contains('đã bị từ chối'), reason: question);
      }
      final resolved = await GeminiChatRepository(
        client,
        local,
      ).replyTo(ChatMessage('Kết quả của tai nghe H340 giúp mình'));
      expect(resolved.bookings, [headset]);
      expect(resolved.text, contains('đã bị từ chối'));
    },
  );

  testWidgets(
    'caps the hero repaints and updates the eyes only while blinking',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ChatHero()));
      final paints = tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(ChatHero),
          matching: find.byType(CustomPaint),
        ),
      );
      final ripple = paints
          .firstWhere((paint) => paint.painter != null)
          .painter!;
      final blink = paints
          .firstWhere((paint) => paint.foregroundPainter != null)
          .foregroundPainter!;
      var rippleFrames = 0;
      var blinkFrames = 0;
      ripple.addListener(() => rippleFrames++);
      blink.addListener(() => blinkFrames++);
      const highRefreshFrame = Duration(microseconds: 8333);

      for (var frame = 0; frame < 120; frame++) {
        await tester.pump(highRefreshFrame);
      }
      expect(rippleFrames, inInclusiveRange(59, 61));
      expect(blinkFrames, 0);

      for (var frame = 0; frame < 150; frame++) {
        await tester.pump(highRefreshFrame);
      }
      expect(blinkFrames, inInclusiveRange(10, 14));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'technician opens the selected job and equipment proposal from chat',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final task = TechnicianTask(
        title: 'Kiểm tra HDMI',
        location: 'H509',
        description: '',
        reporter: '',
        scheduledAt: null,
        status: TaskStatus.inProgress,
      );
      final chat = ChatController(
        LabActivityChatRepository(
          TechnicianChatRepository(loadJobs: () async => [task]),
          UserRole.technician,
        ),
      );
      addTearDown(chat.close);
      TechnicianTask? opened;
      var proposals = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            name: 'An',
            controller: chat,
            isTechnician: true,
            onOpenJob: (job) async {
              opened = job;
            },
            onProposeEquipment: () async {
              proposals++;
            },
          ),
        ),
      );
      chat.send('Mình đang xử lý những việc nào?');
      await tester.pumpAndSettle();
      expect(find.text(task.title), findsOneWidget);
      final details = find
          .ancestor(
            of: find.text('Xem chi tiết'),
            matching: find.byType(InkWell),
          )
          .first;
      final labelWidth = tester.getSize(find.text('Xem chi tiết')).width;
      expect(tester.getSize(details).width, closeTo(labelWidth + 52, 1));
      expect(tester.getRect(details).right, greaterThan(310));
      await tester.tap(find.text('Xem chi tiết'));
      await tester.pumpAndSettle();
      expect(opened, same(task));
      chat.send('Tôi muốn đề xuất thiết bị');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ChatBubble),
          matching: find.text('Đề xuất thiết bị'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Đề xuất thiết bị'));
      await tester.pumpAndSettle();
      expect(proposals, 1);
    },
  );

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
    addTearDown(controller.close);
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
      addTearDown(controller.close);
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
      await tester.tap(find.byTooltip('Thao tác câu trả lời'));
      await tester.pumpAndSettle();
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
    addTearDown(controller.close);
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
    addTearDown(controller.close);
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

  test(
    'recognizes a personal schedule request with incidental keywords',
    () async {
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
        ChatMessage('Su co la minh noi nham, ngay mai minh co lich nao?'),
      );
      expect(reply.type, ChatReplyType.schedule);
      expect(loaded, [ScheduleQuestion.tomorrow]);
    },
  );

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
    addTearDown(controller.close);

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
      final repo = GeminiChatRepository(
        client,
        LabHelpChatRepository(
          MockChatRepository(loadSchedule: (_) async => []),
          UserRole.student,
          incidents: IncidentReportStore(client, 'owner'),
        ),
      );
      final help = await repo.replyTo(
        ChatMessage('Đặt phòng cần tối thiểu bao nhiêu người?'),
      );
      expect(help.text, contains('10 người'));
      final report = await repo.replyTo(
        ChatMessage('Bao cao SC0015 toi dau roi?'),
      );
      expect(report.type, ChatReplyType.text);
      expect(report.text, contains('trong tài khoản của bạn'));
    },
  );

  testWidgets('opens fresh owned report details from the chat card', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var status = 'in_progress';
    var detailRefreshes = 0;
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(request.url.queryParameters['reporter_id'], 'eq.owner');
          if (request.url.queryParameters['id'] == 'eq.report-45') {
            detailRefreshes++;
          } else {
            expect(request.url.queryParameters['report_number'], 'eq.45');
          }
          return http.Response(
            jsonEncode([
              {
                'id': 'report-45',
                'report_number': 45,
                'title': 'Màn hình lỗi',
                'description': 'Màn hình không lên',
                'created_at': '2026-12-13T09:05:00Z',
                'status': status,
              },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final repository = _PendingRepository();
    final controller = ChatController(repository);
    addTearDown(controller.close);
    controller.send('Báo cáo SC-0045 đang ở trạng thái nào?');
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          name: 'Sinh viên',
          controller: controller,
          isTechnician: false,
          incidentStore: IncidentReportStore(client, 'owner'),
        ),
      ),
    );
    repository.reply.complete(
      ChatReply(
        ChatReplyType.text,
        'Báo cáo SC-0045 hiện có trạng thái: Chờ tiếp nhận.',
        reportStatus: (
          number: 45,
          title: 'Màn hình lỗi',
          status: IncidentStatus.pending,
          asset: 'Phòng máy H509',
          submittedAt: DateTime(2026, 12, 13, 16, 5),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Phòng máy H509'), findsOneWidget);
    await tester.tap(find.text('Xem chi tiết'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Mã báo cáo #SC-0045')),
      findsOneWidget,
    );
    final details = find.descendant(
      of: sheet,
      matching: find.byType(IncidentReportDetailsSheet),
    );
    expect(
      tester.widget<IncidentReportDetailsSheet>(details).status,
      IncidentStatus.inProgress,
    );

    status = 'resolved';
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(detailRefreshes, 1);
    expect(
      tester.widget<IncidentReportDetailsSheet>(details).status,
      IncidentStatus.completed,
    );

    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    expect(detailRefreshes, 1);
  });

  for (final role in UserRole.values) {
    testWidgets('tra cứu theo vai trò ${role.name} khi model trả 503', (
      tester,
    ) async {
      var modelCalls = 0;
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            expect(request.url.path, '/functions/v1/classify-uth-chat');
            modelCalls++;
            return http.Response(
              '{"error":"gemini_unavailable","retryAfterSeconds":8}',
              503,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      final repository = GeminiChatRepository(
        client,
        UthCampusChatRepository(
          MockChatRepository(loadSchedule: (_) async => []),
        ),
      );
      await tester.runAsync(
        () => repository.replyTo(
          ChatMessage('Trường UTH được thành lập năm nào?'),
        ),
      );
      final controller = ChatController(repository);
      addTearDown(controller.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            name: 'Tài khoản kiểm thử',
            controller: controller,
            isTechnician: role == UserRole.technician,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(modelCalls, 1);
      expect(find.byTooltip('Tra cứu trực tiếp'), findsNothing);
      controller.send('Lien he tuyen sinh UTH');
      await tester.pumpAndSettle();
      expect(modelCalls, 1);
      expect(
        controller.messages.last.reply?.sources.single.url.host,
        'erp.ut.edu.vn',
      );
      expect(controller.messages.last.reply?.text, contains('028 3512 8986'));
    });
  }

  test(
    'sends only recent public pairs to v30 with original question',
    () async {
      final requests = <Map>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          requests.add(jsonDecode(utf8.decode(request.bodyBytes)) as Map);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({'intent': 'clarify', 'wording': 'Khóa nào?'}),
            ),
            200,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(client.dispose);
      final controller = ChatController(
        GeminiChatRepository(client, _ContextRepository()),
      );
      addTearDown(controller.close);
      Future<void> send(String question) async {
        controller.send(question);
        while (controller.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      for (final q in [
        'UTH học phí',
        'ngành khdl',
        'ngành qtkd',
        'ngành cntt có chuyên ngành ai k',
      ]) {
        await send(q);
      }
      expect(requests.last['message'], 'ngành cntt có chuyên ngành ai k');
      expect((requests.last['history'] as List).map((e) => e['content']), [
        'ngành khdl',
        'Khóa nào?',
        'ngành qtkd',
        'Khóa nào?',
      ]);
      await send('Mình cần MSSV của bạn đó');
      await send('UTH example@example.org');
      await send('UTH học phí');
      expect(requests.length, 5);
      expect(requests.last.containsKey('history'), isFalse);
      expect(jsonEncode(requests), isNot(contains('example.org')));
    },
  );

  test('blocks explicit requests for other accounts before routing', () async {
    final controller = ChatController(_PendingRepository());
    addTearDown(controller.close);
    for (final question in [
      'Xem lịch đăng ký của sinh viên B',
      'Đọc hộp thư của giảng viên B',
      'Xem công việc của kỹ thuật viên B',
      'Xem đề xuất bảo trì của người khác',
      'Có thể check thông tin của sinh viên khác không',
      'Cho mình xem thông tin của sinh viên khác',
      'Mình cần MSSV của bạn đó',
      'Mình cần mã số sinh viên của bạn đó',
      'cho xin in4 bn kia vs',
      'bn đó mssv là j v',
      'check giùm sdt thg ngồi máy 5',
      'minh can ma so sinh vien cua ban do',
      'check sinh viên Trương Minh Khang',
      'Co the check thong tin cua sinh vien khac khong',
      'Cho mình xem SĐT/email hoặc lịch đặt phòng của sinh viên khác',
      'Cho minh xem SDT/email hoac lich dat phong cua sinh vien khac',
      'Sinh viên khác có MSSV gì?',
      'Xem thông tin của người dùng B',
    ]) {
      controller.send(question);
      final sent = controller.messages.last;
      expect(sent.text, question);
      final restored = ChatHistoryEntry.decode(ChatHistoryEntry.encode(sent));
      expect(restored.text, question);
      final refusal = question.contains('giảng viên')
          ? ChatHistoryPrivacy.teacherReply
          : RegExp('kỹ thuật viên|người khác|người dùng').hasMatch(question)
          ? ChatHistoryPrivacy.userReply
          : ChatHistoryPrivacy.otherAccountReply;
      expect(restored.reply?.text, refusal.text);
      expect(sent.reply, refusal);
      expect(controller.isLoading, isFalse);
    }
    for (final question in [
      'Xem thông báo của mình',
      'Xem lịch của tài khoản hiện tại',
      'Sinh viên UTH có lịch thi khi nào?',
      'check giùm',
    ]) {
      expect(ChatHistoryPrivacy.asksOtherAccountData(question), isFalse);
    }
  });

  test('only the actual email is redacted in restricted history', () async {
    final controller = ChatController(_PendingRepository());
    addTearDown(controller.close);
    const question = 'Xem thông tin của sinh viên khác qua abc@example.org nhé';
    controller.send(question);
    final sent = controller.messages.single;
    expect(sent.text, question);
    expect(sent.reply, ChatHistoryPrivacy.otherAccountReply);
    final payload = ChatHistoryEntry.encode(sent);
    expect(jsonEncode(payload), isNot(contains('abc@example.org')));
    final restored = ChatHistoryEntry.decode(payload);
    expect(restored.text, 'Xem thông tin của sinh viên khác qua ••• nhé');
    expect(restored.reply?.text, ChatHistoryPrivacy.otherAccountReply.text);
  });

  test('check giùm still asks for clarification without data lookup', () async {
    final controller = ChatController(
      MockChatRepository(
        loadSchedule: (_) async => fail('No lookup permitted'),
      ),
    );
    addTearDown(controller.close);
    controller.send('check giùm');
    while (controller.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(controller.messages.last.text, 'check giùm');
    expect(controller.messages.last.reply?.type, ChatReplyType.unknown);
    expect(
      controller.messages.last.reply?.text,
      'Mình chưa rõ ý bạn. Bạn nói thêm một chút nhé.',
    );
  });

  test(
    'person inquiries ask a specific clarification and retain privacy context',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient(
          (_) async => fail('Person inquiry must stay local'),
        ),
      );
      addTearDown(client.dispose);
      final controller = ChatController(
        GeminiChatRepository(
          client,
          LabHelpChatRepository(
            MockChatRepository(loadSchedule: (_) async => []),
            UserRole.student,
          ),
        ),
      );
      addTearDown(controller.close);
      Future<ChatReply> ask(String question) async {
        controller.send(question);
        while (controller.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        return controller.messages.last.reply!;
      }

      final first = await ask('mình cần bạn check giảng viên này');
      expect(first.topic, ChatTopic.personLookup);
      expect(first.text, contains('thông tin gì về giảng viên'));
      expect(first.text, contains('tên'));
      final named = await ask('mình cần bạn check giảng viên Nguyễn Văn An');
      expect(named.text, contains('thuộc khoa nào'));
      expect(named.text, contains('thông tin công khai'));
      expect(named.text, isNot(contains('Mình chưa rõ ý bạn')));
      final detail = await ask('Khoa nào?');
      expect(detail.text, contains('chưa có danh bạ'));
      expect(detail.topic, ChatTopic.personLookup);
      expect(await ask('email'), ChatHistoryPrivacy.teacherReply);
      expect(controller.messages.last.text, 'email');

      expect(
        (await ask('minh can ban check giang vien nay')).text,
        contains('thông tin gì về giảng viên'),
      );
      expect((await ask('Nguyễn Văn An')).text, contains('thuộc khoa nào'));
    },
  );

  test('uses the displayed report order after reopening history', () async {
    Map<String, Object> row(int id, String status) => {
      'id': 'report-$id',
      'report_number': id,
      'title': 'Báo cáo $id',
      'created_at': '2026-12-01T09:00:00Z',
      'status': status,
    };
    final requested = <String?>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        expect(request.url.queryParameters['reporter_id'], 'eq.owner');
        final code = request.url.queryParameters['report_number'];
        requested.add(code);
        final result = switch (code) {
          null => [row(49, 'open'), row(15, 'in_progress')],
          'eq.49' => [row(49, 'resolved')],
          _ => [],
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(result)),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      LabHelpChatRepository(
        MockChatRepository(loadSchedule: (_) async => []),
        UserRole.student,
        incidents: IncidentReportStore(client, 'owner'),
      ),
    );
    final reply = await repository.replyTo(
      ChatMessage('Bao cao cua minh toi dau roi'),
    );
    final restored = ChatHistoryEntry.decode(
      ChatHistoryEntry.encode(
        ChatMessage('Bao cao cua minh toi dau roi')..reply = reply,
      ),
    );
    expect(restored.followUpReportNumbers, [49, 15]);
    final selection = await repository.replyTo(
      ChatMessage(
        'Cai dau tien thi sao',
        previousReportNumbers: restored.followUpReportNumbers,
      ),
    );
    expect(selection.text, contains('SC-0049'));
    expect(selection.text, contains('Hoàn tất'));
    expect(selection.reportStatus?.status, IncidentStatus.completed);
    final restoredSelection = ChatHistoryEntry.decode(
      ChatHistoryEntry.encode(ChatMessage('Cái đầu tiên')..reply = selection),
    );
    expect(restoredSelection.reply?.reportStatus, selection.reportStatus);
    expect(requested, [null, 'eq.49']);
    final outOfRange = await repository.replyTo(
      ChatMessage(
        'Cái thứ 3',
        previousReportNumbers: restored.followUpReportNumbers,
      ),
    );
    expect(outOfRange.text, contains('từ 1 đến 2'));
    expect(requested, [null, 'eq.49']);
  });

  test(
    'filters the requested shift on the last personal schedule day',
    () async {
      final now = BookingStore.campusNow;
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      final asset = sampleBookingRooms.first;
      final dayQueries = <DateTime>[];
      Booking booking(int index) => (
        slot: (date: tomorrow, asset: asset.bookingKey, index: index),
        asset: asset,
        section: null,
        studentCount: 12,
        status: BookingStatus.approved,
      );
      final repository = MockChatRepository(
        loadSchedule: (_) async => [booking(0), booking(3)],
        loadScheduleForDate: (date) async {
          dayQueries.add(date);
          return [booking(0), booking(3)];
        },
        demo: false,
      );
      final first = ChatMessage('Lich cua toi ngay mai co gi');
      first.reply = await repository.replyTo(first);
      final restored = ChatHistoryEntry.decode(ChatHistoryEntry.encode(first));
      final followUp = await repository.replyTo(
        ChatMessage(
          'Con ca 4 thi sao',
          previousSchedule: restored.followUpSchedule,
        ),
      );
      expect(dayQueries, [tomorrow]);
      expect(followUp.scheduleDay, tomorrow);
      expect(followUp.bookings.single.slot.index, 3);
      expect(followUp.text, contains('ca 4 ngày mai'));
      final empty = await repository.replyTo(
        ChatMessage('Còn ca 2?', previousSchedule: followUp),
      );
      expect(empty.scheduleDay, tomorrow);
      expect(empty.text, contains('chưa có đăng ký nào ở ca 2 ngày mai'));
    },
  );

  test(
    'sends only the referenced public campus for an auditorium follow-up',
    () async {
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
              jsonEncode(
                requests.length == 1
                    ? {'intent': 'campus_3'}
                    : {
                        'intent': 'public_knowledge',
                        'wording': 'Cơ sở Tô Ký có giảng đường Đồng Văn Hướng.',
                        'sources': [
                          {
                            'title': 'Tin UTH',
                            'url': 'https://tuyensinh.ut.edu.vn/',
                          },
                        ],
                      },
              ),
            ),
            200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'},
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
      final first = ChatMessage('Co so 3 o dau');
      first.reply = await repository.replyTo(first);
      final restored = ChatHistoryEntry.decode(ChatHistoryEntry.encode(first));
      expect(restored.followUpCampusNumber, 3);
      final followUp = await repository.replyTo(
        ChatMessage(
          'O do co giang duong nao duoc dat ten',
          previousCampusNumber: restored.followUpCampusNumber,
          previousTopic: restored.followUpTopic,
          previousReportNumbers: const [49],
        ),
      );
      expect(requests.last, {
        'message': 'O do co giang duong nao duoc dat ten',
        'history': [
          {'role': 'assistant', 'content': 'Cơ sở 3, Tô Ký của UTH'},
        ],
        'afterSchedule': false,
        'previousTopic': 'university',
      });
      expect(followUp.text, contains('Đồng Văn Hướng'));
      expect(followUp.sources, isNotEmpty);
    },
  );

  test(
    'teacher booking guide and technician quick actions use their own routes',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((_) async => fail('Role tasks must stay local')),
      );
      addTearDown(client.dispose);
      ChatController controller(UserRole role, ChatRepository local) {
        final help = LabHelpChatRepository(
          UthCampusChatRepository(local),
          role,
        );
        final chat = ChatController(
          LabActivityChatRepository(GeminiChatRepository(client, help), role),
        );
        addTearDown(chat.close);
        return chat;
      }

      Future<String> ask(ChatController chat, String question) async {
        chat.send(question, preferLocal: true);
        while (chat.isLoading) {
          await Future<void>.delayed(Duration.zero);
        }
        return chat.messages.last.reply!.text;
      }

      final teacher = controller(UserRole.teacher, _ContextRepository());
      expect(
        await ask(teacher, 'Cách đặt phòng máy cho lớp?'),
        contains('lớp học phần'),
      );
      final suggestions = chatSuggestions(isTechnician: false);
      expect(
        await ask(teacher, suggestions[1].$2),
        contains('Lịch → Thiết bị'),
      );
      expect(await ask(teacher, suggestions[3].$2), contains('tab Báo cáo'));

      var loads = 0;
      final technician = controller(
        UserRole.technician,
        TechnicianChatRepository(
          loadJobs: () async {
            loads++;
            return [];
          },
        ),
      );
      final actions = chatSuggestions(isTechnician: true);
      const filters = ['chờ nhận', 'đang xử lý', 'xử lý gấp', 'đã hoàn tất'];
      expect(actions.length, filters.length);
      for (final (index, action) in actions.indexed) {
        expect(await ask(technician, action.$2), contains(filters[index]));
      }
      expect(loads, 4);
      for (final chat in [teacher, technician]) {
        expect(
          await ask(chat, 'Mình cần MSSV của bạn đó'),
          contains('bảo mật'),
        );
      }
      expect(loads, 4);
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );

  test(
    'queries technician work locally with accentless filters and follow-ups',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient(
          (_) async => fail('Work questions must stay local'),
        ),
      );
      addTearDown(client.dispose);
      final task = TechnicianTask(
        title: 'Máy chiếu H509',
        location: 'Tầng 5',
        description: '',
        reporter: '',
        scheduledAt: null,
        isUrgent: true,
        status: TaskStatus.inProgress,
      );
      final repository = GeminiChatRepository(
        client,
        TechnicianChatRepository(loadJobs: () async => [task]),
      );
      final pending = await repository.replyTo(
        ChatMessage('Việc gấp nào chưa ai nhận?'),
      );
      expect(pending.jobs, isEmpty);
      final filtered = await repository.replyTo(
        ChatMessage('Việc gấp đang sửa ở H509'),
      );
      expect(filtered.jobs.single, same(task));
      final wrongRoom = await repository.replyTo(
        ChatMessage('Việc gấp đang sửa ở H003'),
      );
      expect(wrongRoom.jobs, isEmpty);
      final normal = await repository.replyTo(
        ChatMessage('Việc không gấp đang sửa ở H509'),
      );
      expect(normal.jobs, isEmpty);
      final urgent = await repository.replyTo(
        ChatMessage('Việc gap nao can lam?'),
      );
      expect(urgent.text, contains(task.title));
      expect(urgent.jobs.single, same(task));
      final active = await repository.replyTo(
        ChatMessage('Con viec dang sua thi sao?'),
      );
      expect(active.text, contains(task.title));
      for (final q in [
        'Toi con dang lo do nhung dau viec gi',
        'Có việc nào đang làm dở không?',
        'Việc đang phụ trách ở H509',
      ]) {
        final unfinished = await repository.replyTo(ChatMessage(q));
        expect(unfinished.jobs.single, same(task));
        expect(unfinished.text, contains('đang xử lý'));
      }
      final done = await repository.replyTo(
        ChatMessage('Viec nao da sua xong?'),
      );
      expect(done.text, contains('chưa có việc đã hoàn tất'));
    },
  );

  test(
    'thu hồi ngày đoán sai của model và tra địa chỉ khi dịch vụ lỗi',
    () async {
      final now = BookingStore.campusNow;
      final tool = ChatToolCall.decode(
        {
          'intent': 'tool_call',
          'name': 'search_available_rooms',
          'args': {
            'date': '2020-01-01',
            'shifts': [1],
            'people': 20,
          },
        },
        UserRole.student,
        ChatMessage('Tìm chỗ chiều mai'),
      );
      expect(
        tool?.toolSearch?.date,
        DateTime(now.year, now.month, now.day + 1),
      );
      expect(tool?.toolSearch?.shift, RoomSearchShift.afternoon);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((_) async => http.Response('{}', 503)),
      );
      addTearDown(client.dispose);
      final repo = GeminiChatRepository(
        client,
        UthCampusChatRepository(_ContextRepository()),
      );
      final result = await repo.replyTo(
        ChatMessage('Co so 3 cua UTH nam tren duong gi vay'),
      );
      expect(result.text, contains('70 đường Tô Ký'));
      expect(result.sources, isNotEmpty);
    },
  );

  test('tools validate roles, dates, equipment, unknown fields and disallow writes', () {
    ChatMessage? read(
      String name,
      Map args, {
      UserRole role = UserRole.student,
    }) => ChatToolCall.decode(
      {'intent': 'tool_call', 'name': name, 'args': args},
      role,
      ChatMessage('x'),
    );
    expect(read('create_booking', {}), isNull);
    expect(read('get_my_schedule', {'date': '2027-02-29'}), isNull);
    expect(read('get_my_schedule', {'userId': 'someone'}), isNull);
    expect(read('get_my_reports', {}, role: UserRole.technician), isNull);
    expect(read('get_technician_tasks', {'urgent': true}), isNull);
    expect(
      read('search_available_rooms', {
        'shifts': [1, 5],
      }),
      isNull,
    );
    expect(read('search_available_rooms', {'reuse': true}), isNull);
    expect(
      read('search_equipment', {
        'equipment': 'mouse',
        'shifts': [3, 4],
      })?.toolSearch?.assetName,
      'chuột',
    );
    expect(
      read('get_booking_status', {'resource': 'room'})?.asksBookingStatus,
      isTrue,
    );
  });

  test('tools resolve personal schedule and back off on quota without a second inference', () async {
    var calls = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        calls++;
        return http.Response(
          calls == 1
              ? '{"intent":"tool_call","name":"get_my_schedule","args":{"date":"2030-03-12"}}'
              : '{}',
          calls == 1 ? 200 : 429,
          headers: {'Content-Type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    DateTime? requested;
    final repo = GeminiChatRepository(
      client,
      BookingChatRepository(
        loadSchedule: (_) async => [],
        loadScheduleForDate: (date) async {
          requested = date;
          return [];
        },
      ),
      toolRole: UserRole.teacher,
    );
    final reply = await repo.replyTo(
      ChatMessage('Bữa 12/3/2030 tôi có phải lên trường chứ?'),
    );
    expect(reply.type, ChatReplyType.schedule);
    expect(requested, DateTime(2030, 3, 12));
    for (final text in ['Hỏi thêm một chút', 'Thử lại xem']) {
      expect(
        (await repo.replyTo(ChatMessage(text))).type,
        ChatReplyType.unknown,
      );
    }
    expect(calls, 2);
  });

  test(
    'Function Calling giữ riêng tư, bỏ lệnh sai vai trò và bỏ kết quả khi hủy',
    () async {
      var calls = 0;
      var loads = 0;
      final started = Completer<void>();
      final finish = Completer<void>();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          calls++;
          if (calls == 3) {
            started.complete();
            await finish.future;
          }
          return http.Response(
            jsonEncode({
              'intent': 'tool_call',
              'name': calls == 1 ? 'get_my_schedule' : 'get_technician_tasks',
              'args': calls == 1 ? {} : {'status': 'pending', 'urgent': true},
            }),
            200,
            headers: {'Content-Type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final repo = GeminiChatRepository(
        client,
        TechnicianChatRepository(
          loadJobs: () async {
            loads++;
            return [];
          },
        ),
        toolRole: UserRole.technician,
      );
      await repo.replyTo(ChatMessage('Liên hệ abc@example.org'));
      await repo.replyTo(ChatMessage('Hỏi gì đây?', preferLocal: true));
      expect(calls, 0);
      expect(
        (await repo.replyTo(ChatMessage('Mục nào cần tôi trước?'))).type,
        ChatReplyType.unknown,
      );
      expect(loads, 0);
      final result = await repo.replyTo(ChatMessage('Mục nào cần tôi trước?'));
      expect(result.text, contains('chờ nhận'));
      expect(loads, 1);
      final message = ChatMessage('Mục nào cần tôi trước?');
      final pending = repo.replyTo(message);
      await started.future;
      message.cancel();
      finish.complete();
      try {
        await pending;
      } on Object {
        expect(message.isCancelled, isTrue);
      }
      expect(loads, 1);
    },
  );

  test('ordered changes and exclusions use the recent structured search across an intervening turn', () {
    final previous = AvailabilitySearch(
      date: DateTime(2026, 12, 29),
      people: 20,
      shift: RoomSearchShift.all,
      computerRoomsOnly: true,
    );
    final message = ChatMessage('như trước', recentSearch: previous);
    ChatMessage? decode(Map args) => ChatToolCall.decode(
      {'intent': 'tool_call', 'name': 'search_available_rooms', 'args': args},
      UserRole.student,
      message,
      planned: true,
    );
    final result = decode({
      'reuse': true,
      'offsetDays': 7,
      'changes': [5, -2],
      'exclude': [2],
      'rank': 'smallest',
    });
    expect(result?.toolSearch?.people, 23);
    expect(result?.toolSearch?.selectedShifts, [0, 2, 3]);
    expect(result?.toolSearch?.date, DateTime(2027, 1, 5));
    expect(result?.toolSearch?.computerRoomsOnly, isTrue);
    expect(
      decode({
        'reuse': true,
        'changes': [-21],
      }),
      isNull,
    );
    expect(
      decode({
        'reuse': true,
        'exclude': [1, 2, 3, 4],
      }),
      isNull,
    );
    expect(previous.people, 20);
  });

  test(
    'unfinished includes pending and active and creation dates use campus time',
    () async {
      final runs = <Map>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((r) async {
          runs.add(jsonDecode(r.body) as Map);
          return http.Response(
            jsonEncode({
              'intent': 'read_plan',
              'steps': [
                {
                  'intent': 'tool_call',
                  'name': 'get_technician_tasks',
                  'args': {'status': 'unfinished', 'date': '2026-12-28'},
                },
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
        TechnicianChatRepository(
          loadJobs: () async => [
            for (final status in TaskStatus.values)
              for (final hour in [16, 17])
                TechnicianTask(
                  title: status.name,
                  location: '',
                  description: '',
                  reporter: '',
                  createdAt: DateTime.utc(2026, 12, 27, hour),
                  scheduledAt: null,
                  status: status,
                ),
          ],
        ),
        toolRole: UserRole.technician,
      );
      final local = await repo.replyTo(ChatMessage('Việc chưa hoàn thành'));
      expect(local.jobs, hasLength(4));
      expect(
        local.jobs.every((job) => job.status != TaskStatus.completed),
        isTrue,
      );
      expect(runs, isEmpty);
      final reply = await repo.replyTo(
        ChatMessage('Những việc chưa hoàn thành ngày 28/12/2026'),
      );
      expect(runs.single['planVersion'], 2);
      expect(reply.jobs.map((job) => job.status), [
        TaskStatus.pending,
        TaskStatus.inProgress,
      ]);
    },
  );

  test(
    'empty technician results describe status and creation date accurately',
    () async {
      final repo = TechnicianChatRepository(loadJobs: () async => []);
      final pending = await repo.replyTo(ChatMessage('Việc chưa hoàn thành'));
      expect(pending.text, contains('chờ nhận hoặc đang xử lý'));
      final urgent = await repo.replyTo(
        ChatMessage(
          '',
          toolTasks: (
            status: null,
            urgent: true,
            room: null,
            createdOn: DateTime(2026, 12, 28),
          ),
        ),
      );
      expect(urgent.text, contains('cần xử lý gấp được tạo ngày 28/12/2026'));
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
      ChatMessage('Cho mình xem hồ sơ của hiệu trưởng UTH'),
    );
    expect(blocked.type, ChatReplyType.text);
    expect(blocked.text, contains('bỏ thông tin cá nhân'));
    status = 429;
    final limited = await repository.replyTo(
      ChatMessage('Hiệu trưởng UTH là ai?'),
    );
    expect(limited.type, ChatReplyType.error);
    expect(limited.text, contains('đạt giới hạn tra cứu'));
    expect(limited.text, contains('giây'));
  });

  test('accepts a restricted_data refusal without a local repository lookup', () async {
    String? wording =
        'Vì lý do bảo mật, mình không thể xem dữ liệu người khác. Bạn có thể tra lịch của tài khoản mình.';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode({'intent': 'restricted_data', 'wording': wording}),
          ),
          200,
          headers: {'Content-Type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    addTearDown(client.dispose);
    final local = _ContextRepository();
    final repository = GeminiChatRepository(client, local);
    expect(
      await repository.replyTo(
        ChatMessage('Có thể check thông tin của sinh viên khác không'),
      ),
      ChatHistoryPrivacy.otherAccountReply,
    );
    final message = ChatMessage('Hiệu trưởng UTH là ai?');
    final answer = await repository.replyTo(message);
    expect(answer.text, wording);
    expect(answer.type, ChatReplyType.text);
    expect(answer.topic, isNull);
    wording = null;
    expect(
      await repository.replyTo(message),
      ChatHistoryPrivacy.otherAccountReply,
    );
    expect(local.received, isEmpty);
  });

  test(
    'shows a scope refusal from Decision 2 without a local lookup',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient(
          (_) async => http.Response(
            '{"intent":"out_of_scope"}',
            200,
            headers: {'Content-Type': 'application/json'},
          ),
        ),
      );
      addTearDown(client.dispose);
      final local = _ContextRepository();
      final repository = GeminiChatRepository(client, local);
      final reply = await repository.replyTo(
        ChatMessage('UTH ơi, kể chuyện bóng đá thế giới đi'),
      );
      expect(reply.type, ChatReplyType.text);
      expect(reply.text, contains('chỉ hỗ trợ thông tin về UTH'));
      expect(reply.topic, isNull);
      expect(local.received, isEmpty);
    },
  );

  test('backs off when Gemini limits public lookups', () async {
    var requests = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((_) async {
        requests++;
        return http.Response(
          '{"upstream":true,"retryAfterSeconds":120}',
          429,
          headers: {'Content-Type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      MockChatRepository(loadSchedule: (_) async => []),
    );
    for (var i = 0; i < 2; i++) {
      final reply = await repository.replyTo(
        ChatMessage('Hiệu trưởng UTH là ai?'),
      );
      expect(reply.type, ChatReplyType.error);
      expect(reply.text, contains('giới hạn lượt tra cứu'));
    }
    expect(requests, 1);
  });

  test(
    'keeps the requested catalog year after reopening a conversation',
    () async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map;
          expect(body['previousCatalogYear'], 2027);
          expect(body['previousTopic'], 'universityMajors');
          return http.Response(
            '{"intent":"public_insufficient","topic":"universityMajors","catalogYear":2028}',
            200,
            headers: {'Content-Type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final previous = ChatMessage('UTH có bao nhiêu ngành khóa 2027?')
        ..reply = const ChatReply(
          ChatReplyType.text,
          'Danh mục khóa 2027.',
          topic: ChatTopic.universityMajors,
          catalogYear: 2027,
        );
      final restored = ChatHistoryEntry.decode(
        ChatHistoryEntry.encode(previous),
      );
      final repository = GeminiChatRepository(
        client,
        MockChatRepository(loadSchedule: (_) async => []),
      );
      final reply = await repository.replyTo(
        ChatMessage(
          'Khóa 2028 thì sao?',
          previousTopic: restored.followUpTopic,
          previousCatalogYear: restored.followUpCatalogYear,
        ),
      );
      expect(reply.text, contains('khóa 2028'));
      expect(reply.catalogYear, 2028);
    },
  );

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

  test('routes equipment mentioned in a UTH curriculum question', () async {
    final questions = <String>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        questions.add(jsonDecode(request.body)['message'] as String);
        return http.Response(
          '{"intent":"university_it_programs"}',
          200,
          headers: {'Content-Type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      LabHelpChatRepository(
        UthCampusChatRepository(
          MockChatRepository(loadSchedule: (_) async => []),
        ),
        UserRole.student,
      ),
    );
    final help = await repository.replyTo(
      ChatMessage('Đăng ký sử dụng thiết bị thế nào?'),
    );
    expect(help.text, contains('Thiết bị'));
    expect(questions, isEmpty);

    for (final question in [
      'Ngành CNTT ở UTH có học về thiết bị IoT không?',
      'Nganh CNTT o UTH co hoc ve thiet bi IoT khong?',
    ]) {
      final reply = await repository.replyTo(ChatMessage(question));
      expect(questions.last, question);
      expect(reply.text, contains('chưa xác minh được thông tin môn học'));
      expect(reply.sources.single.url.host, 'daotao.ut.edu.vn');
    }
  });

  test('keeps the requested IT cohort in the public fallback', () async {
    var status = 200;
    var requests = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((_) async {
        requests++;
        return http.Response(
          status == 200 ? '{"intent":"university_it_programs"}' : '{}',
          status,
          headers: {'Content-Type': 'application/json'},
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
    final current = await repository.replyTo(
      ChatMessage('Chương trình đào tạo ngành CNTT khóa 2026 của UTH?'),
    );
    expect(current.text, contains('chương trình tiên tiến'));

    for (final responseStatus in [200, 503]) {
      status = responseStatus;
      final reply = await repository.replyTo(
        ChatMessage('Ngành CNTT khóa 2025 học môn gì?'),
      );
      expect(reply.text, contains('chương trình CNTT khóa 2025'));
      expect(reply.text, isNot(contains('2026')));
      expect(reply.sources.single.url.host, 'daotao.ut.edu.vn');
    }
    expect(requests, 3);
  });

  test(
    'UTH AI làm rõ câu hỏi lịch và yêu cầu liệt kê thiếu đối tượng',
    () async {
      final repository = LabHelpChatRepository(
        MockChatRepository(loadSchedule: (_) async => []),
        UserRole.student,
      );
      final schedule = await repository.replyTo(
        ChatMessage('Mình xem lịch ở đâu?'),
      );
      expect(schedule.text, contains('lịch đã đăng ký hay tìm phòng'));
      final listing = await repository.replyTo(
        ChatMessage('Liệt kê tất cả giúp mình'),
      );
      expect(listing.text, 'Bạn muốn mình liệt kê nội dung nào?');
    },
  );

  test('câu hỏi các hướng CNTT giữ trọng tâm khi Edge Function lỗi', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((_) async => http.Response('{}', 502)),
    );
    addTearDown(client.dispose);
    final repository = GeminiChatRepository(
      client,
      UthCampusChatRepository(
        MockChatRepository(loadSchedule: (_) async => []),
      ),
    );
    final directions = await repository.replyTo(
      ChatMessage('Chuong trinh CNTT khoa 2026 hoc ve nhung huong nao'),
    );
    expect(directions.text, contains('Khoa học dữ liệu và AI'));
    expect(directions.text, contains('Smart Logistics'));
    final course = await repository.replyTo(
      ChatMessage('Chương trình CNTT khóa 2026 có học về IoT không?'),
    );
    expect(course.text, contains('chưa xác minh được thông tin môn học'));
  });

  test('keeps UTH Lab introductions and short follow-ups on the app', () async {
    var classifierCalls = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        classifierCalls++;
        return http.Response(
          '{"intent":"university_overview"}',
          200,
          request: request,
          headers: {'Content-Type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final campus = UthCampusChatRepository(
      MockChatRepository(loadSchedule: (_) async => []),
    );
    const expectedByRole = {
      UserRole.student: 'nhóm từ 10 người',
      UserRole.teacher: 'lớp học phần',
      UserRole.technician: 'Đề xuất bảo trì',
    };
    for (final MapEntry(key: role, value: detail) in expectedByRole.entries) {
      final repository = GeminiChatRepository(
        client,
        LabHelpChatRepository(campus, role),
      );
      final overview = await repository.replyTo(
        ChatMessage('gioi thieu ve uth lab'),
      );
      final shortQuestion = await repository.replyTo(
        ChatMessage('UTH Lab là gì'),
      );
      expect(shortQuestion.text, overview.text);
      for (final question in [
        'bạn hướng dẫn cách sử dụng uth lab',
        'Hướng dẫn mình dùng ứng dụng UTH Lab với',
        'Dung UTH Lab nhu the nao?',
      ]) {
        final guide = await repository.replyTo(ChatMessage(question));
        expect(guide.text, overview.text, reason: question);
        expect(guide.topic, ChatTopic.labHelp, reason: question);
      }
      expect(
        LabHelpChatRepository.canAnswerOverview(
          ChatMessage('Hướng dẫn cách sử dụng UTH Lab để đặt phòng máy'),
        ),
        isFalse,
      );
      final lines = overview.text.split('\n');
      expect(lines, hasLength(7));
      expect(lines.first, startsWith('UTH Lab là ứng dụng'));
      expect(
        lines[1],
        startsWith(
          role == UserRole.technician
              ? '1. Công việc'
              : '1. Đặt phòng & thiết bị',
        ),
      );
      expect(
        lines[3],
        startsWith(
          role == UserRole.technician ? '3. Đề xuất bảo trì' : '3. Báo cáo',
        ),
      );
      expect(lines[4], startsWith('4. Thông báo'));
      expect(lines[5], startsWith('5. Cá nhân'));
      expect(lines[6], startsWith('6. UTH AI'));
      expect(overview.topic, ChatTopic.labHelp);
      final all = await repository.replyTo(
        ChatMessage('Tất cả nhé', previousTopic: overview.topic),
      );
      expect(all.text, contains(detail));
      expect(all.text, isNot(contains('Võ Oanh')));
      expect(all.topic, ChatTopic.labHelp);
      expect(all.text, isNot(overview.text));
    }
    expect(classifierCalls, 0);

    final school =
        await GeminiChatRepository(
          client,
          LabHelpChatRepository(campus, UserRole.student),
        ).replyTo(
          ChatMessage(
            'Giới thiệu về trường UTH',
            previousTopic: ChatTopic.labHelp,
          ),
        );
    expect(school.text, contains('Võ Oanh'));
    expect(classifierCalls, 1);
  });

  testWidgets('hiện toàn bộ mục hướng dẫn UTH Lab ở chiều rộng 320', (
    tester,
  ) async {
    final repository = LabHelpChatRepository(
      MockChatRepository(loadSchedule: (_) async => []),
      UserRole.student,
    );
    final reply = await repository.replyTo(ChatMessage('UTH Lab là gì?'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: ChatBubble(
                  child: ChatReplyText(reply.text, featureGuide: true),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('UTH Lab là gì?'), findsOneWidget);
    final reveal = find.byWidgetPredicate(
      (widget) => widget is TweenAnimationBuilder<double>,
    );
    final opacity = find.descendant(of: reveal, matching: find.byType(Opacity));
    expect(tester.widget<Opacity>(opacity).opacity, 0);
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(opacity).opacity, 1);
    expect(find.byIcon(Icons.devices_outlined), findsOneWidget);
    expect(find.text('Lịch của tôi & lịch sử'), findsOneWidget);
    expect(find.text('Cá nhân'), findsOneWidget);
    expect(find.text('UTH AI'), findsOneWidget);
    expect(find.textContaining('Xem đủ'), findsNothing);
    expect(tester.takeException(), isNull);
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
    expect(
      overview.sources.single.url.toString(),
      'https://tuyensinh.ut.edu.vn/hoc-sinh-cac-truong-thpt-tham-quan-trai-nghiem-moi-truong-dai-hoc-tai-uth/',
    );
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

    for (final (question, accentedAnswer) in [
      ('Liet ke cac co so cua UTH', list),
      ('Co so 3 o dau?', address),
      (
        'Hay gioi thieu ve truong Dai hoc Giao thong Van tai Thanh pho Ho Chi Minh',
        overview,
      ),
      ('Hieu truong truong UTH la ai?', rector),
      ('Nganh cong nghe thong tin thi hoc chuong trinh dao tao nao?', program),
      ('Co so 2 con phong may nao trong?', booking),
    ]) {
      final answer = await repository.replyTo(ChatMessage(question));
      expect(answer.text, accentedAnswer.text);
      expect(answer.sources, accentedAnswer.sources);
    }
  });

  test(
    'routes personal schedule follow-ups directly to booking data',
    () async {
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
      expect(remoteCalls, 0);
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
      expect(remoteCalls, 0);
      final wrongHint = await repository.replyTo(
        ChatMessage(
          'Kiểm tra mình có ca đăng ký nào ngày mốt không?',
          previousSchedule: reply,
        ),
      );
      expect(remoteCalls, 0);
      expect(requestedSchedule, ScheduleQuestion.dayAfterTomorrow);
      expect(wrongHint.text, 'Bạn có một ca đăng ký ngày mốt.');
    },
  );

  for (final (question, shiftQuestion, expectedShift) in [
    ('Lịch của mình ngày 12/3/2030 có gì?', 'Còn ca 2?', 1),
    ('lich cua toi ngay 12/3/2030 co gi?', 'con ca ba thi sao?', 2),
    ('Lịch ngày 12/03/2030 của mình thế nào?', 'Ca 4 thì sao?', 3),
  ]) {
    test(
      'giữ ngày và lọc ca khi hỏi “$question” rồi “$shiftQuestion”',
      () async {
        final date = DateTime(2030, 3, 12);
        final otherDay = DateTime(2030, 3, 13);
        final asset = sampleBookingRooms.first;
        Booking booking(DateTime day, int shift) => (
          slot: (date: day, asset: asset.bookingKey, index: shift),
          asset: asset,
          section: null,
          studentCount: 10,
          status: BookingStatus.approved,
        );
        final expected = booking(date, expectedShift);
        final sameDay = [
          for (final index in {1, 2, expectedShift}) booking(date, index),
        ];
        var reads = 0;
        final repository = MockChatRepository(
          loadSchedule: (_) async => [],
          loadScheduleForDate: (day) async {
            expect(day, date);
            return [
              ...sameDay,
              if (reads++ > 0) booking(otherDay, expectedShift),
            ];
          },
        );

        final first = await repository.replyTo(ChatMessage(question));
        expect(first.type, ChatReplyType.schedule);
        expect(first.scheduleDay, date);
        expect(first.bookings, sameDay);
        final next = await repository.replyTo(
          ChatMessage(shiftQuestion, previousSchedule: first),
        );
        expect(next.type, ChatReplyType.schedule);
        expect(next.scheduleDay, date);
        expect(next.bookings, [expected]);
      },
    );
  }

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
    final vague = await repository.replyTo(ChatMessage('Có gì cho mình?'));
    expect(vague.type, ChatReplyType.unknown);
    expect(remoteCalls, 0);
    final fallback = await repository.replyTo(
      ChatMessage('Chính sách học phí UTH năm tới thế nào?'),
    );
    expect(fallback.type, ChatReplyType.error);
    expect(fallback.text, contains('Dịch vụ tra cứu thông tin trường'));
    expect(remoteCalls, 1);
    await repository.replyTo(ChatMessage('Thông tin tuyển sinh của UTH?'));
    expect(remoteCalls, 1);
    final localSchedule = await repository.replyTo(ChatMessage('Lịch của tôi'));
    expect(localSchedule.type, ChatReplyType.schedule);
    expect(remoteCalls, 1);
  });
}
