import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/network/paged_rows.dart';
import 'package:uth_room_booking/features/ai_chat/data/booking_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_help_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/availability_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/group_invite_cubit.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/presentation/schedule_view.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_action_dialogs.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_confirmation_sheet.dart';
import 'package:uth_room_booking/features/booking/widgets/group_invitation_panel.dart';
import 'package:uth_room_booking/features/booking/widgets/group_join_sheet.dart';

import 'fixtures/sample_booking_data.dart' show sampleGroupPreview;

const _asset = (
  id: 'room-id',
  name: 'Phòng máy H003',
  detail: 'Tòa H',
  capacity: 32,
  slots: [SlotStatus.free, SlotStatus.free, SlotStatus.free, SlotStatus.free],
);

class _Backend {
  int minimum = 4;
  bool simulateMembership = false;
  final calls = <http.Request>[];
  final rows = <Map<String, dynamic>>[];
  final tomorrow = DateTime.now().add(const Duration(days: 1));

  String get start =>
      '${tomorrow.toIso8601String().split('T').first}T13:00:00+07:00';

  Map<String, dynamic> room({
    String owner = 'student',
    String status = 'collecting_members',
    int joined = 1,
  }) => {
    'id': 'group-id',
    'user_id': owner,
    'room_id': 'room-id',
    'equipment_id': null,
    'start_time': start,
    'status': status,
    'student_count': 4,
    'invite_code': 'AB7K92',
    'joined_count': joined,
    'expires_at': DateTime.now()
        .toUtc()
        .add(const Duration(minutes: 15))
        .toIso8601String(),
    'checkin_token': status == 'approved' ? 'token-id' : null,
    'checkin_short_code': status == 'approved' ? 'CHK842' : null,
    'rooms': {'name': 'Phòng máy H003', 'location': 'Tòa H', 'capacity': 32},
    'equipment': null,
    'teaching_sections': null,
  };

  Map<String, dynamic> join(http.Request request) {
    if (!simulateMembership) {
      return room(owner: 'leader', status: 'pending', joined: 4);
    }
    final current = rows.single;
    expect(jsonDecode(request.body)['p_invite_code'], current['invite_code']);
    final joined = (current['joined_count'] as int) + 1;
    current['joined_count'] = joined;
    if (joined == current['student_count']) current['status'] = 'pending';
    return current;
  }

  Future<http.Response> response(http.Request request) async {
    calls.add(request);
    final path = request.url.path;
    final body = switch (path) {
      '/rest/v1/booking_settings' => {
        'minimum_students': minimum,
        'equipment_policy': 'pending_or_approved',
      },
      '/rest/v1/rooms' => {'capacity': 32, 'ready_pcs': 12},
      '/rest/v1/bookings' => rows,
      '/rest/v1/rpc/mobile_busy_booking_slots' => <dynamic>[],
      '/rest/v1/rpc/create_student_group_booking' => room(),
      '/rest/v1/rpc/preview_student_group_booking' => {
        'expires_at': '2027-01-01T00:00:00Z',
        'server_now': '2026-12-31T23:50:00Z',
        'room_name': 'Phòng máy H507',
        'location': 'Tòa H, Tầng 5',
        'joined_count': 12,
        'student_count': 20,
        'leader_name': 'Nguyễn An',
        'start_time': '2027-01-01T00:00:00Z',
      },
      '/rest/v1/rpc/join_student_group_booking' => join(request),
      '/rest/v1/rpc/cancel_student_group_booking' => room(status: 'cancelled'),
      '/rest/v1/rpc/create_linked_equipment_booking' ||
      '/rest/v1/rpc/cancel_linked_equipment_booking' => {
        'id': 'equipment-booking',
      },
      _ => throw StateError('Unexpected endpoint $path'),
    };
    if (simulateMembership && path.endsWith('/create_student_group_booking')) {
      rows.add(body as Map<String, dynamic>);
    }
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }
}

Future<SupabaseClient> _client(_Backend backend, String user) async {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient(backend.response),
  );
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': 'test-access-token',
      'refresh_token': 'test-refresh-token',
      'token_type': 'bearer',
      'user': {
        'id': user,
        'aud': 'authenticated',
        'created_at': '',
        'app_metadata': {},
      },
    }),
  );
  return client;
}

class _WidgetGroupStore extends BookingStore {
  _WidgetGroupStore(this.client) : super(client, studentGroups: true);
  final SupabaseClient client;
  StudentGroup? group;
  String? joinedCode;
  bool failCreate = false;
  bool failHistory = false;
  Completer<GroupBookingSettings>? pendingSettings;
  final extraEntries = <({String id, Booking booking})>[];
  final extraDetails = <String, BookingDetails>{};

  @override
  bool hasStarted(DateTime day, int index) => false;

  @override
  Future<Set<BookingSlot>> busySlots(DateTime day) async => {};

  @override
  Future<GroupBookingSettings> groupSettings() async => pendingSettings == null
      ? (minimumStudents: 4, approvedOnly: false)
      : await pendingSettings!.future;

