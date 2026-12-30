import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/router/app_route.dart';
import 'package:uth_room_booking/core/router/app_router.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/presentation/chat_screen.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/auth/presentation/login_page.dart';
import 'package:uth_room_booking/features/auth/widgets/academic_login_form.dart';
import 'package:uth_room_booking/features/auth/widgets/technician_login_sheet.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/presentation/schedule_view.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_confirmation_sheet.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_history_card.dart';
import 'package:uth_room_booking/features/incident_report/presentation/incident_report_view.dart';
import 'package:uth_room_booking/features/profile/presentation/profile_view.dart';
import 'package:uth_room_booking/features/technician/presentation/technician_work_view.dart';
import 'package:uth_room_booking/shared/layouts/bottom_navigation_bar.dart';
import 'package:uth_room_booking/shared/layouts/main_shell.dart';
import 'package:uth_room_booking/theme/app_theme.dart';

typedef _Account = ({UserRole role, String login, String password});

const _demoPassword = 'uth-lab-test';
const _supaUrl = String.fromEnvironment('TEST_SUPABASE_URL');
const _supaKey = String.fromEnvironment('TEST_SUPABASE_PUBLISHABLE_KEY');
const _adminEmail = String.fromEnvironment('TEST_ADMIN_EMAIL');
const _adminPassword = String.fromEnvironment('TEST_ADMIN_PASSWORD');
const _allowTestWrites = bool.fromEnvironment('TEST_ALLOW_WRITES');

class _ModelOutageClient extends http.BaseClient {
  final _delegate = http.Client();
  int failedCalls = 0;
  bool modelsDown = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.endsWith('/functions/v1/classify-uth-chat')) {
      if (!modelsDown) {
        return http.StreamedResponse(
          Stream.value('{"intent":"university_overview"}'.codeUnits),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      failedCalls++;
      return http.StreamedResponse(
        Stream.value(
          '{"error":"gemini_unavailable","retryAfterSeconds":8}'.codeUnits,
        ),
        503,
        request: request,
        headers: {'content-type': 'application/json', 'retry-after': '8'},
      );
    }
    return _delegate.send(request);
  }

  @override
  void close() => _delegate.close();
}

