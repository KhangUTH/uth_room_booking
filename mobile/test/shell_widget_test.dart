import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:uth_room_booking/core/router/app_route.dart';
import 'package:uth_room_booking/core/router/app_router.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/presentation/chat_screen.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_room_suggestions.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/data/sample_booking_data.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/presentation/schedule_view.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_calendar.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_confirmation_sheet.dart';
import 'package:uth_room_booking/features/notifications/data/notice_store.dart';
import 'package:uth_room_booking/features/notifications/presentation/notifications_view.dart';
import 'package:uth_room_booking/features/profile/presentation/app_permissions_page.dart';
import 'package:uth_room_booking/features/room/presentation/room_list_page.dart';
import 'package:uth_room_booking/shared/layouts/header.dart';
import 'package:uth_room_booking/shared/layouts/main_shell.dart';
import 'package:uth_room_booking/shared/widgets/connection_status_notice.dart';
import 'package:uth_room_booking/shared/widgets/app_connection_notice.dart';

import 'support/widget_test_helpers.dart';

class _ScheduleStore extends BookingStore {
  _ScheduleStore(this.client, {this.captureTopics = false}) : super(client);

  final SupabaseClient client;
  final bool captureTopics;
  int calls = 0;
  int historyCalls = 0;
  Future<Set<BookingSlot>> Function()? loadSlots;
  List<({String id, Booking booking})> rows = [];
  final refreshByTopic = <String, Future<void> Function()>{};

  @override
  String get ownBookingsTopic => 'uth-mobile-booking-owner:student-1';

  @override
  ForegroundRealtimeRefresh watchChanges(
    String topic,
    Future<void> Function() refresh, {
    required bool Function() isVisible,
  }) {
    if (!captureTopics) {
      return super.watchChanges(topic, refresh, isVisible: isVisible);
    }
    refreshByTopic[topic] = refresh;
    return ForegroundRealtimeRefresh(
      client,
      topic,
      refresh: refresh,
      fallbackInterval: Duration.zero,
    );
  }

  @override
  Future<List<({String id, Booking booking})>> history() async {
    historyCalls++;
    return rows;
  }

  @override
  Future<Set<BookingSlot>> busySlots(DateTime day) async {
    calls++;
    if (loadSlots case final load?) return load();
    return {};
  }
}