  @override
  Future<StudentGroup> createStudentGroup(
    BookingSlot slot,
    BookingAsset asset,
    int count,
  ) async {
    if (failCreate) {
      throw const PostgrestException(
        message: 'student_room_slot_conflict',
        code: '23P01',
      );
    }
    return group = (
      id: 'group-id',
      booking: (
        slot: slot,
        asset: asset,
        section: null,
        studentCount: count,
        status: BookingStatus.collectingMembers,
      ),
      details: (
        isLeader: true,
        inviteCode: 'AB7K92',
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
        joinedCount: 1,
        checkinToken: null,
        checkinShortCode: null,
        linkedRoomId: null,
      ),
    );
  }

  void fillGroup() {
    final old = group!;
    group = (
      id: old.id,
      booking: (
        slot: old.booking.slot,
        asset: old.booking.asset,
        section: null,
        studentCount: old.booking.studentCount,
        status: BookingStatus.pending,
      ),
      details: (
        isLeader: true,
        inviteCode: old.details.inviteCode,
        expiresAt: old.details.expiresAt,
        joinedCount: 4,
        checkinToken: null,
        checkinShortCode: null,
        linkedRoomId: null,
      ),
    );
  }

  @override
  Future<BookingHistorySnapshot> historySnapshot() async {
    if (failHistory) throw TimeoutException("history");
    return (
      entries: [
        if (group case final value?) (id: value.id, booking: value.booking),
        ...extraEntries,
      ],
      details: {
        if (group case final value?) value.id: value.details,
        ...extraDetails,
      },
    );
  }

  @override
  Future<void> cancelStudentGroup(String id) async {
    expect(id, group!.id);
    group = null;
  }

  @override
  Future<String> joinStudentGroup(String code) async {
    joinedCode = code;
    return 'group-id';
  }
}