const _liveAccounts = <_Account>[
  (
    role: UserRole.student,
    login: String.fromEnvironment('TEST_STUDENT_LOGIN'),
    password: String.fromEnvironment('TEST_STUDENT_PASSWORD'),
  ),
  (
    role: UserRole.teacher,
    login: String.fromEnvironment('TEST_TEACHER_LOGIN'),
    password: String.fromEnvironment('TEST_TEACHER_PASSWORD'),
  ),
  (
    role: UserRole.technician,
    login: String.fromEnvironment('TEST_TECHNICIAN_LOGIN'),
    password: String.fromEnvironment('TEST_TECHNICIAN_PASSWORD'),
  ),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android: mở đúng màn hình và đổi tài khoản theo ba vai trò', (
    tester,
  ) async {
    const accounts = <_Account>[
      (role: UserRole.student, login: 'SV-TEST-01', password: _demoPassword),
      (role: UserRole.teacher, login: 'GV-TEST-01', password: _demoPassword),
      (role: UserRole.technician, login: 'KT-TEST-01', password: _demoPassword),
    ];
    final login = LoginPage.withTestAuthentication(
      authenticate: (identifier, password, role) async {
        final fixture = accounts.singleWhere((account) => account.role == role);
        if (fixture.login != identifier || fixture.password != password) {
          throw const AuthException('Sai thông tin kiểm thử.');
        }
        return (
          name: 'Tài khoản kiểm thử',
          id: fixture.login,
          role: role,
          faculty: null,
        );
      },
    );
    try {
      await _exerciseRoles(tester, login, accounts);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'Supabase thử nghiệm: tra cứu theo ba vai trò khi toàn bộ model AI lỗi',
    (tester) async {
      final transport = _ModelOutageClient();
      final client = SupabaseClient(_supaUrl, _supaKey, httpClient: transport);
      try {
        await _exerciseRoles(
          tester,
          LoginPage(supabase: client),
          _liveAccounts,
          client: client,
          outage: transport,
        );
        expect(client.auth.currentSession, isNull);
        expect(
          transport.failedCalls,
          greaterThanOrEqualTo(_liveAccounts.length),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await client.dispose();
        transport.close();
      }
    },
    skip:
        _supaUrl.isEmpty ||
        _supaKey.isEmpty ||
        _liveAccounts.any((a) => a.login.isEmpty || a.password.isEmpty),
  );

  final aiStudent = _liveAccounts.first;
  testWidgets(
    'UTH AI live: dữ kiện, nguồn và ngữ cảnh qua nhiều câu hỏi',
    (tester) async {
      final client = SupabaseClient(_supaUrl, _supaKey);
      try {
        await _mountLogin(tester, LoginPage(supabase: client), client);
        await _signIn(tester, aiStudent);
        await _tap(tester, find.byTooltip('Mở UTH AI'));
        final chat = find.byType(ChatScreen);
        final controller = tester.widget<ChatScreen>(chat).controller;
        final input = find.descendant(
          of: chat,
          matching: find.byType(TextField),
        );
        final send = find.byTooltip('Gửi câu hỏi');
        final stop = find.byTooltip('Dừng trả lời');
        Future<void> sendQuestion(String text) async {
          await tester.enterText(input, text);
          await tester.pump();
          await tester.tap(send);
          await tester.pump();
        }

        // The local contact fallback has no Văn thư number.
        const publicQuestion = 'Số điện thoại Văn thư của UTH là bao nhiêu?';
        await sendQuestion(publicQuestion);
        expect(stop, findsOneWidget);
        final pending = controller.messages.single;
        await tester.tap(stop);
        await tester.pump();
        expect(pending.isCancelled, isTrue);
        expect(controller.messages, isEmpty);

        // Four completed lookups plus the cancelled request fit the quota.
        const contacts = 'https://erp.ut.edu.vn/contactus';
        const campuses =
            'https://tuyensinh.ut.edu.vn/wp-content/uploads/2024/07/'
            'THONG-TIN-TUYEN-SINH_UTH.pdf';
        const auditorium =
            'https://tuyensinh.ut.edu.vn/'
            'uth-dat-ten-giang-duong-vinh-danh-pgs-ts-dong-van-huong/';
        const admissions =
            'https://tuyensinh.ut.edu.vn/'
            'thong-bao-diem-chuan-trung-tuyen-dai-hoc-chinh-quy-tai-uth-nam-2026/';
        final publicCases = [
          (publicQuestion, r'\b028[\s.-]*3899[\s.-]*1373\b', contacts),
          ('Cho mình địa chỉ cơ sở 3 của UTH', r'\b70\b.{0,30}Tô Ký', campuses),
          (
            'Giảng đường ở đó được đặt theo tên ai?',
            r'Đồng Văn Hướng',
            auditorium,
          ),
          (
            'Ma xet tuyen CNTT hoc hoan toan bang tieng Anh cua UTH nam 2026?',
            r'\bUTHUIT05E\b',
            admissions,
          ),
        ];
        final failures = <String>[];
        Future<ChatReply?> ask(String question) async {
          final previousCount = controller.messages.length;
          await sendQuestion(question);
          await _waitFor(tester, send);
          if (controller.messages.length != previousCount + 1) return null;
          return controller.messages.last.reply;
        }

        for (final (question, answer, source) in publicCases) {
          final reply = await ask(question);
          if (reply?.type != ChatReplyType.text ||
              !RegExp(answer, caseSensitive: false).hasMatch(reply!.text) ||
              !reply.sources.any((item) => item.url == Uri.parse(source))) {
            failures.add(
              '“$question” — cần khớp $answer và dẫn $source. '
              'Nhận ${reply?.type}: ${reply?.text}. '
              'Nguồn: ${reply?.sources.map((item) => item.url).join(', ')}',
            );
          }
        }

        final now = BookingStore.campusNow;
        final date = DateTime(now.year, now.month, now.day + 4);
        final day = '${date.day}/${date.month}/${date.year}';
        final schedule = await ask('Lịch của mình ngày $day có gì?');
        final indexes = schedule?.bookings.map((row) => row.slot.index).toSet();
        if (schedule?.type != ChatReplyType.schedule ||
            schedule?.scheduleDay != date ||
            indexes == null ||
            !indexes.containsAll({1, 2}) ||
            !schedule!.bookings.every((booking) => booking.slot.date == date)) {
          failures.add(
            'Lịch ngày $day cần có cả ca 2 và ca 3. '
            'Nhận ${schedule?.text} · các ca ${indexes?.map((index) => index + 1).join(', ')}',
          );
        }
        final shift = await ask('Còn ca 2?');
        if (shift?.type != ChatReplyType.schedule ||
            shift?.scheduleDay != date ||
            !shift!.text.contains('ca 2') ||
            shift.bookings.isEmpty ||
            !shift.bookings.every(
              (booking) => booking.slot.date == date && booking.slot.index == 1,
            )) {
          failures.add('Hỏi tiếp ca 2 ngày $day — nhận ${shift?.text}');
        }
        expect(failures, isEmpty, reason: failures.join('\n'));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await client.dispose();
      }
    },
    skip:
        _supaUrl.isEmpty ||
        _supaKey.isEmpty ||
        aiStudent.login.isEmpty ||
        aiStudent.password.isEmpty,
  );

  for (final (decision, fixtureId) in [
    ('approved', const String.fromEnvironment('TEST_APPROVE_BOOKING_ID')),
    ('rejected', const String.fromEnvironment('TEST_REJECT_BOOKING_ID')),
  ]) {
    final student = _liveAccounts.first;
    testWidgets(
      'Supabase: Lịch tự cập nhật khi admin chuyển đơn sang $decision',
      (tester) async {
        expect(
          Uri.parse(_supaUrl).host,
          isNot('oveodjqeffgrfynfudog.supabase.co'),
          reason: 'Ca duyệt/từ chối chỉ ghi vào Supabase thử nghiệm.',
        );
        final client = SupabaseClient(_supaUrl, _supaKey);
        final admin = SupabaseClient(_supaUrl, _supaKey);
        try {
          await _mountLogin(tester, LoginPage(supabase: client), client);
          await _signIn(tester, student);
          final booking = await BookingStore(client).bookingById(fixtureId);
          expect(
            booking,
            isNotNull,
            reason: 'Đơn phải thuộc sinh viên thử nghiệm.',
          );
          expect(booking!.status, BookingStatus.pending);
          await _tap(tester, _tab('Lịch'));
          await _waitFor(tester, find.byType(ScheduleView));
          await _dismissBookingHint(tester);
          await _tap(tester, find.text('Của tôi'));
          await _tap(tester, find.text('Tất cả ngày'));

          Finder cardWith(BookingStatus status) => find.byWidgetPredicate(
            (widget) =>
                widget is BookingHistoryCard &&
                widget.booking.slot == booking.slot &&
                widget.booking.status == status,
          );
          await _waitFor(tester, cardWith(BookingStatus.pending));
          final login = await admin.functions.invoke(
            'sign-in-by-code',
            body: {
              'email': _adminEmail,
              'password': _adminPassword,
              'role': 'admin',
            },
          );
          if (login.data case {
            'session': {
              'refresh_token': final String refreshToken,
              'access_token': final String accessToken,
            },
          }) {
            final auth = await admin.auth.setSession(
              refreshToken,
              accessToken: accessToken,
            );
            final claimed = await admin.rpc<String>(
              'admin_web_session',
              params: {'action': 'claim', 'browser_id': auth.user!.id},
            );
            expect(
              claimed,
              'active',
              reason: 'Phiên quản trị thử nghiệm chưa được cấp quyền.',
            );
          } else {
            fail(
              'Đăng nhập quản trị trên Edge Function không trả về phiên thử nghiệm.',
            );
          }
          await admin.rpc<void>(
            'uth_admin_decide_booking',
            params: {'booking_id': fixtureId, 'decision': decision},
          );
          await _waitFor(
            tester,
            cardWith(BookingStatus.values.byName(decision)),
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await client.dispose();
          if (admin.auth.currentSession != null) {
            await admin.auth.signOut(scope: SignOutScope.local);
          }
          await admin.dispose();
        }
      },
      skip:
          !_allowTestWrites ||
          [
            _supaUrl,
            _supaKey,
            _adminEmail,
            _adminPassword,
            fixtureId,
            student.login,
            student.password,
          ].any((value) => value.isEmpty),
    );
  }
}

Future<void> _exerciseRoles(
  WidgetTester tester,
  LoginPage login,
  List<_Account> accounts, {
  SupabaseClient? client,
  _ModelOutageClient? outage,
}) async {
  await _mountLogin(tester, login, client);

  for (final account in accounts) {
    await _signIn(tester, account);
    final shell = tester.widget<MainShell>(find.byType(MainShell));
    expect(shell.role, account.role);

    if (client != null) {
      await _tap(tester, find.byTooltip('Mở UTH AI'));
      final chat = find.byType(ChatScreen);
      final controller = tester.widget<ChatScreen>(chat).controller;
      Future<ChatReply> ask(String question) async {
        await tester.enterText(
          find.descendant(of: chat, matching: find.byType(TextField)),
          question,
        );
        await _tap(tester, find.byTooltip('Gửi câu hỏi'));
        await _waitFor(tester, find.byTooltip('Gửi câu hỏi'));
        return controller.messages.last.reply!;
      }

      outage?.modelsDown = false;
      await ask('Hãy giới thiệu về trường UTH');
      outage?.modelsDown = true;
      await ask('Trường UTH được thành lập năm nào?');
      final contact = await ask('Liên hệ tuyển sinh UTH');
      expect(contact.sources.single.url.host, 'erp.ut.edu.vn');

      if (account.role == UserRole.student) {
        final clarification = await ask(
          'Ngày mai nhóm mình có 15 người, còn phòng máy nào trống?',
        );
        expect(clarification.text, contains('ca 3'));
        final result = await ask('Còn ca 3?');
        final now = BookingStore.campusNow;
        final day = DateTime(now.year, now.month, now.day + 1);
        expect(result.roomSearch?.date, day);
        expect(result.roomSearch?.people, 15);
        expect(result.roomSearch?.shift, RoomSearchShift.ca3);
        final busy = await shell.bookingStore!.busySlots(day);
        expect(
          result.availableAssets,
          isNotEmpty,
          reason:
              'Chuẩn bị một phòng máy trống ca 3 ngày mai cho nhóm 15 người.',
        );
        final selected = result.availableAssets.first;
        expect(busy, isNot(contains(selected.slot)));
        expect(selected.asset.capacity, greaterThanOrEqualTo(15));
        await _tap(tester, find.text('Mở ca trong Lịch').first);
        await _dismissBookingHint(tester);
        final confirmation = find.byType(BookingConfirmationSheet);
        await _waitFor(tester, confirmation);
        final view = tester.widget<BookingConfirmationSheet>(confirmation);
        expect(view.asset.bookingKey, selected.asset.bookingKey);
        expect(view.initialStudentCount, 15);
        expect(view.slot, (
          date: day,
          asset: selected.asset.bookingKey,
          index: 2,
        ));
        Navigator.of(tester.element(confirmation)).pop();
        await tester.pumpAndSettle();
      } else {
        await _tap(tester, find.byTooltip('Back'));
      }
    }

    if (client == null && account.role == UserRole.student) {
      await _tap(tester, find.byTooltip('Mở UTH AI'));
      final chat = find.byType(ChatScreen);
      await _waitFor(tester, chat);
      final controller = tester.widget<ChatScreen>(chat).controller;
      final date = DateTime.now().add(const Duration(days: 4));
      final day = '${date.day}/${date.month}/${date.year}';
      await tester.enterText(
        find.descendant(of: chat, matching: find.byType(TextField)),
        'Lịch của mình ngày $day có gì?',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi câu hỏi'));
      await tester.pump();
      await _waitFor(tester, find.byTooltip('Gửi câu hỏi'));
      final schedule = controller.messages.last.reply;
      expect(schedule?.type, ChatReplyType.schedule);
      expect(schedule?.text, contains(day));
      await _tap(tester, find.byTooltip('Back'));
    }

    if (account.role == UserRole.technician) {
      expect(_tab('Lịch'), findsNothing);
      expect(_tab('Báo cáo'), findsNothing);
      await _tap(tester, _tab('Công việc'));
      expect(find.byType(TechnicianWorkView), findsOneWidget);
    } else {
      expect(_tab('Công việc'), findsNothing);
      await _tap(tester, _tab('Lịch'));
      await _waitFor(tester, find.byType(ScheduleView));
      await _dismissBookingHint(tester);
      await _tap(tester, _tab('Báo cáo'));
      await _waitFor(tester, find.byType(IncidentReportView));
    }

    await _tap(tester, _tab('Cá nhân'));
    final logout = find.widgetWithText(OutlinedButton, 'Đăng xuất');
    await tester.scrollUntilVisible(
      logout,
      200,
      scrollable: find.descendant(
        of: find.byType(ProfileView),
        matching: find.byType(Scrollable),
      ),
    );
    await _tap(tester, logout);
    await _tap(tester, find.widgetWithText(TextButton, 'Đăng xuất'));
    await _waitFor(tester, find.byType(LoginPage));
    expect(find.byType(MainShell), findsNothing);
  }
}

Future<void> _mountLogin(
  WidgetTester tester,
  LoginPage login,
  SupabaseClient? client,
) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    home: login,
    onGenerateRoute: (settings) => settings.name == AppRoute.login
        ? MaterialPageRoute<void>(settings: settings, builder: (_) => login)
        : AppRouter.onGenerateRoute(settings, supabase: client),
  ),
);

Future<void> _dismissBookingHint(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  final acknowledged = find.text('Đã hiểu');
  if (acknowledged.evaluate().isNotEmpty) await _tap(tester, acknowledged);
}

Finder _tab(String label) => find.descendant(
  of: find.byType(AppBottomNavigationBar),
  matching: find.text(label),
);

Future<void> _signIn(WidgetTester tester, _Account account) async {
  if (account.role == UserRole.teacher) {
    await _tap(tester, find.text('Giảng viên'));
  } else if (account.role == UserRole.technician) {
    await _tap(tester, find.text('Cổng dành cho kỹ thuật viên'));
    await _waitFor(tester, find.byType(TechnicianLoginSheet));
  }
  final form = find.byType(
    account.role == UserRole.technician
        ? TechnicianLoginSheet
        : AcademicLoginForm,
  );
  final fields = find.descendant(
    of: form,
    matching: find.byType(TextFormField),
  );
  await tester.enterText(fields.at(0), account.login);
  await tester.enterText(fields.at(1), account.password);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 350));
  await _tap(
    tester,
    find.descendant(of: form, matching: find.text('Đăng nhập')),
  );
  await _waitFor(tester, find.byType(MainShell));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 450));
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  expect(finder, findsOneWidget);
  await tester.pump(const Duration(milliseconds: 350));
}
