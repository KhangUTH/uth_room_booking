import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/router/app_router.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_entrance.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_welcome.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/presentation/schedule_view.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_calendar.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_history_card.dart';
import 'package:uth_room_booking/shared/layouts/main_shell.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

import 'fixtures/mock_chat_repository.dart';
import 'fixtures/sample_booking_data.dart';
import 'fixtures/shell_initial_data.dart';
import 'support/widget_test_helpers.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('truy vấn lịch một ngày theo tài khoản và múi giờ Việt Nam', () async {
    Uri? requested;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requested = request.url;
        return http.Response(
          '[]',
          200,
          request: request,
          headers: {'Content-Type': 'application/json'},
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
          'id': 'test-user',
          'aud': 'authenticated',
          'created_at': '',
          'app_metadata': {},
        },
      }),
    );
    await BookingStore(client).bookingsOn(DateTime(2026, 12, 31));
    expect(requested?.path, '/rest/v1/bookings');
    expect(requested?.queryParameters['user_id'], 'eq.test-user');
    expect(requested?.queryParametersAll['start_time'], [
      'gte.2026-12-31T00:00:00+07:00',
      'lt.2027-01-01T00:00:00+07:00',
    ]);
  });

  test('Trợ lý lọc lịch theo ngày và tìm ca sắp tới', () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final dayAfterTomorrow = DateTime(now.year, now.month, now.day + 2);
    final room = sampleBookingRooms.first;
    Booking entry(DateTime day, int index, BookingStatus status) => (
      slot: (date: day, asset: room.bookingKey, index: index),
      asset: room,
      section: null,
      studentCount: 10,
      status: status,
    );
    final completed = entry(today, 0, BookingStatus.completed);
    final cancelled = entry(tomorrow, 0, BookingStatus.cancelled);
    final next = entry(tomorrow, 1, BookingStatus.pending);
    final later = entry(tomorrow, 2, BookingStatus.approved);
    final followingDay = entry(dayAfterTomorrow, 3, BookingStatus.approved);
    final controller = BookingController(
      initialCatalog: testCatalog,
      initialCourses: sampleTeachingCourses,
      today: today,
      role: UserRole.student,
      initialBookings: [later, cancelled, next, followingDay, completed],
    );
    addTearDown(controller.close);

    expect(await controller.answerScheduleQuestion(ScheduleQuestion.today), [
      completed,
    ]);
    expect(await controller.answerScheduleQuestion(ScheduleQuestion.tomorrow), [
      next,
      later,
    ]);
    expect(
      await controller.answerScheduleQuestion(
        ScheduleQuestion.dayAfterTomorrow,
      ),
      [followingDay],
    );
    expect(await controller.answerScheduleQuestion(ScheduleQuestion.next), [
      next,
    ]);
    final dated = MockChatRepository(
      loadSchedule: controller.answerScheduleQuestion,
      loadScheduleForDate: (date) =>
          controller.answerScheduleQuestion(ScheduleQuestion.today, date: date),
    );
    final calendarDay =
        '${dayAfterTomorrow.day}/${dayAfterTomorrow.month}/${dayAfterTomorrow.year}';
    final calendarReply = await dated.replyTo(
      ChatMessage('Lịch của mình ngày $calendarDay có gì?'),
    );
    expect(calendarReply.bookings, [followingDay]);
    expect(calendarReply.text, contains(calendarDay));
    final weekday = await dated.replyTo(
      ChatMessage('Vậy thứ Sáu tuần sau?', previousSchedule: calendarReply),
    );
    final nextFriday = DateTime(
      today.year,
      today.month,
      today.day + DateTime.friday - today.weekday + 7,
    );
    expect(weekday.type, ChatReplyType.schedule);
    expect(
      weekday.text,
      contains('${nextFriday.day}/${nextFriday.month}/${nextFriday.year}'),
    );
    expect(weekday.bookings, isEmpty);
    final reply = await MockChatRepository(
      loadSchedule: controller.answerScheduleQuestion,
    ).replyTo(ChatMessage('Trạng thái đăng ký phòng của mình sao rồi?'));
    expect(reply.type, ChatReplyType.schedule);
    expect(reply.bookings, [completed]);
    expect(reply.text, contains('đã hoàn tất'));
  });

  testWidgets('lời chào, giới thiệu và gợi ý xuất hiện lần lượt', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatWelcome(name: 'An', onSend: (_) {}, isTechnician: false),
        ),
      ),
    );
    final cards = find.byType(ChatEntrance);
    double opacity(int index) => tester
        .widget<Opacity>(
          find
              .descendant(of: cards.at(index), matching: find.byType(Opacity))
              .first,
        )
        .opacity;
    await tester.pump(const Duration(milliseconds: 60));
    expect(opacity(0), greaterThan(0));
    expect(opacity(1), 0);
    await tester.pump(const Duration(milliseconds: 120));
    expect(opacity(1), greaterThan(0));
    expect(opacity(2), 0);
    await tester.pump(const Duration(milliseconds: 105));
    expect(opacity(2), greaterThan(0));
    expect(opacity(3), 0);
    await tester.pump(const Duration(milliseconds: 90));
    expect(opacity(2), greaterThan(opacity(3)));
    expect(opacity(3), greaterThan(0));
  });

  testWidgets('UTH AI giữ và mở lại cuộc trò chuyện từ lịch sử', (
    tester,
  ) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          initialData: testInitialData(UserRole.student),
          name: 'Nguyễn Văn An',
          id: '21110234',
        ),
      ),
    );
    final assistant = find.byTooltip('Mở UTH AI');
    await tester.ensureVisible(assistant);
    await tester.tap(assistant);
    await tester.pumpAndSettle();
    expect(find.text('UTH AI'), findsOneWidget);
    expect(find.text('Xin chào, An'), findsOneWidget);
    expect(find.text('Trợ lý UTH Lab'), findsOneWidget);
    expect(find.text('Gợi ý nhanh'), findsOneWidget);
    expect(find.byTooltip('Nhập bằng giọng nói'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Mai mình có ca nào không?');
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi câu hỏi'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Mai mình có ca nào không?'), findsOneWidget);
    expect(find.byTooltip('Sao chép câu hỏi'), findsNothing);
    await tester.longPress(find.text('Mai mình có ca nào không?'));
    await tester.pumpAndSettle();
    expect(find.text('Sao chép'), findsOneWidget);
    await tester.tap(find.text('Sao chép'));
    await tester.pumpAndSettle();
    expect(copied, 'Mai mình có ca nào không?');
    await tester.tap(find.byTooltip('Thao tác câu trả lời'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hỏi tiếp câu này'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bỏ câu đang trả lời'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
      isTrue,
    );
    await tester.tap(find.byTooltip('Bỏ câu đang trả lời'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bỏ câu đang trả lời'), findsNothing);
    expect(
      find.text('Bạn có thể hỏi về lịch hôm nay, ngày mai hoặc ca tiếp theo.'),
      findsNothing,
    );

    await tester.enterText(find.byType(TextField), 'Hôm nay có ca không?');
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi câu hỏi'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay có ca không?'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(assistant);
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay có ca không?'), findsOneWidget);
    expect(find.text('Mai mình có ca nào không?'), findsOneWidget);

    expect(find.byTooltip('Xem lịch của tôi'), findsNothing);
    final options = find.byTooltip('Tùy chọn hội thoại');
    await tester.tap(options);
    await tester.pumpAndSettle();
    final composerEntrance = find.ancestor(
      of: find.byType(TextField),
      matching: find.byType(ChatEntrance),
    );
    final previousEntrance = tester.element(composerEntrance);
    await tester.tap(find.text('Cuộc trò chuyện mới'));
    await tester.pumpAndSettle();
    expect(tester.element(composerEntrance), isNot(same(previousEntrance)));
    final fade = find
        .descendant(of: composerEntrance, matching: find.byType(Opacity))
        .first;
    expect(tester.widget<Opacity>(fade).opacity, 1);
    expect(find.text('Gợi ý nhanh'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Chiều nay phòng máy nào còn trống?'),
        matching: find.byType(ChatEntrance),
      ),
      findsOneWidget,
    );

    await tester.tap(options);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch sử trò chuyện'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mai mình có ca nào không?'));
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay có ca không?'), findsOneWidget);
    expect(find.text('Mai mình có ca nào không?'), findsOneWidget);
    await tester.tap(find.byTooltip('Thao tác câu trả lời').first);
    await tester.pumpAndSettle();
    final repliesBefore = find.byTooltip('Sao chép câu trả lời');
    expect(repliesBefore, findsOneWidget);
    await tester.longPress(find.text('Hôm nay có ca không?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa tin nhắn'));
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay có ca không?'), findsNothing);
    expect(find.text('Mai mình có ca nào không?'), findsOneWidget);

    await tester.tap(options);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuộc trò chuyện mới'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Lịch của mình hôm nay?');
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi câu hỏi'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    await tester.tap(options);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch sử trò chuyện'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Xóa mục đã chọn'), findsNothing);
    final archived = find.widgetWithText(ListTile, 'Mai mình có ca nào không?');
    await tester.longPress(archived);
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(archived).selected, isTrue);
    await tester.tap(find.byTooltip('Xóa mục đã chọn'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa 1 cuộc trò chuyện?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await tester.pumpAndSettle();
    expect(find.text('Lịch của mình hôm nay?'), findsOneWidget);

    await tester.tap(options);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch sử trò chuyện'));
    await tester.pumpAndSettle();
    expect(archived, findsNothing);
    expect(find.text('Chọn tất cả'), findsNothing);
    await tester.tap(find.byTooltip('Chọn tất cả'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Xóa tất cả'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa toàn bộ lịch sử?'), findsOneWidget);
    await tester.tap(find.text('Giữ lại'));
    await tester.pumpAndSettle();
    expect(find.text('Đang mở'), findsOneWidget);

    await tester.tap(find.byTooltip('Xóa tất cả'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa tất cả'));
    await tester.pumpAndSettle();
    expect(find.text('Gợi ý nhanh'), findsOneWidget);
    await tester.tap(options);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch sử trò chuyện'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa có cuộc trò chuyện nào.'), findsOneWidget);
  });

  testWidgets('UTH AI xác nhận đặt phòng mẫu ngay trong hội thoại', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          initialData: testInitialData(UserRole.student),
          name: 'Nguyễn Văn An',
          id: '21110234',
        ),
      ),
    );
    await tester.tap(find.byTooltip('Mở UTH AI'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.binding.hasScheduledFrame, isTrue);
    final findRooms = find.text('Chiều nay phòng máy nào còn trống?');
    await tester.tap(findRooms);
    await tester.pump();
    expect(find.text('Đang soạn câu trả lời…'), findsOneWidget);
    expect(find.text('Gợi ý nhanh'), findsNothing);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Phòng A2.03'), findsOneWidget);

    expect(find.text('24/40 máy trống'), findsOneWidget);
    final book = find.text('Đặt ngay').first;
    await tester.ensureVisible(book);
    await tester.tap(book);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận đặt phòng'), findsOneWidget);
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Đã đặt mẫu'), findsOneWidget);
  });

  testWidgets('lưu xác nhận lưu ý Lịch riêng cho từng tài khoản', (
    tester,
  ) async {
    final bookings = BookingController(
      initialCatalog: testCatalog,
      initialCourses: sampleTeachingCourses,
      today: DateTime(2026, 11, 17),
      role: UserRole.student,
      initialBookings: [],
    );
    addTearDown(bookings.close);

    Future<void> openSchedule(String account) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScheduleView(bookings: bookings, noticeAccountId: account),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final understood = find.text('Đã hiểu');
    await openSchedule('student-one');
    expect(understood, findsOneWidget);
    await tester.tap(understood);
    await tester.pumpAndSettle();
    await openSchedule('student-one');
    expect(understood, findsNothing);
    await openSchedule('student-two');
    expect(understood, findsOneWidget);
  });

  testWidgets('chấm cam chỉ hiện cho lịch đã duyệt chưa qua ngày', (
    tester,
  ) async {
    final today = DateTime(2026, 11, 17);
    const orange = Color(0xFFE68726);
    final asset = sampleBookingRooms.first;
    Booking entry(int day, BookingStatus status) => (
      slot: (date: DateTime(2026, 11, day), asset: asset.bookingKey, index: 0),
      asset: asset,
      section: null,
      studentCount: 10,
      status: status,
    );
    final approved = entry(20, BookingStatus.approved);
    final controller = BookingController(
      initialCatalog: testCatalog,
      initialCourses: sampleTeachingCourses,
      today: today,
      role: UserRole.student,
      initialBookings: [
        entry(16, BookingStatus.approved),
        entry(17, BookingStatus.rejected),
        entry(18, BookingStatus.pending),
        entry(19, BookingStatus.cancelled),
        approved,
      ],
    );
    addTearDown(controller.close);

    Future<void> showCalendar(DateTime currentDay) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                BookingCalendar(
                  date: today,
                  today: currentDay,
                  hasApprovedSchedule: controller.hasApprovedSchedule,
                  onDateChanged: (_) {},
                ),
                BookingHistoryCard(booking: approved),
              ],
            ),
          ),
        ),
      );
    }

    Finder dots(Color color) => find.byWidgetPredicate(
      (widget) => widget is CircleAvatar && widget.backgroundColor == color,
    );

    await showCalendar(today);
    expect(dots(orange), findsOneWidget);
    expect(dots(AppColors.primary), findsOneWidget);
    expect(find.text('20/11/2026'), findsOneWidget);
    await showCalendar(DateTime(2026, 11, 20));
    expect(dots(orange), findsNothing);
    expect(dots(AppColors.primary), findsOneWidget);
    await showCalendar(DateTime(2026, 11, 21));
    expect(dots(orange), findsNothing);
    expect(dots(AppColors.primary), findsOneWidget);
  });

  test('sinh viên chỉ giữ một phòng trong cùng ca và ngày', () {
    final today = DateTime(2026, 11, 17);
    final day = DateTime(2026, 11, 18);
    final tomorrow = DateTime(2026, 11, 19);
    final bookings = BookingController(
      initialCatalog: testCatalog,
      initialCourses: sampleTeachingCourses,
      today: today,
      role: UserRole.student,
      initialBookings: [],
    );
    final first = sampleBookingRooms.first;
    final second = sampleBookingRooms[1];
    final equipment = sampleBookingEquipment.first;
    final firstSlot = (date: day, asset: first.name, index: 2);
    final secondSlot = (date: day, asset: second.name, index: 2);

    expect(bookings.register(firstSlot, first, null, studentCount: 10), isTrue);
    expect(bookings.hasStudentRoomBooking(day, 2), isTrue);
    expect(
      bookings.register(secondSlot, second, null, studentCount: 10),
      isFalse,
    );
    expect(bookings.hasStudentRoomBooking(tomorrow, 2), isFalse);
    expect(bookings.hasStudentRoomBooking(day, 3), isFalse);
    expect(
      bookings.register(
        (date: day, asset: equipment.name, index: 2),
        equipment,
        null,
      ),
      isTrue,
    );
    expect(bookings.cancel(0), isTrue);
    expect(
      bookings.register(secondSlot, second, null, studentCount: 10),
      isTrue,
    );
    expect(bookings.indicesFor(day, cancelledLast: true), [2, 1, 0]);
    expect(bookings.cancel(2), isTrue);
    expect(bookings.indicesFor(day, cancelledLast: true), [1, 2, 0]);
  });

  testWidgets('giảng viên gắn lớp học phần vào ca và xem lại chi tiết', (
    tester,
  ) async {
    await useMobileScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: MainShell(
          initialData: testInitialData(UserRole.teacher),
          name: 'Trần Minh Khoa',
          id: 'GV00871',
          role: UserRole.teacher,
        ),
      ),
    );
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();
    expect(find.text('Phòng thư viện'), findsNothing);
    await tester.tap(find.text('Ca 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phòng B1-201'));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    await tester.tap(
      find.descendant(of: sheet, matching: find.byIcon(Icons.arrow_drop_down)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('CN2302E · Lập trình Web').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đặt phòng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    expect(find.text('Phòng B1-201'), findsOneWidget);
    expect(find.text('Mã học phần'), findsWidgets);
    expect(find.text('Lập trình Web'), findsOneWidget);
    expect(find.text('13:00 – 15:00'), findsWidgets);
    expect(find.text('Chờ duyệt'), findsOneWidget);

    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ổ điện'));
    await tester.pumpAndSettle();
    final equipmentSurface = find.descendant(
      of: sheet,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Material &&
            widget.borderRadius ==
                const BorderRadius.vertical(top: Radius.circular(28)),
      ),
    );
    expect(equipmentSurface, findsOneWidget);
    final screen = tester.getRect(find.byType(Scaffold).first);
    expect(
      tester.getBottomRight(equipmentSurface).dy,
      closeTo(screen.bottom, 1),
    );
    expect(tester.getSize(equipmentSurface).width, closeTo(screen.width, 1));
    expect(
      find.descendant(of: sheet, matching: find.text('Lớp học phần')),
      findsNothing,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt thiết bị'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    expect(find.text('Ổ điện'), findsOneWidget);
  });

  testWidgets('chọn phòng và xem ca vừa đăng ký trong lịch của tôi', (
    tester,
  ) async {
    await useMobileScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: MainShell(
          initialData: testInitialData(UserRole.student),
          name: 'Nguyễn Văn An',
          id: '21110234',
        ),
      ),
    );

    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();
    expect(find.text('Phòng B2-304'), findsOneWidget);
    expect(find.text('Phòng B2-305'), findsOneWidget);
    expect(find.text('Phòng B1-201'), findsOneWidget);
    expect(find.text('Phòng thư viện'), findsOneWidget);

    await tester.tap(find.text('Ca 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phòng B1-201'));
    await tester.pumpAndSettle();
    final studentCount = find.byType(TextFormField);
    expect(find.text('ĐẶT PHÒNG MÁY'), findsOneWidget);
    expect(find.text('Tòa B1 · Tầng 2'), findsOneWidget);
    expect(find.text('50 máy'), findsNothing);
    expect(find.text('SỐ SINH VIÊN'), findsOneWidget);
    expect(find.text('10–50'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton && widget.tooltip == 'Giảm số người',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(studentCount);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(studentCount).controller!.selection,
      const TextSelection(baseOffset: 0, extentOffset: 2),
    );
    await tester.enterText(studentCount, '15');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tăng số người'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(studentCount).controller!.text, '16');
    await tester.tap(find.byTooltip('Giảm số người'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(studentCount).controller!.text, '15');
    await tester.enterText(studentCount, '50');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton && widget.tooltip == 'Tăng số người',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(studentCount, '51');
    await tester.pumpAndSettle();
    expect(find.text('Vượt sức chứa của phòng'), findsOneWidget);
    await tester.enterText(studentCount, '9');
    await tester.tap(find.text('Đặt phòng'));
    await tester.pumpAndSettle();
    expect(find.text('Cần ít nhất 10 sinh viên'), findsOneWidget);
    await tester.enterText(studentCount, '10');
    await tester.tap(find.text('Đặt phòng'));
    await tester.pumpAndSettle();
    expect(find.text('MÃ MỜI NHÓM'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(
      tester.getSize(find.byType(QrImageView)).width,
      greaterThanOrEqualTo(240),
    );
    expect(find.textContaining(RegExp(r'^[A-Z0-9]{6}$')), findsOneWidget);
    expect(find.textContaining('uthlab://'), findsNothing);
    expect(find.text('Đã vào: 1 / 10 sinh viên'), findsOneWidget);
    Navigator.of(tester.element(find.text('MÃ MỜI NHÓM'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Đang gom nhóm'));
    await tester.pumpAndSettle();
    for (var index = 0; index < 9; index++) {
      await tester.ensureVisible(find.text('Mô phỏng thêm thành viên'));
      await tester.tap(find.text('Mô phỏng thêm thành viên'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Đã đủ thành viên'), findsOneWidget);
    await tester.tap(find.text('Xem trong Của tôi'));
    await tester.pumpAndSettle();

    expect(find.text('Phòng B1-201'), findsOneWidget);
    expect(find.text('Số sinh viên'), findsOneWidget);
    expect(find.text('13:00 – 15:00'), findsWidgets);
    expect(find.text('Chờ duyệt'), findsOneWidget);
    final borrow = find.text('Mượn thêm thiết bị cho Ca 3');
    await tester.ensureVisible(borrow);
    await tester.tap(borrow);
    await tester.pumpAndSettle();
    expect(find.textContaining('Mượn kèm cho: Phòng B1-201'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) => widget is IconButton && widget.tooltip == 'Tuần sau',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.ensureVisible(find.text('Bàn phím A4Tech KR-83'));
    await tester.tap(find.text('Bàn phím A4Tech KR-83'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đặt thiết bị'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Của tôi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Thiết bị kèm theo'));
    expect(find.text('Bàn phím A4Tech KR-83'), findsOneWidget);
    final cancelDevice = find.text('Hủy thiết bị');
    await Scrollable.ensureVisible(tester.element(cancelDevice), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(cancelDevice);
    await tester.pumpAndSettle();
    final inlineConfirm = find.text('Xác nhận hủy');
    await Scrollable.ensureVisible(
      tester.element(inlineConfirm),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(inlineConfirm);
    await tester.pumpAndSettle();
    expect(find.text('Mượn lại'), findsOneWidget);
    await Scrollable.ensureVisible(
      tester.element(find.text('Hủy lịch')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Xác nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Đã hủy'), findsNWidgets(2));
    expect(find.text('Hủy lịch'), findsNothing);

    final equipmentTab = find.text('Thiết bị').first;
    await Scrollable.ensureVisible(tester.element(equipmentTab), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(equipmentTab);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ca 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ổ điện'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đặt thiết bị'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    expect(find.text('Ổ điện'), findsOneWidget);
    expect(find.text('Phòng B1-201'), findsOneWidget);

    await tester.tap(find.byTooltip('Tuần sau'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lịch đăng ký trong ngày này'), findsOneWidget);
    expect(find.textContaining('để tạo nhóm, hoặc nhấn'), findsOneWidget);
    await tester.tap(find.text('Tất cả ngày'));
    await tester.pumpAndSettle();
    expect(find.text('Ổ điện'), findsOneWidget);

    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    final history = find.text('Lịch sử');
    await tester.ensureVisible(history);
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.text('Lịch sử đăng ký'), findsOneWidget);
    expect(find.text('Phòng B1-201'), findsOneWidget);
    expect(find.text('Đã hủy'), findsOneWidget);
    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    expect(find.text('Ổ điện'), findsOneWidget);
    expect(find.text('Phòng B1-201'), findsNothing);
  });
  testWidgets('mã nhóm nhập tay và QR check-in demo chỉ hiện phiếu duyệt', (
    tester,
  ) async {
    await useMobileScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: MainShell(
          initialData: testInitialData(UserRole.student),
          name: 'Sinh viên demo',
          id: '21110234',
        ),
      ),
    );
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    final filter = tester.getCenter(find.text('Tất cả ngày'));
    final join = tester.getCenter(find.text('Nhập mã QR'));
    expect(join.dy, closeTo(filter.dy, 2));
    expect(join.dx, greaterThan(filter.dx));
    await tester.tap(find.text('Nhập mã QR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mô phỏng tham gia nhóm'));
    await tester.pumpAndSettle();
    expect(find.text('Nhập mã mời 6 ký tự.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'AB7K92');
    await tester.tap(find.text('Mô phỏng tham gia nhóm'));
    await tester.pumpAndSettle();
    expect(find.text('Đã tham gia nhóm (mô phỏng)'), findsOneWidget);
    expect(find.textContaining('Mượn thêm thiết bị'), findsNothing);
    await tester.tap(find.text('Xem trong Của tôi'));
    await tester.pumpAndSettle();
    expect(find.text('Mã check-in phòng'), findsNothing);
    await tester.tap(find.text('Tất cả ngày'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Mã check-in phòng'));
    expect(find.text('Mã check-in phòng'), findsOneWidget);
    await tester.tap(find.text('Mã check-in phòng'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('uthlab://'), findsNothing);
    expect(find.text('CHK842'), findsOneWidget);
  });
}