void main() {
  test('Đọc đủ lịch qua nhiều trang, không trùng dòng biên', () async {
    final rows = await readPagedRows((cursor, size) async {
      final start = (cursor?['id'] as int? ?? 206) - 1;
      return [
        for (var i = start; i > 0 && i > start - size; i--) {'id': i},
      ];
    });
    expect(rows.map((row) => row['id']), List.generate(205, (i) => 205 - i));
  });

  test('Hiển thị lịch khi cấu hình nhóm chưa phản hồi', () async {
    final client = await _client(_Backend(), 'student');
    addTearDown(client.dispose);
    final pending = Completer<GroupBookingSettings>();
    final store = _WidgetGroupStore(client)..pendingSettings = pending;
    final controller = BookingController(
      today: DateUtils.dateOnly(BookingStore.campusNow),
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(controller.close);
    await controller.refreshHistory().timeout(const Duration(seconds: 2));
    expect(controller.hasHistory, isTrue);
    expect(pending.isCompleted, isFalse);
    pending.complete((minimumStudents: 10, approvedOnly: false));
    expect(await controller.minimumForGroup(), 10);
  });

  test('Link mời giữ mã đến khi xử lý và bỏ qua URI không hợp lệ', () async {
    expect(
      groupInvitationUrl('AB7K92').toString(),
      'https://uth-lab-invite.netlify.app/#AB7K92',
    );
    final links = StreamController<Uri>(sync: true);
    final invites = GroupInviteCubit(links.stream);
    for (final value in [
      'uthlab://join?code=ABC',
      'uthlab://join?code=ABC123&code=DEF456',
      'uthlab://join/path?code=ABC123',
      'uthlab://other?code=ABC123',
    ]) {
      links.add(Uri.parse(value));
      expect(invites.state, isNull);
    }
    links.add(Uri.parse('uthlab://join?code=AB7K92'));
    expect(invites.state, 'AB7K92');
    invites.consume();
    expect(invites.state, isNull);
    await invites.close();
    await links.close();
  });

  testWidgets('Mã chờ đổi tài khoản tự xóa sau 15 phút', (tester) async {
    final links = StreamController<Uri>.broadcast(sync: true);
    final invites = GroupInviteCubit(links.stream);
    links.add(Uri.parse('uthlab://join?code=AB7K92'));
    await tester.pump(const Duration(minutes: 14));
    expect(invites.state, 'AB7K92');
    await tester.pump(const Duration(minutes: 1));
    expect(invites.state, isNull);
    addTearDown(links.close);
    addTearDown(invites.close);
  });

  test('Bỏ qua info cũ và tra theo mã qua phiên Supabase', () async {
    final backend = _Backend();
    final client = await _client(backend, 'student');
    addTearDown(client.dispose);
    final code = groupCodeFromQr('uthlab://join?code=AB7K92&info=bad');
    expect(code, 'AB7K92');
    final details = await BookingStore(
      client,
      studentGroups: true,
    ).previewStudentGroup(code!);
    expect(details, sampleGroupPreview);
    expect(jsonDecode(backend.calls.last.body), {'p_invite_code': 'AB7K92'});
  });

  testWidgets(
    'Lời mời ở 320 px hiển thị dữ liệu, sao chép và đóng không tham gia',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      unawaited(
        showGroupJoinSheet(
          tester.element(find.byType(Scaffold)),
          initialCode: 'AB7K92',
          preview: (_) async => sampleGroupPreview,
          join: (_) async => fail('Không được tự tham gia'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final text in [
        'Nguyễn An',
        'Tòa H, Tầng 5',
        '01/01/2027 (Thứ Sáu)',
        'Ca 1 (07:00 – 09:00)',
        '12/20',
        '+9',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.6,
      );
      await tester.tap(find.text('Mã nhóm: AB7K92'));
      await tester.pumpAndSettle();
      expect(copied, 'AB7K92');
      expect(find.byIcon(Icons.person_rounded), findsNWidgets(4));
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận tham gia'), findsNothing);
    },
  );

  testWidgets('Liên kết tham gia đúng một lần, không hiện ô nhập mã', (
    tester,
  ) async {
    final joined = <String>[];
    final pending = Completer<void>();
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox())),
    );
    unawaited(
      showGroupJoinSheet(
        tester.element(find.byType(Scaffold)),
        initialCode: 'AB7K92',
        preview: (_) async => sampleGroupPreview,
        join: (code) async {
          joined.add(code);
          await pending.future;
          return 'group-id';
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(joined, isEmpty);
    await tester.tap(find.text('Xác nhận tham gia'));
    await tester.pump();
    expect(find.text('Đang tham gia nhóm…'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Đang tham gia nhóm…'), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    expect(joined, ['AB7K92']);
    expect(find.text('Đã tham gia nhóm'), findsOneWidget);
  });

  testWidgets('Thử lại chỉ tải lịch, không gửi lại yêu cầu tham gia', (
    tester,
  ) async {
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _WidgetGroupStore(client)..failHistory = true;
    final day = DateTime.now().add(const Duration(days: 1));
    await store.createStudentGroup(
      (date: day, asset: 'room-id', index: 1),
      _asset,
      4,
    );
    final controller = BookingController(
      today: day,
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    var joins = 0;
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    unawaited(
      showGroupJoinSheet(
        tester.element(find.byType(Scaffold)),
        initialCode: 'AB7K92',
        preview: (_) async => sampleGroupPreview,
        bookings: controller,
        join: (code) {
          joins++;
          return controller.joinStudentGroup(code);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận tham gia'));
    await tester.pumpAndSettle();
    expect(find.text('Đã tham gia nhóm'), findsOneWidget);
    store.failHistory = false;
    await tester.tap(find.text('Thử lại đồng bộ'));
    await tester.pumpAndSettle();
    expect(joins, 1);
    expect(controller.hasBooking('group-id'), isTrue);
    expect(find.text('Thử lại đồng bộ'), findsNothing);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    await controller.close();
  });

  testWidgets('Mã hết hạn cho nhập lại, lỗi mạng vẫn cho thử lại', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    var attempts = 0;
    unawaited(
      showGroupJoinSheet(
        tester.element(find.byType(Scaffold)),
        initialCode: 'AB7K92',
        preview: (code) async {
          if (code == 'AB7K92') {
            throw const PostgrestException(message: 'group_unavailable');
          }
          expect(code, 'XY1234');
          if (++attempts == 1) throw TimeoutException('preview');
          return sampleGroupPreview;
        },
        join: (_) async =>
            throw const PostgrestException(message: 'group_unavailable'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('LỖI TRUY CẬP'), findsOneWidget);
    expect(find.text('Mã: AB7K92'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
    await tester.tap(find.text('Nhập mã khác'));
    await tester.pumpAndSettle();
    final input = find.byType(TextField);
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    await tester.enterText(input, 'xy1234');
    await tester.tap(find.text('Xem lời mời'));
    await tester.pumpAndSettle();
    expect(find.text('LỖI TRUY CẬP'), findsNothing);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Nhập mã khác'), findsNothing);
    await tester.ensureVisible(find.text('Xác nhận tham gia'));
    await tester.tap(find.text('Xác nhận tham gia'));
    await tester.pumpAndSettle();
    expect(find.text('Mã: XY1234'), findsOneWidget);
    expect(find.text('Không thể tham gia nhóm'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('LỖI TRUY CẬP'), findsNothing);
  });

  testWidgets('Mã không còn khả dụng trong khi đang xem', (tester) async {
    var calls = 0;
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    unawaited(
      showGroupJoinSheet(
        tester.element(find.byType(Scaffold)),
        initialCode: 'AB7K92',
        preview: (_) async {
          if (++calls == 1) return sampleGroupPreview;
          throw const PostgrestException(message: 'group_unavailable');
        },
        join: (_) async => fail('Mã không còn hiệu lực'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận tham gia'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Xác nhận tham gia'), findsNothing);
    expect(find.text('Không thể tham gia nhóm'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
  });

  testWidgets('Liên kết hết hạn báo lỗi mà không yêu cầu nhập lại', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox())),
    );
    unawaited(
      showGroupJoinSheet(
        tester.element(find.byType(Scaffold)),
        initialCode: 'AB7K92',
        preview: (_) async =>
            throw const PostgrestException(message: 'group_unavailable'),
        join: (_) async =>
            fail('Không được tham gia khi không có bản xem trước'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận tham gia'), findsNothing);
    expect(find.textContaining('đã hết hạn'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('đã hết hạn'), findsNothing);
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'Cùng phiên sinh viên và UTH AI đọc lại ngưỡng, chặn đơn cũ trước RPC',
    () async {
      final backend = _Backend();
      final client = await _client(backend, 'student');
      addTearDown(client.dispose);
      final controller = BookingController(
        today: BookingStore.campusNow,
        role: UserRole.student,
        initialBookings: [],
        store: BookingStore(client, studentGroups: true),
      );
      addTearDown(controller.close);
      final local = BookingChatRepository(loadSchedule: (_) async => []);
      final help = LabHelpChatRepository(
        local,
        UserRole.student,
        bookings: controller,
      );
      final availability = AvailabilityChatRepository(
        local,
        controller,
        () async => (
          rooms: const [_asset],
          equipment: const <BookingAsset>[],
          roomsUnavailableToTeachers: const <String>{},
        ),
      );
      for (final minimum in [10, 4, 1, 10]) {
        backend.minimum = minimum;
        final reply = await help.replyTo(
          ChatMessage('Đặt phòng cần tối thiểu bao nhiêu người?'),
        );
        expect(reply.text, contains('ít nhất $minimum người'));
        final search = await availability.replyTo(
          ChatMessage('Ngày mai ca 3 phòng máy nào còn trống cho 4 người?'),
        );
        expect(search.text.contains('ít nhất 10 người'), minimum == 10);
        if (minimum <= 4) expect(search.availableAssets.single.asset, _asset);
      }
      final slot = (date: backend.tomorrow, asset: 'room-id', index: 2);
      await expectLater(
        controller.startStudentGroup(slot, _asset, 4),
        throwsRangeError,
      );
      expect(
        backend.calls.where(
          (call) => call.url.path.endsWith('create_student_group_booking'),
        ),
        isEmpty,
      );
    },
  );

  test(
    'Một trưởng nhóm và ba tài khoản nhận mã QR, đủ 4 chuyển chờ duyệt',
    () async {
      final backend = _Backend();
      Future<BookingController> student(String id) async {
        final client = await _client(backend, id);
        addTearDown(client.dispose);
        final controller = BookingController(
          today: BookingStore.campusNow,
          role: UserRole.student,
          initialBookings: [],
          store: BookingStore(client, studentGroups: true),
        );
        addTearDown(controller.close);
        return controller;
      }

      final leader = await student('student');
      backend.simulateMembership = true;
      final slot = (
        date: DateUtils.dateOnly(backend.tomorrow),
        asset: 'room-id',
        index: 2,
      );
      final id = await leader.startStudentGroup(slot, _asset, 4);
      final group = leader.groupById(id)!;
      expect(group.details.isLeader, isTrue);
      expect(group.details.joinedCount, 1);
      final code = groupCodeFromQr(
        'uthlab://join?code=${group.details.inviteCode}',
      );
      expect(code, 'AB7K92');
      expect(groupCodeFromQr('https://join?code=AB7K92'), isNull);
      for (var joined = 2; joined <= 4; joined++) {
        final member = await student('member-$joined');
        expect(await member.joinStudentGroup(code!), id);
        expect(member.groupById(id)!.details.isLeader, isFalse);
        await leader.refreshHistory();
        final updated = leader.groupById(id)!;
        expect(updated.details.joinedCount, joined);
        expect(
          updated.booking.status,
          joined == 4 ? BookingStatus.pending : BookingStatus.collectingMembers,
        );
      }
      expect(
        backend.calls
            .where(
              (call) => call.url.path.endsWith('join_student_group_booking'),
            )
            .map((call) => jsonDecode(call.body)['p_invite_code']),
        [code, code, code],
      );
    },
  );

  test('RPC nhóm và thiết bị dùng đúng tham số; lịch thành viên và cache theo tài khoản', () async {
    final backend = _Backend();
    final client = await _client(backend, 'student');
    addTearDown(client.dispose);
    final store = BookingStore(client, studentGroups: true);
    final controller = BookingController(
      today: DateTime.now(),
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(controller.close);
    expect(await controller.minimumForGroup(), 4);
    final dateForSearch = DateUtils.dateOnly(
      BookingStore.campusNow.add(const Duration(days: 2)),
    );
    for (final (people, available) in [(32, true), (33, false)]) {
      final result = await controller.findAvailableAssets(
        catalog: Future.value((
          rooms: const [_asset],
          equipment: const <BookingAsset>[],
          roomsUnavailableToTeachers: const <String>{},
        )),
        date: dateForSearch,
        shifts: const [2],
        people: people,
        isRoom: true,
      );
      expect(result.assets.isNotEmpty, available);
    }
    expect(
      backend.calls.where((call) => call.url.path == '/rest/v1/rooms'),
      isEmpty,
    );
    expect(controller.groupSettings.minimumStudents, 4);
    final date = DateUtils.dateOnly(backend.tomorrow);
    final slot = (date: date, asset: 'room-id', index: 2);
    expect(await controller.startStudentGroup(slot, _asset, 4), 'group-id');
    expect(
      controller.groupById('group-id')!.booking.status,
      BookingStatus.collectingMembers,
    );
    expect(controller.hasStudentRoomBooking(date, 2), isTrue);
    final create = backend.calls.singleWhere(
      (call) => call.url.path.endsWith('create_student_group_booking'),
    );
    expect(jsonDecode(create.body), {
      'p_room_id': 'room-id',
      'p_start_time': backend.start,
      'p_end_time': backend.start.replaceFirst('13:00', '15:00'),
      'p_student_count': 4,
    });

    backend.rows.add(
      backend.room(owner: 'leader', status: 'approved', joined: 4),
    );
    await controller.joinStudentGroup('AB7K92');
    final group = controller.groupById('group-id')!;
    expect(group.details.isLeader, isFalse);
    expect(group.details.checkinShortCode, 'CHK842');
    expect(controller.canBorrow(group), isFalse);
    expect(
      backend.calls
          .where((call) => call.url.path == '/rest/v1/bookings')
          .every((call) => !call.url.queryParameters.containsKey('user_id')),
      isTrue,
    );
    expect(
      (await store.cachedHistory())!.details['group-id']!.checkinToken,
      'token-id',
    );

    backend.rows.clear();
    await controller.refreshHistory();
    expect((await store.cachedHistory())!.entries, isEmpty);

    await store.createLinkedEquipment('group-id', 'equipment-id');
    await store.cancelLinkedEquipment('equipment-booking');
    await store.cancelStudentGroup('group-id');
    for (final (suffix, params) in [
      ('join_student_group_booking', {'p_invite_code': 'AB7K92'}),
      (
        'create_linked_equipment_booking',
        {'p_room_booking_id': 'group-id', 'p_equipment_id': 'equipment-id'},
      ),
      (
        'cancel_linked_equipment_booking',
        {'p_booking_id': 'equipment-booking'},
      ),
      ('cancel_student_group_booking', {'p_booking_id': 'group-id'}),
    ]) {
      expect(
        jsonDecode(
          backend.calls
              .singleWhere((call) => call.url.path.endsWith(suffix))
              .body,
        ),
        params,
      );
    }
    final other = await _client(backend, 'other-student');
    addTearDown(other.dispose);
    expect(
      await BookingStore(other, studentGroups: true).cachedHistory(),
      isNull,
    );
  });

  testWidgets('bàn phím đặt phòng giữ focus và chỉ cập nhật vùng nhập số', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final day = DateUtils.dateOnly(DateTime.now());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => confirmBooking(
                context,
                slot: (date: day, asset: _asset.bookingKey, index: 0),
                asset: _asset,
                role: UserRole.student,
                courses: const [],
              ),
              child: const Text('Mở sheet'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở sheet'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(BookingConfirmationSheet),
      matching: find.byType(TextFormField),
    );
    await tester.tap(field);
    await tester.pumpAndSettle();
    final controller = tester.widget<TextFormField>(field).controller!;
    expect(
      controller.selection,
      const TextSelection(baseOffset: 0, extentOffset: 2),
    );
    for (final bottom in [80.0, 160.0, 240.0, 300.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: bottom);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    final fieldWidget = tester.widget<TextFormField>(field);
    expect(fieldWidget.controller, same(controller));
    expect(
      tester
          .widget<TextField>(
            find.descendant(of: field, matching: find.byType(TextField)),
          )
          .focusNode!
          .hasFocus,
      isTrue,
    );
    expect(tester.getBottomRight(field).dy, lessThanOrEqualTo(420));
    await tester.enterText(field, '15');
    await tester.pump();
    expect(tester.widget<TextFormField>(field), same(fieldWidget));
    expect(controller.text, '15');
    await tester.enterText(field, '33');
    await tester.pump();
    expect(find.text('Vượt sức chứa của phòng'), findsOneWidget);
    await tester.enterText(field, '32');
    await tester.pump();
    expect(find.text('Vượt sức chứa của phòng'), findsNothing);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(field).controller, same(controller));
    expect(controller.text, '32');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('sheet giới hạn theo sức chứa phòng 20, 32 và 60 người', (
    tester,
  ) async {
    final day = DateUtils.dateOnly(DateTime.now());
    for (final (name, capacity) in [
      ('Phòng thư viện', 20),
      ('Phòng máy H003', 32),
      ('Phòng máy H501', 60),
    ]) {
      final asset = (
        id: name,
        name: name,
        detail: 'Tòa H · $capacity máy',
        capacity: capacity,
        slots: const <SlotStatus>[
          SlotStatus.free,
          SlotStatus.free,
          SlotStatus.free,
          SlotStatus.free,
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => confirmBooking(
                  context,
                  slot: (date: day, asset: name, index: 0),
                  asset: asset,
                  role: UserRole.student,
                  courses: const [],
                ),
                child: const Text('Mở sheet'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở sheet'));
      await tester.pumpAndSettle();
      expect(find.text('10–$capacity'), findsOneWidget);
      final countField = find.descendant(
        of: find.byType(BookingConfirmationSheet),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(countField, '$capacity');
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
      expect(find.text('Vượt sức chứa của phòng'), findsNothing);
      await tester.enterText(countField, '${capacity + 1}');
      await tester.pumpAndSettle();
      expect(find.text('Vượt sức chứa của phòng'), findsOneWidget);
      Navigator.of(tester.element(find.byType(BookingConfirmationSheet))).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('chọn phòng mở ngay sheet khi còn chờ cấu hình tối thiểu', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _WidgetGroupStore(client);
    final day = DateUtils.dateOnly(BookingStore.campusNow);
    final controller = BookingController(
      today: day,
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(() async {
      if (!controller.isClosed) await controller.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScheduleView(
            bookings: controller,
            catalog: (
              rooms: const [_asset],
              equipment: const [],
              roomsUnavailableToTeachers: const {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    store.pendingSettings = Completer<GroupBookingSettings>();
    await tester.tap(find.text('Phòng máy H003'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('ĐẶT PHÒNG MÁY'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    final confirmButton = find.ancestor(
      of: find.text('Đặt phòng'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    expect(tester.widget<FilledButton>(confirmButton).onPressed, isNull);
    store.pendingSettings!.complete((minimumStudents: 10, approvedOnly: false));
    await tester.pumpAndSettle();
    expect(find.text('10–32'), findsOneWidget);
    store.pendingSettings = null;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('4–32'), findsOneWidget);
    expect(tester.widget<FilledButton>(confirmButton).onPressed, isNotNull);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
      '4',
    );
    await tester.enterText(find.byType(TextFormField), '6');
    store.pendingSettings = Completer<GroupBookingSettings>()
      ..complete((minimumStudents: 10, approvedOnly: false));
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('10–32'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('Cần ít nhất 10 sinh viên'), findsOneWidget);
    await tester.tap(find.text('Đặt phòng'));
    await tester.pumpAndSettle();
    expect(store.group, isNull);
    await tester.tap(find.byTooltip('Tăng số người'));
    await tester.pumpAndSettle();
    expect(find.text('10'), findsOneWidget);
    expect(find.text('Cần ít nhất 10 sinh viên'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    store.pendingSettings = null;
    await tester.pump(const Duration(seconds: 15));
    expect(find.text('10–32'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('4–32'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '4');
    store.pendingSettings = Completer<GroupBookingSettings>()
      ..complete((minimumStudents: 10, approvedOnly: false));
    await tester.tap(find.text('Đặt phòng'));
    await tester.pumpAndSettle();
    expect(store.group, isNull);
    expect(find.text('Cần ít nhất 10 sinh viên'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await controller.close();
  });

  for (final action in [
    'chạm ngoài',
    'Đã hiểu',
    'tự đóng sau 10 giây',
    'hủy thủ công',
    'hủy từ thiết bị khác',
  ]) {
    testWidgets('Kết thúc giữ chỗ, $action', (tester) async {
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      final store = _WidgetGroupStore(client);
      final day = DateUtils.dateOnly(
        DateTime.now().add(const Duration(days: 1)),
      );
      final slot = (date: day, asset: 'room-id', index: 2);
      final group = await store.createStudentGroup(slot, _asset, 4);
      var now = DateTime.now();
      final controller = BookingController(
        today: now,
        role: UserRole.student,
        initialBookings: [],
        store: store,
        clock: () => now,
      );
      addTearDown(controller.close);
      await controller.refreshHistory();
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Lịch'))),
      );
      unawaited(
        confirmBooking(
          tester.element(find.text('Lịch')),
          slot: slot,
          asset: _asset,
          role: UserRole.student,
          courses: [],
          liveBookings: controller,
          liveGroupId: group.id,
          resumingGroup: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      if (action.startsWith('hủy')) {
        if (action == 'hủy thủ công') {
          await tester.ensureVisible(find.text('Hủy giữ chỗ'));
          await tester.tap(find.text('Hủy giữ chỗ'));
        } else {
          await controller.cancelBooking(group.booking, group.id);
        }
        await tester.pumpAndSettle();
        expect(store.group, isNull);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Lịch'), findsOneWidget);
        return;
      }
      now = group.details.expiresAt!;
      if (action == 'chạm ngoài') {
        store.group = null;
      }
      await controller.refreshHistory();
      for (var frame = 0; frame < 9; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.text('Đã hiểu'), findsOneWidget);
      expect(
        tester.getSize(find.widgetWithText(TextButton, 'Đã hiểu')).width,
        152,
      );
      expect(
        find.textContaining('Thời gian giữ chỗ đã hết hạn.'),
        findsOneWidget,
      );
      expect(find.text('Giữ chỗ đã kết thúc'), findsOneWidget);
      if (action == 'chạm ngoài' || action == 'Đã hiểu') {
        if (action == 'Đã hiểu') {
          await tester.tap(find.text('Đã hiểu'));
        } else {
          await tester.tapAt(const Offset(10, 10));
        }
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
      } else {
        await tester.pump(const Duration(seconds: 9));
        expect(find.byType(Dialog), findsOneWidget);
      }
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Lịch'), findsOneWidget);
    });
  }

  testWidgets(
    'sheet live chuyển sang QR sau RPC rồi cập nhật đủ quân số từ lịch',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      final store = _WidgetGroupStore(client);
      final controller = BookingController(
        today: DateTime.now(),
        role: UserRole.student,
        initialBookings: [],
        store: store,
      );
      addTearDown(() async {
        if (!controller.isClosed) await controller.close();
      });
      final date = DateUtils.dateOnly(
        DateTime.now().add(const Duration(days: 1)),
      );
      final slot = (date: date, asset: 'room-id', index: 2);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => confirmBooking(
                  context,
                  slot: slot,
                  asset: _asset,
                  role: UserRole.student,
                  courses: [],
                  liveBookings: controller,
                  minimumStudents: 4,
                ),
                child: const Text('Mở sheet'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở sheet'));
      await tester.pumpAndSettle();
      expect(find.text('4–32'), findsOneWidget);
      store.failCreate = true;
      await tester.tap(find.text('Đặt phòng'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn đã có lịch phòng trong ca này.'), findsOneWidget);
      store.failCreate = false;
      await tester.tap(find.text('Đặt phòng'));
      await tester.pumpAndSettle();
      expect(find.text('MÃ MỜI NHÓM'), findsOneWidget);
      expect(
        tester.getSize(find.byType(QrImageView)).width,
        greaterThanOrEqualTo(200),
      );
      expect(find.text('AB7K92'), findsOneWidget);
      expect(find.text('Đã vào: 1 / 4 sinh viên'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('Phòng máy H003 · Ca 3'), findsOneWidget);
      expect(find.text('ĐẶT PHÒNG MÁY'), findsNothing);
      expect(
        find.text('Vuốt đóng chỉ tạm ẩn · Mở lại trong tab Của tôi'),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.text('Chia sẻ liên kết')).dy,
        closeTo(tester.getCenter(find.text('Hủy giữ chỗ')).dy, 1),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Dữ liệu demo'), findsNothing);
      expect(find.text('Mô phỏng thêm thành viên'), findsNothing);

      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
      String? sharedText;
      messenger.setMockMethodCallHandler(shareChannel, (call) async {
        expect(call.method, 'share');
        sharedText = (call.arguments as Map)['text'] as String;
        return '';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));
      await tester.tap(find.text('Chia sẻ liên kết'));
      await tester.pumpAndSettle();
      expect(
        sharedText,
        endsWith('https://uth-lab-invite.netlify.app/#AB7K92'),
      );

      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.text('Sao chép'));
      await tester.pumpAndSettle();
      expect(copied, 'AB7K92');
      expect(find.text('Đã sao chép'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Đã sao chép'), findsOneWidget);
      await tester.tap(find.text('Đã sao chép'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Đã sao chép'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Đã sao chép'), findsNothing);
      expect(find.text('Sao chép'), findsOneWidget);

      store.fillGroup();
      await controller.refreshHistory();
      await tester.pumpAndSettle();
      expect(find.text('Đã đủ thành viên'), findsOneWidget);
      expect(find.text('Chia sẻ liên kết'), findsNothing);
      expect(find.text('Mượn thêm thiết bị cho Ca 3'), findsOneWidget);
      await tester.tap(find.text('Xem trong Của tôi'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await controller.close();
    },
  );

  testWidgets('nhập mã thật gọi RPC và hiện xác nhận thành công', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _WidgetGroupStore(client);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showGroupJoinSheet(
                context,
                preview: (_) async => sampleGroupPreview,
                join: store.joinStudentGroup,
              ),
              child: const Text('Mở nhóm'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở nhóm'));
    await tester.pumpAndSettle();
    expect(find.text('THAM GIA NHÓM'), findsOneWidget);
    expect(find.text('Nhập mã mời 6 ký tự'), findsOneWidget);
    expect(find.byTooltip('Quét QR'), findsOneWidget);
    expect(find.text('Quét QR'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Quét QR')).dy,
      greaterThan(tester.getCenter(find.byType(TextField)).dy),
    );
    expect(
      tester.getCenter(find.text('Quét QR')).dy,
      lessThan(tester.getCenter(find.text('Xem lời mời')).dy),
    );
    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.pumpAndSettle();
    final inputController = tester.widget<TextField>(input).controller!;
    for (final bottom in [80.0, 160.0, 240.0, 300.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: bottom);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.enterText(input, 'ab7k92');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller, same(inputController));
    expect(inputController.text, 'AB7K92');
    expect(tester.getBottomRight(input).dy, lessThanOrEqualTo(420));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(inputController.text, 'AB7K92');
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Xem lời mời'));
    await tester.pumpAndSettle();
    expect(store.joinedCode, isNull);
    expect(find.text('Phòng máy H507'), findsOneWidget);
    expect(find.text('Nhập mã khác'), findsNothing);
    await tester.tap(find.text('Xác nhận tham gia'));
    await tester.pumpAndSettle();
    expect(find.text('Đã tham gia nhóm'), findsOneWidget);
    expect(find.text('Dữ liệu demo'), findsNothing);
    expect(store.joinedCode, 'AB7K92');
  });
  testWidgets('Của tôi của thành viên ẩn thiết bị hủy, hiện mã check-in thật', (
    tester,
  ) async {
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _WidgetGroupStore(client);
    final date = DateUtils.dateOnly(
      DateTime.now().add(const Duration(days: 1)),
    );
    final slot = (date: date, asset: 'room-id', index: 2);
    await store.createStudentGroup(slot, _asset, 4);
    final old = store.group!;
    final controller = BookingController(
      today: DateTime.now(),
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(() async {
      if (!controller.isClosed) await controller.close();
    });
    await controller.refreshHistory();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScheduleView(
            bookings: controller,
            active: false,
            categoryRequest: (
              category: BookingCategory.mine,
              sequence: 1,
              slot: slot,
              courseCode: null,
              studentCount: null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xem nhóm'), findsNothing);
    await tester.tap(find.text('Phòng máy H003'));
    await tester.pumpAndSettle();
    expect(find.text('MÃ MỜI NHÓM'), findsOneWidget);
    Navigator.of(tester.element(find.text('MÃ MỜI NHÓM'))).pop();
    await tester.pumpAndSettle();
    store.group = (
      id: old.id,
      booking: (
        slot: slot,
        asset: _asset,
        section: null,
        studentCount: 4,
        status: BookingStatus.approved,
      ),
      details: (
        isLeader: false,
        inviteCode: old.details.inviteCode,
        expiresAt: old.details.expiresAt,
        joinedCount: 4,
        checkinToken: 'real-token',
        checkinShortCode: 'CHK9AB',
        linkedRoomId: null,
      ),
    );
    for (final (id, name, status) in [
      ('eq-active', 'Thiết bị đang duyệt', BookingStatus.pending),
      ('eq-cancelled', 'Thiết bị bị hủy', BookingStatus.cancelled),
    ]) {
      final asset = (
        id: id,
        name: name,
        detail: 'Tòa H',
        capacity: 0,
        slots: <SlotStatus>[],
      );
      store.extraEntries.add((
        id: id,
        booking: (
          slot: (date: date, asset: id, index: 2),
          asset: asset,
          section: null,
          studentCount: null,
          status: status,
        ),
      ));
      store.extraDetails[id] = (
        isLeader: false,
        inviteCode: null,
        expiresAt: null,
        joinedCount: 0,
        checkinToken: null,
        checkinShortCode: null,
        linkedRoomId: old.id,
      );
    }
    await controller.refreshHistory();
    await tester.pumpAndSettle();
    expect(find.text('Thiết bị kèm theo'), findsOneWidget);
    expect(find.text('Thiết bị đang duyệt'), findsOneWidget);
    expect(find.text('Thiết bị bị hủy'), findsNothing);
    expect(find.text('Hủy thiết bị'), findsNothing);
    expect(find.textContaining('Mượn thêm thiết bị'), findsNothing);
    await Scrollable.ensureVisible(
      tester.element(find.text('Mã check-in phòng')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mã check-in phòng'));
    await tester.pumpAndSettle();
    expect(find.text('CHK9AB'), findsOneWidget);
    expect(find.textContaining('uthlab://'), findsNothing);
    expect(find.text('Dữ liệu demo'), findsNothing);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await controller.close();
  });

  testWidgets(
    'Của tôi tự đồng bộ khi mã mời hết hạn và khi qua ngày Việt Nam',
    (tester) async {
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      final store = _WidgetGroupStore(client);
      var now = DateTime.utc(2030, 3, 12, 16, 59, 55);
      final day = DateTime(2030, 3, 12);
      final slot = (date: day, asset: 'room-id', index: 2);
      final group = await store.createStudentGroup(slot, _asset, 4);
      store.group = (
        id: group.id,
        booking: group.booking,
        details: (
          isLeader: true,
          inviteCode: 'AB7K92',
          expiresAt: now.add(const Duration(seconds: 2)),
          joinedCount: 1,
          checkinToken: null,
          checkinShortCode: null,
          linkedRoomId: null,
        ),
      );
      for (final (id, status) in [
        ('pending', BookingStatus.pending),
        ('approved', BookingStatus.approved),
      ]) {
        store.extraEntries.add((
          id: id,
          booking: (
            slot: (date: day, asset: id, index: 0),
            asset: (
              name: id == 'pending'
                  ? 'Thiết bị chờ duyệt'
                  : 'Thiết bị đã duyệt',
              id: id,
              detail: 'Tòa H',
              capacity: 0,
              slots: const <SlotStatus>[],
            ),
            section: null,
            studentCount: null,
            status: status,
          ),
        ));
      }
      final controller = BookingController(
        today: day,
        role: UserRole.student,
        initialBookings: [],
        store: store,
        clock: () => now,
      );
      await controller.refreshHistory();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScheduleView(
              bookings: controller,
              active: false,
              categoryRequest: (
                category: BookingCategory.mine,
                sequence: 1,
                slot: slot,
                courseCode: null,
                studentCount: null,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Đang gom nhóm'), findsOneWidget);
      expect(find.text('Chờ duyệt'), findsOneWidget);
      expect(controller.hasStudentRoomBooking(day, 2), isTrue);

      final groupLabel = find.text('Đang gom nhóm');
      final approvedLabel = find.text('Đã duyệt');
      expect(
        tester.getTopLeft(groupLabel).dy,
        greaterThan(tester.getTopLeft(approvedLabel).dy),
      );
      await tester.tap(find.text('Tất cả ngày'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(groupLabel).dy,
        lessThan(tester.getTopLeft(approvedLabel).dy),
      );
      expect(controller.indicesFor(null), [2, 1, 0]);

      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Đang gom nhóm'), findsNothing);
      expect(find.text('Đã hủy'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Đã hủy')).dy,
        greaterThan(tester.getTopLeft(approvedLabel).dy),
      );
      expect(controller.hasStudentRoomBooking(day, 2), isFalse);
      expect(find.text('Chờ duyệt'), findsOneWidget);

      now = now.add(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('Đã qua ngày'), findsOneWidget);
      expect(find.text('Chờ duyệt'), findsNothing);
      expect(find.text('Đã duyệt'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await controller.close();
    },
  );
}