void main() {
  testWidgets('thông báo mạng dùng chung khi đổi tab và mở màn khác', (
    tester,
  ) async {
    await useMobileScreen(tester);
    const method = MethodChannel('uth_room_booking/network_status');
    const events = MethodChannel('uth_room_booking/network_status/changes');
    final messenger = tester.binding.defaultBinaryMessenger;
    var online = true;
    messenger.setMockMethodCallHandler(method, (_) async => online);
    messenger.setMockMethodCallHandler(events, (_) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(method, null);
      messenger.setMockMethodCallHandler(events, null);
    });
    Future<void> changeNetwork(bool value) async {
      online = value;
      await messenger.handlePlatformMessage(
        events.name,
        events.codec.encodeSuccessEnvelope(value),
        null,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final slots = _ScheduleStore(client, captureTopics: true)
      ..loadSlots = () async => throw http.ClientException('Stale slot error');
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        onGenerateRoute: AppRouter.onGenerateRoute,
        builder: (_, child) => AppConnectionNotice(child: child!),
        home: MainShell(
          name: 'Sinh viên',
          id: 'SV-NETWORK',
          bookingStore: slots,
          loadCatalog: () async => (
            rooms: sampleBookingRooms,
            equipment: sampleBookingEquipment,
            roomsUnavailableToTeachers: {sampleLibraryRoomName},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final offline = find.text('Mất kết nối mạng');
    final connected = find.text('Đã kết nối lại');
    final close = find.byIcon(Icons.close_rounded);
    await changeNetwork(false);
    expect(offline, findsOneWidget);
    expect(find.text('Thử lại ngay'), findsOneWidget);
    expect(find.text('Tiếp tục sử dụng'), findsNothing);
    expect(close, findsOneWidget);
    await tester.tap(find.text('Lịch'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(offline, findsOneWidget);

    await tester.tap(find.text('Báo cáo'));
    await tester.pump();
    await changeNetwork(true);
    expect(offline, findsNothing);
    expect(connected, findsOneWidget);
    expect(close, findsNothing);
    await tester.tap(find.text('Lịch'));
    await tester.pump();
    expect(connected, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(connected, findsNothing);
    unawaited(navigator.currentState!.pushNamed<void>(AppRoute.rooms));
    await tester.pumpAndSettle();
    expect(find.byType(RoomListPage), findsOneWidget);
    expect(offline, findsNothing);
    expect(connected, findsNothing);
    await changeNetwork(false);
    expect(offline, findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(offline, findsNothing);
    expect(find.byType(RoomListPage), findsOneWidget);
    await unmountApp(tester);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('Lịch đọc độc lập ca trống và đăng ký cá nhân', (tester) async {
    await useMobileScreen(tester);
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _ScheduleStore(client, captureTopics: true);
    final bookings = BookingController(
      today: DateTime(2026, 12, 4),
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(bookings.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScheduleView(
            bookings: bookings,
            catalog: (
              rooms: sampleBookingRooms,
              equipment: sampleBookingEquipment,
              roomsUnavailableToTeachers: {sampleLibraryRoomName},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rooms = store.refreshByTopic.keys.singleWhere(
      (key) => key.contains(':rooms:'),
    );
    expect(store.historyCalls, 1);
    expect(store.calls, 1);

    await store.refreshByTopic[rooms]!();
    expect(store.calls, 2);
    expect(store.historyCalls, 1);
    await store.refreshByTopic[store.ownBookingsTopic]!();
    expect(store.calls, 2);
    expect(store.historyCalls, 2);

    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    final tomorrow = DateUtils.dateOnly(
      BookingStore.campusNow.add(const Duration(days: 1)),
    );
    tester
        .widget<BookingCalendar>(find.byType(BookingCalendar))
        .onDateChanged(tomorrow);
    await tester.pumpAndSettle();
    expect(
      store.refreshByTopic.keys,
      containsAll([
        rooms.replaceFirst(':rooms:', ':equipment:'),
        BookingStore.slotsTopic(tomorrow, isRoom: false),
      ]),
    );
    expect(store.historyCalls, 2);
    expect(store.calls, 4);

    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    await store.refreshByTopic[store.ownBookingsTopic]!();
    expect(store.historyCalls, 3);
    expect(store.calls, 4);
    await unmountApp(tester);
  });

  testWidgets('Tab Trang chủ gỡ thông báo mất mạng của Lịch', (tester) async {
    await useMobileScreen(tester);
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _ScheduleStore(client, captureTopics: true)
      ..loadSlots = () async => throw http.ClientException('offline');
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          name: 'Sinh viên kiểm thử',
          id: 'SV01',
          role: UserRole.student,
          bookingStore: store,
          loadCatalog: () async => (
            rooms: sampleBookingRooms,
            equipment: sampleBookingEquipment,
            roomsUnavailableToTeachers: {sampleLibraryRoomName},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final navigation = find.byType(BottomNavigationBar);
    Finder tab(String label) =>
        find.descendant(of: navigation, matching: find.text(label));
    final offline = find.text('Mất kết nối mạng');
    final portal = find.descendant(
      of: find.byType(ConnectionStatusNotice, skipOffstage: false),
      matching: find.byType(OverlayPortal, skipOffstage: false),
      skipOffstage: false,
    );
    await tester.tap(tab('Lịch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(offline, findsOneWidget);
    expect(portal, findsOneWidget);

    await tester.tap(tab('Trang chủ'));
    await tester.pump();
    expect(offline, findsNothing);
    expect(portal, findsNothing);
    expect(find.text('Đặt phòng máy'), findsOneWidget);

    await tester.tap(tab('Lịch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(offline, findsOneWidget);

    final pending = Completer<Set<BookingSlot>>();
    store.loadSlots = () => pending.future;
    await tester.tap(find.text('Thử lại ngay'));
    await tester.pump();
    await tester.tap(tab('Trang chủ'));
    await tester.pump();
    pending.complete({});
    await tester.pumpAndSettle();
    expect(offline, findsNothing);
    expect(portal, findsNothing);
    expect(find.text('Đã kết nối lại'), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('Lịch giữ danh sách và xác nhận kết nối lại giữa màn hình', (
    tester,
  ) async {
    await useMobileScreen(tester);
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _ScheduleStore(client, captureTopics: true);
    final bookings = BookingController(
      today: DateTime(2026, 12, 4),
      role: UserRole.student,
      initialBookings: [],
      store: store,
    );
    addTearDown(bookings.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScheduleView(
            bookings: bookings,
            catalog: (
              rooms: sampleBookingRooms,
              equipment: sampleBookingEquipment,
              roomsUnavailableToTeachers: {sampleLibraryRoomName},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rooms = find.text('Danh sách phòng');
    expect(rooms, findsOneWidget);

    store.loadSlots = () async => throw http.ClientException('offline');
    final refresh = store.refreshByTopic.entries
        .singleWhere((entry) => entry.key.contains(':rooms:'))
        .value;
    await refresh();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final retryButton = find.ancestor(
      of: find.text('Thử lại ngay'),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    final offlineTitle = find.text('Mất kết nối mạng');
    final notice = find.ancestor(
      of: offlineTitle,
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.borderRadius != null,
      ),
    );
    expect(offlineTitle, findsOneWidget);
    expect(
      tester.getCenter(notice),
      tester.getCenter(find.byType(ScheduleView)),
    );
    expect(
      find.ancestor(of: notice, matching: find.byType(ListView)),
      findsNothing,
    );
    expect(find.text('Đang kết nối'), findsOneWidget);
    expect(tester.widget<TextButton>(retryButton).onPressed, isNotNull);
    expect(rooms, findsOneWidget);

    final pending = Completer<Set<BookingSlot>>();
    store.loadSlots = () => pending.future;
    await tester.tap(retryButton);
    await tester.pump();
    expect(find.text('Đang kết nối'), findsOneWidget);
    expect(tester.widget<TextButton>(retryButton).onPressed, isNull);
    expect(rooms, findsOneWidget);

    pending.complete({});
    await tester.pump();
    expect(retryButton, findsNothing);
    expect(find.text('Đã kết nối lại'), findsOneWidget);
    expect(find.text('Dữ liệu đã được đồng bộ'), findsOneWidget);
    expect(rooms, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump();
    expect(offlineTitle, findsNothing);
    await tester.pump(const Duration(milliseconds: 1240));
    expect(find.text('Đã kết nối lại'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Đã kết nối lại'), findsNothing);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    store.loadSlots = () async => throw http.ClientException('offline');
    await refresh();
    await tester.pumpAndSettle();
    expect(offlineTitle, findsOneWidget);

    store.loadSlots = () async => {};
    await refresh();
    await tester.pumpAndSettle();
    expect(find.text('Đã kết nối lại'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('Đã kết nối lại'), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('UTH AI mở đúng tab Thiết bị từ ca còn trống', (tester) async {
    await useMobileScreen(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          name: 'Sinh viên kiểm thử',
          id: 'SV01',
          bookingStore: _ScheduleStore(client),
          loadCatalog: () async => (
            rooms: sampleBookingRooms,
            equipment: sampleBookingEquipment,
            roomsUnavailableToTeachers: {sampleLibraryRoomName},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mở UTH AI'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Mai ca 2 còn tai nghe không?',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi câu hỏi'));
    await tester.pumpAndSettle();
    expect(find.text('Tai nghe Logitech H340'), findsOneWidget);
    await tester.tap(find.text('Mở ca trong Lịch'));
    await tester.pumpAndSettle();
    expect(find.text('Danh sách thiết bị'), findsOneWidget);
    expect(find.text('Tai nghe Logitech H340'), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('quyền micro cập nhật khi trở về từ Cài đặt Android', (
    tester,
  ) async {
    const channel = MethodChannel('uth_room_booking/app_settings');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final settingsReturn = Completer<bool>();
    var granted = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'openAndWait' => settingsReturn.future,
        'status' => {'microphone': granted ? 'granted' : 'denied'},
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: AppPermissionsPage()));
    await tester.pumpAndSettle();
    expect(find.text('Chưa cấp'), findsOneWidget);

    await tester.tap(find.text('Mở cài đặt thiết bị'));
    await tester.pump();
    expect(find.text('Chưa cấp'), findsOneWidget);
    granted = true;
    settingsReturn.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Đã cấp'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  test('danh mục vẫn tải phòng hợp lệ khi một phòng thiếu sức chứa', () async {
    final client = SupabaseClient(
      'https://example.com',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(
        (request) async => http.Response(
          request.url.path.endsWith('/rooms')
              ? '[{"id":"missing","name":"Phòng cũ","capacity":null,"is_active":true},'
                    '{"id":"valid","name":"H509","location":"Tầng 5","capacity":32,"is_active":true}]'
              : '[]',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    final catalog = await loadAssetCatalog(client);
    expect(catalog.rooms.map((room) => room.id), ['valid']);
  });

  test('ca bận và yêu cầu đặt thiết bị dùng ID khi tên bị trùng', () async {
    final day = DateTime(2026, 11, 24);
    final client = SupabaseClient(
      'https://example.com',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/mobile_busy_booking_slots')) {
          return http.Response(
            '[{"equipment_id":"first","start_time":"2026-11-24T07:00:00+07:00"}]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, endsWith('/bookings'));
        expect(request.method, 'POST');
        expect(jsonDecode(request.body)['equipment_id'], 'second');
        return http.Response('', 201, request: request);
      }),
    );
    addTearDown(client.dispose);
    final store = BookingStore(client);
    final asset = (
      id: 'second',
      name: 'Micro',
      detail: 'H509',
      capacity: 0,
      slots: List.filled(4, SlotStatus.free),
    );
    final slot = (date: day, asset: asset.bookingKey, index: 0);
    expect(await store.busySlots(day), {(date: day, asset: 'first', index: 0)});
    await store.create(slot, asset);
  });

  testWidgets('Lối tắt Lịch của tôi hiện mất mạng khi danh mục còn chờ', (
    tester,
  ) async {
    await useMobileScreen(tester);
    var online = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('uth_room_booking/network_status'),
      (_) async => online,
    );
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final asset = sampleBookingRooms.first;
    final store = _ScheduleStore(client, captureTopics: true)
      ..rows = [
        (
          id: 'existing',
          booking: (
            slot: (
              date: DateUtils.dateOnly(BookingStore.campusNow),
              asset: asset.bookingKey,
              index: 0,
            ),
            asset: asset,
            section: null,
            studentCount: 10,
            status: BookingStatus.approved,
          ),
        ),
      ];
    final catalog = Completer<AssetCatalog>();
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          name: 'Sinh viên kiểm thử',
          id: 'SV01',
          bookingStore: store,
          loadCatalog: () => catalog.future,
        ),
      ),
    );
    await tester.pump();
    final homeHistoryCalls = store.historyCalls;
    final shortcut = find.text('Lịch của tôi');
    await tester.ensureVisible(shortcut);
    await tester.tap(shortcut);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Mất kết nối mạng'), findsOneWidget);
    expect(find.text('Đã duyệt'), findsOneWidget);
    expect(store.historyCalls, homeHistoryCalls);
    expect(store.calls, 0);
    expect(catalog.isCompleted, isFalse);

    online = true;
    await tester.tap(find.text('Thử lại ngay'));
    await tester.pump();
    expect(find.text('Đã kết nối lại'), findsOneWidget);
    expect(store.historyCalls, homeHistoryCalls + 1);
    expect(store.calls, 0);
    catalog.complete((
      rooms: sampleBookingRooms,
      equipment: sampleBookingEquipment,
      roomsUnavailableToTeachers: {sampleLibraryRoomName},
    ));
    await tester.pumpAndSettle();
    expect(find.text('Đã duyệt'), findsOneWidget);
    expect(store.calls, 0);
    await unmountApp(tester);
  });

  testWidgets('mở lại Của tôi chỉ tự tải đăng ký cá nhân', (tester) async {
    await useMobileScreen(tester);
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _ScheduleStore(client);
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          name: 'Sinh viên kiểm thử',
          id: 'SV01',
          bookingStore: store,
          loadCatalog: () async => (
            rooms: sampleBookingRooms,
            equipment: sampleBookingEquipment,
            roomsUnavailableToTeachers: {sampleLibraryRoomName},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.calls, 0);
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    expect(store.calls, 1);
    final historyCalls = store.historyCalls;
    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    expect(find.text('Danh sách thiết bị'), findsOneWidget);
    await tester.tap(find.text('Của tôi'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa có đăng ký trong ngày này'), findsOneWidget);
    expect(store.calls, 2);
    expect(store.historyCalls, historyCalls);
    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    expect(store.calls, 2);
    expect(store.historyCalls, greaterThan(historyCalls));
    final today = BookingStore.campusNow;
    final asset = sampleBookingRooms.first;
    store.rows = [
      (
        id: 'reviewed',
        booking: (
          slot: (
            date: DateTime(today.year, today.month, today.day),
            asset: asset.bookingKey,
            index: 0,
          ),
          asset: asset,
          section: null,
          studentCount: 10,
          status: BookingStatus.approved,
        ),
      ),
    ];
    for (final state in [AppLifecycleState.paused, AppLifecycleState.resumed]) {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.lifecycle.name,
        const StringCodec().encodeMessage(state.toString()),
        (_) {},
      );
    }
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Đã duyệt'), findsOneWidget);
    expect(store.calls, 2);
    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 16));
    expect(store.calls, 2);
    await unmountApp(tester);
  });

  testWidgets('chạm push Android mở đúng thông báo theo ID', (tester) async {
    await useMobileScreen(tester);
    const channel = MethodChannel('uth_room_booking/app_settings');
    final messenger = tester.binding.defaultBinaryMessenger;
    int? pendingId;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'takeNoticeId') return null;
      final id = pendingId;
      pendingId = null;
      return id;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode([
              for (final id in [1, 2])
                {
                  'id': id,
                  'title': 'Thông báo thử $id',
                  'message': 'Nội dung riêng $id',
                  'created_at': '2026-11-17T00:00:00Z',
                },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final store = _PushTestNoticeStore(client);
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(name: 'Sinh viên', id: 'SV01', noticeStore: store),
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
    await tester.pumpAndSettle();

    pendingId = 2;
    unawaited(
      messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('noticeTapped'),
        ),
        (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsView), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Thông báo thử 2'),
      ),
      findsOneWidget,
    );
    expect(store.opened, 2);
    await unmountApp(tester);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('nhấn giữ, chọn tất cả và xóa thông báo đã chọn', (tester) async {
    await useMobileScreen(tester);
    List<dynamic>? removedIds;
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.com',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/rpc/delete_my_app_notifications')) {
            removedIds =
                jsonDecode(request.body)['notice_ids'] as List<dynamic>;
            return http.Response('', 204, request: request);
          }
          return http.Response(
            jsonEncode([
              for (final id in [1, 2])
                {
                  'id': id,
                  'title': 'Thông báo $id',
                  'message': 'Đơn đăng ký',
                  'created_at': '2026-11-17T00:00:00Z',
                },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    ))!;
    final store = NoticeStore(client);
    addTearDown(store.close);
    addTearDown(() => tester.runAsync(client.dispose));
    await tester.runAsync(store.refresh);
    expect(store.notices.map((notice) => notice.id), [1, 2]);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsView(
          read: store.read,
          saved: store.saved,
          store: store,
        ),
      ),
    );

    await tester.longPress(find.text('Thông báo 1'));
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn 1'), findsOneWidget);
    await tester.tap(find.text('Chọn tất cả'));
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Xóa thông báo đã chọn'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await tester.pumpAndSettle();
    expect(removedIds, unorderedEquals([1, 2]));
    expect(find.text('Không có thông báo'), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('kéo xuống tải lại danh mục sau khi mạng có lại', (tester) async {
    await useMobileScreen(tester);
    var connected = false;
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          name: 'Sinh viên kiểm thử',
          id: 'SV01',
          loadCatalog: () async {
            if (!connected) throw StateError('Offline');
            return (
              rooms: sampleBookingRooms,
              equipment: sampleBookingEquipment,
              roomsUnavailableToTeachers: {sampleLibraryRoomName},
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    expect(find.text('Không tải được danh mục. Thử lại'), findsOneWidget);

    connected = true;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(find.text('Danh sách phòng'), findsOneWidget);
    expect(find.text('Không tải được danh mục. Thử lại'), findsNothing);
  });

  testWidgets('chuông trên tab Cá nhân và Trang chủ mở cùng hộp thông báo', (
    tester,
  ) async {
    await useMobileScreen(tester);
    await tester.pumpWidget(
      const MaterialApp(
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: MainShell(name: 'Nguyễn Văn An', id: '21110234'),
      ),
    );
    await tester.tap(find.text('Cá nhân'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Thông báo'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Lưu thông báo').first);
    await tester.tap(find.text('Đã lưu'));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận đặt phòng máy tính'), findsOneWidget);
    expect(find.text('Xác nhận sử dụng thiết bị'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Xem tất cả'));
    await tester.tap(find.text('Xem tất cả'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã lưu'));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận đặt phòng máy tính'), findsOneWidget);
    expect(find.text('Xác nhận sử dụng thiết bị'), findsNothing);
  });

  testWidgets('hộp thoại chỉnh sửa rộng và có khoảng cách giữa các ô', (
    tester,
  ) async {
    await useMobileScreen(tester);
    await tester.pumpWidget(
      const MaterialApp(
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: MainShell(name: 'Nguyễn Văn An', id: '21110234'),
      ),
    );
    await tester.tap(find.text('Cá nhân'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chỉnh sửa'));
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    final fields = find.descendant(
      of: dialog,
      matching: find.byType(TextFormField),
    );
    expect(fields, findsNWidgets(2));
    expect(
      tester
          .getSize(
            find.descendant(of: dialog, matching: find.byType(Material)).first,
          )
          .width,
      368,
    );
    for (var index = 1; index < 2; index++) {
      expect(
        tester.getTopLeft(fields.at(index)).dy -
            tester.getBottomLeft(fields.at(index - 1)).dy,
        16,
      );
    }
  });

  testWidgets('bốn tab dùng chung AppBar và thanh điều hướng', (tester) async {
    await useMobileScreen(tester);
    await tester.pumpWidget(
      const MaterialApp(
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: MainShell(name: 'Nguyễn Văn An', id: '21110234'),
      ),
    );

    const labels = ['Trang chủ', 'Lịch', 'Báo cáo', 'Cá nhân'];
    const bodyTexts = [
      'Bạn muốn đăng ký gì?',
      'Chọn ca',
      'Loại sự cố',
      'Thông tin cá nhân',
    ];
    final navigation = find.byType(BottomNavigationBar);

    for (final index in [1, 2, 3, 0]) {
      await tester.tap(
        find.descendant(of: navigation, matching: find.text(labels[index])),
      );
      await tester.pumpAndSettle();

      final header = find.byType(MyHeader);
      expect(
        find.descendant(of: header, matching: find.text('Nguyễn Văn An')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: header, matching: find.text('MSSV: 21110234')),
        findsOneWidget,
      );
      expect(
        tester.widget<BottomNavigationBar>(navigation).currentIndex,
        index,
      );
      expect(find.text(bodyTexts[index]), findsOneWidget);
      if (index != 0) {
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        expect(tester.widget<BottomNavigationBar>(navigation).currentIndex, 0);
      }
    }
  });
  testWidgets(
    'giữ ngày và nhóm khi model lỗi rồi mở xác nhận đúng phòng ca 3',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'booking_usage_notice_v1.student.test-user': true,
      });
      await useMobileScreen(tester);
      final tomorrow = DateUtils.dateOnly(
        BookingStore.campusNow.add(const Duration(days: 1)),
      );
      var modelsDown = false;
      var calls = 0;
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            expect(request.url.path, '/functions/v1/classify-uth-chat');
            calls++;
            return http.Response(
              modelsDown
                  ? '{"error":"gemini_unavailable"}'
                  : '{"intent":"university_overview"}',
              modelsDown ? 503 : 200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      addTearDown(() => tester.runAsync(client.dispose));
      final room = sampleBookingRooms.first;
      final occupied = sampleBookingRooms.last;
      final store = _ScheduleStore(client, captureTopics: true)
        ..loadSlots = () async => {
          (date: tomorrow, asset: occupied.bookingKey, index: 2),
        };
      await tester.pumpWidget(
        MaterialApp(
          home: MainShell(
            name: 'Sinh viên',
            id: 'test-user',
            bookingStore: store,
            connectChat: (local) => GeminiChatRepository(client, local),
            loadCatalog: () async => (
              rooms: [room, occupied],
              equipment: <BookingAsset>[],
              roomsUnavailableToTeachers: <String>{},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mở UTH AI'));
      await tester.pumpAndSettle();
      final chat = tester
          .widget<ChatScreen>(find.byType(ChatScreen))
          .controller;
      Future<void> ask(String question) async {
        await tester.runAsync(() async {
          chat.send(question);
          while (chat.isLoading) {
            await Future<void>.delayed(Duration.zero);
          }
        });
        await tester.pumpAndSettle();
      }

      await ask('Hãy giới thiệu về trường UTH');
      expect(calls, 1);
      modelsDown = true;
      await ask('Lien he tuyen sinh UTH');
      expect(calls, 2);
      expect(
        chat.messages.last.reply?.sources.single.url.host,
        'erp.ut.edu.vn',
      );
      await ask('Ngày mai nhóm mình có 15 người, còn phòng máy nào trống?');
      expect(chat.messages.last.reply?.text, contains('ca 3'));
      await ask('Còn ca 3?');
      final reply = chat.messages.last.reply!;
      expect(reply.roomSearch?.people, 15);
      expect(reply.availableAssets.single.slot, (
        date: tomorrow,
        asset: room.bookingKey,
        index: 2,
      ));
      expect(calls, 2);
      final open = find.text('Mở ca trong Lịch');
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      final notice = find.text('Đã hiểu');
      if (notice.evaluate().isNotEmpty) {
        await tester.tap(notice);
        await tester.pumpAndSettle();
      }
      final confirmationFinder = find.byType(BookingConfirmationSheet);
      expect(
        confirmationFinder,
        findsOneWidget,
        reason:
            'Đã tải lịch ${store.calls} lần. Màn Lịch: '
            '${find.byType(ScheduleView).evaluate().length}',
      );
      final confirmation = tester.widget<BookingConfirmationSheet>(
        confirmationFinder,
      );
      expect(confirmation.asset.bookingKey, room.bookingKey);
      expect(confirmation.slot, reply.availableAssets.single.slot);
      expect(confirmation.initialStudentCount, 15);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '15'))
            .selected,
        isTrue,
      );

      for (final count in [18, 16, 23]) {
        Navigator.of(tester.element(confirmationFinder)).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trang chủ'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Mở UTH AI'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ChatRoomSuggestions>(
                find.byType(ChatRoomSuggestions).first,
              )
              .animate,
          isFalse,
        );
        await ask('Nhóm mình có $count người');
        final result = chat.messages.last.reply!;
        expect(result.roomSearch?.people, count);
        expect(
          result.availableAssets.single.slot,
          reply.availableAssets.single.slot,
        );
        final next = find.text('Mở ca trong Lịch').first;
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
        final sheet = tester.widget<BookingConfirmationSheet>(
          confirmationFinder,
        );
        expect(sheet.slot, reply.availableAssets.single.slot);
        expect(sheet.initialStudentCount, count);
        final field = find.descendant(
          of: confirmationFinder,
          matching: find.byType(TextFormField),
        );
        expect(field, findsOneWidget);
        expect(tester.widget<TextFormField>(field).initialValue, '$count');
      }
    },
  );
}

class _PushTestNoticeStore extends NoticeStore {
  _PushTestNoticeStore(super.client);

  int? opened;

  @override
  void start() {}

  @override
  Future<void> markRead(int id) async {
    opened = id;
  }
}
