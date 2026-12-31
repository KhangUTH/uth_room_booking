import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/core/router/app_router.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/technician/controllers/maintenance_proposal_controller.dart';
import 'package:uth_room_booking/features/technician/data/maintenance_proposal_store.dart';
import 'package:uth_room_booking/features/technician/data/technician_incident_store.dart';
import 'package:uth_room_booking/features/technician/models/maintenance_proposal.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';
import 'package:uth_room_booking/features/technician/presentation/maintenance_proposals_page.dart';
import 'package:uth_room_booking/features/technician/presentation/technician_assets_page.dart';
import 'package:uth_room_booking/features/technician/presentation/technician_work_view.dart';
import 'package:uth_room_booking/features/technician/widgets/technician_task_card.dart';
import 'package:uth_room_booking/shared/layouts/main_shell.dart';
import 'package:uth_room_booking/shared/widgets/empty_state_card.dart';

import 'fixtures/shell_initial_data.dart';
import 'support/widget_test_helpers.dart';

void main() {
  testWidgets(
    'Thông báo tạo sự cố cũ chỉ nằm trong hộp thư, việc chờ nhận lấy từ danh sách hiện tại',
    (tester) async {
      await useMobileScreen(tester);
      const notice = (
        id: 42,
        icon: Icons.event_note_outlined,
        title: 'Có báo cáo sự cố mới',
        message: 'Báo cáo “Máy tính” đang chờ tiếp nhận.',
        metadata: '18/12',
        age: '',
      );
      Future<void> showHome(List<TechnicianTask> jobs) async {
        await tester.pumpWidget(
          MaterialApp(
            onGenerateRoute: AppRouter.onGenerateRoute,
            home: MainShell(
              name: 'Kỹ thuật viên',
              id: 'KT01',
              role: UserRole.technician,
              initialData: ShellInitialData(
                notices: const [notice],
                jobs: () => jobs,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await showHome([]);
      expect(find.text('Chưa có việc cần chú ý'), findsOneWidget);
      expect(find.text(notice.title), findsNothing);
      expect(find.text('Chưa có thông báo'), findsNothing);
      await tester.tap(find.byTooltip('Thông báo'));
      await tester.pumpAndSettle();
      expect(find.text(notice.title), findsOneWidget);
      await unmountApp(tester);
      await showHome([
        TechnicianTask(
          title: 'Máy tính',
          location: 'H003',
          description: 'Mất nguồn',
          reporter: 'Sinh viên',
          scheduledAt: null,
        ),
      ]);
      expect(find.text('Chưa có việc cần chú ý'), findsNothing);
      expect(find.text('1 sự cố đang chờ'), findsOneWidget);
      expect(find.text('H003 · Chờ nhận'), findsOneWidget);
      expect(find.text(notice.title), findsNothing);
      await unmountApp(tester);
    },
  );

  testWidgets('UTH AI kỹ thuật viên tra cứu công việc đang xử lý', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          initialData: testInitialData(UserRole.technician),
          name: 'Nguyễn Văn An',
          id: 'KT001',
          role: UserRole.technician,
        ),
      ),
    );
    await tester.tap(find.byTooltip('Mở UTH AI'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Trợ lý UTH Lab'), findsOneWidget);
    expect(find.text('Xin chào, An'), findsOneWidget);
    expect(find.text('Chiều nay phòng máy nào còn trống?'), findsNothing);
    expect(find.byTooltip('Thêm ảnh'), findsNothing);

    await tester.tap(find.text('Mình đang xử lý những việc nào?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('việc đang xử lý.'), findsOneWidget);
    expect(find.text('Xem chi tiết'), findsWidgets);
    expect(find.textContaining('Máy chiếu - H301'), findsOneWidget);
  });

  test('đề xuất dùng ID của thiết bị đã chọn khi tên trùng nhau', () async {
    var inserts = 0;
    String? requestId;
    final client = SupabaseClient(
      'https://example.com',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final Object response;
        switch (request.url.pathSegments.last) {
          case 'rooms':
            expect(request.method, 'GET');
            response = [];
          case 'equipment':
            expect(request.method, 'GET');
            response = [
              {'id': 'first', 'name': 'Micro', 'location': 'H003'},
              {'id': 'second', 'name': 'Micro', 'location': 'H509'},
            ];
          case 'maintenance_proposals':
            if (request.method == 'GET') {
              expect(
                request.url.queryParameters['request_id'],
                'eq.$requestId',
              );
              response = [];
              break;
            }
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {
              'request_id': matches(RegExp(r'^[0-9a-f]{32}$')),
              'equipment_id': 'second',
              'reason': 'Mất tiếng',
            });
            final id = jsonDecode(request.body)['request_id'] as String;
            requestId ??= id;
            expect(id, requestId);
            if (++inserts == 1) throw TimeoutException('lost response');
            response = {
              'id': 'proposal',
              'equipment_id': 'second',
              'reason': 'Mất tiếng',
              'status': 'pending',
              'equipment': {'name': 'Micro', 'location': 'H509'},
            };
          default:
            fail('Yêu cầu không mong đợi: ${request.url.path}');
        }
        return http.Response(
          jsonEncode(response),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final catalog = await loadAssetCatalog(client);
    final store = MaintenanceProposalStore(client);
    final proposal = MaintenanceProposal(
      asset: catalog.equipment.last,
      reason: 'Mất tiếng',
    );
    await expectLater(store.submit(proposal), throwsA(isA<TimeoutException>()));
    final saved = await store.submit(proposal);
    expect(saved.asset.id, 'second');
    expect(inserts, 2);
  });

  testWidgets('phân biệt danh sách đang tải và danh sách trống', (
    tester,
  ) async {
    Future<void> showJobs({required bool loading}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TechnicianWorkView(
            jobs: const [],
            filter: null,
            loading: loading,
            onFilter: (_) {},
            onChanged: () {},
          ),
        ),
      ),
    );
    final emptyMessage = find.text('Không có công việc trong mục này');
    await showJobs(loading: true);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(emptyMessage, findsNothing);
    await showJobs(loading: false);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(emptyMessage, findsOneWidget);
    expect(find.byType(EmptyStateCard), findsOneWidget);
  });

  testWidgets(
    'trạng thái trống kỹ thuật viên đồng bộ ở trang chủ, đề xuất và tài sản',
    (tester) async {
      await useMobileScreen(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: MainShell(
            name: 'Kỹ thuật viên',
            id: 'KT01',
            role: UserRole.technician,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa có việc cần chú ý'), findsOneWidget);
      expect(find.text('Chưa có thông báo'), findsOneWidget);
      await tester.tap(find.text('Công việc'));
      await tester.pumpAndSettle();
      for (final label in ['Tất cả', 'Cần làm', 'Đang xử lý', 'Hoàn tất']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text('Không có công việc trong mục này'), findsOneWidget);
        expect(find.byType(EmptyStateCard), findsOneWidget);
      }
      await unmountApp(tester);
      final maintenance = MaintenanceProposalController();
      addTearDown(maintenance.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MaintenanceProposalsPage(controller: maintenance),
          ),
        ),
      );
      expect(find.text('Chưa có đề xuất trong mục này'), findsOneWidget);
      await tester.tap(find.text('Thiết bị'));
      await tester.pumpAndSettle();
      expect(find.byType(EmptyStateCard), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TechnicianAssetsPage(onAsset: (_) {})),
        ),
      );
      expect(find.text('Chưa có phòng máy'), findsOneWidget);
      expect(find.text('Chưa có thiết bị'), findsOneWidget);
      expect(find.byType(EmptyStateCard), findsNWidgets(2));
      await unmountApp(tester);
    },
  );

  testWidgets('Công việc giữ danh sách trong lúc thử kết nối lại', (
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
    final store = _TechnicianTestStore(client)
      ..loadJobs = () async => [
        TechnicianTask(
          title: 'Kiểm tra máy chiếu',
          location: 'H509',
          description: 'Màn hình tối',
          reporter: 'Sinh viên',
          scheduledAt: null,
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          initialData: testInitialData(UserRole.technician),
          name: 'Nguyễn Văn An',
          id: 'KT001',
          role: UserRole.technician,
          technicianIncidentStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();

    store.loadJobs = () async => throw http.ClientException('offline');
    await tester.tap(find.text('Công việc'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final offline = find.text('Mất kết nối mạng');
    final job = find.text('Kiểm tra máy chiếu');
    expect(offline, findsOneWidget);
    expect(job, findsOneWidget);

    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    expect(offline, findsNothing);
    await tester.tap(find.text('Công việc'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(offline, findsOneWidget);

    final pending = Completer<List<TechnicianTask>>();
    store.loadJobs = () => pending.future;
    final retry = find.widgetWithText(TextButton, 'Thử lại ngay');
    await tester.tap(retry);
    await tester.pump();
    expect(offline, findsOneWidget);
    expect(tester.widget<TextButton>(retry).onPressed, isNull);
    expect(job, findsOneWidget);

    pending.completeError(StateError('Không tải được dữ liệu'));
    await tester.pump();
    expect(find.text('Đã kết nối lại'), findsNothing);
    expect(find.text('Chưa tải được công việc'), findsOneWidget);
    expect(job, findsOneWidget);

    store.loadJobs = () async => [];
    await tester.tap(retry);
    await tester.pump();
    final success = find.text('Đã kết nối lại');
    expect(success, findsOneWidget);
    expect(find.text('Dữ liệu đã được đồng bộ'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(success, findsNothing);
    await unmountApp(tester);
  });

  testWidgets('kỹ thuật viên dùng thanh dưới riêng và tiếp nhận sự cố', (
    tester,
  ) async {
    await useMobileScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: MainShell(
          initialData: testInitialData(UserRole.technician),
          name: 'Trần Minh Khoa',
          id: 'KT-0217',
          role: UserRole.technician,
        ),
      ),
    );
    final navigation = find.byType(BottomNavigationBar);
    expect(
      tester
          .widget<BottomNavigationBar>(navigation)
          .items
          .map((item) => item.label),
      ['Trang chủ', 'Công việc', 'Cá nhân'],
    );
    await tester.tap(find.text('Phòng, thiết bị'));
    await tester.pumpAndSettle();
    expect(find.text('Phòng và thiết bị phụ trách'), findsOneWidget);
    expect(find.text('Hoạt động · 7'), findsOneWidget);
    expect(find.text('Bảo trì · 2'), findsOneWidget);
    expect(find.text('Có sự cố'), findsNothing);
    expect(tester.widget<BottomNavigationBar>(navigation).currentIndex, 0);
    await tester.tap(find.text('Phòng B2-304'));
    await tester.pumpAndSettle();
    expect(find.text('Lý do bảo trì'), findsOneWidget);
    expect(find.text('Phòng B2-304'), findsWidgets);
    await tester.enterText(
      find.byType(TextFormField),
      'Chuột hỏng, kho hết hàng thay thế',
    );
    expect(find.text('Thời gian dự kiến (tùy chọn)'), findsNothing);
    await tester.ensureVisible(find.text('Gửi đề xuất'));
    await tester.tap(find.text('Gửi đề xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Chuột hỏng, kho hết hàng thay thế'), findsOneWidget);
    expect(find.text('Xem chi tiết'), findsNothing);
    await tester.tap(find.text('Chuột hỏng, kho hết hàng thay thế'));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết đề xuất'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Chờ duyệt'), findsOneWidget);
    await tester.tap(find.text('Hủy đề xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Đã hủy'), findsOneWidget);
    expect(tester.widget<BottomNavigationBar>(navigation).currentIndex, 0);
    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    expect(find.text('Chuột hỏng, kho hết hàng thay thế'), findsNothing);
    expect(find.text('Từ chối'), findsOneWidget);
    await tester.tap(find.text('Tạo đề xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn thiết bị'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Chọn thiết bị'), findsNothing);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Phòng và thiết bị phụ trách'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp nhận sự cố'));
    await tester.pumpAndSettle();
    expect(tester.widget<BottomNavigationBar>(navigation).currentIndex, 1);
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(TechnicianTaskCard, 'Máy chiếu - H203'),
        matching: find.text('Chi tiết'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết công việc'), findsOneWidget);
    await tester.tap(find.text('Nhận việc'));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết công việc'), findsNothing);
    expect(tester.widget<BottomNavigationBar>(navigation).currentIndex, 1);
    expect(find.text('Máy chiếu - H203'), findsNothing);

    await tester.tap(find.text('Đang xử lý').first);
    await tester.pumpAndSettle();
    final details = find.descendant(
      of: find.widgetWithText(TechnicianTaskCard, 'Máy chiếu - H203'),
      matching: find.text('Chi tiết'),
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.scrollUntilVisible(details.hitTestable(), 180);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.text('Trạng thái: Đang xử lý'), findsOneWidget);
    await tester.tap(find.text('Hoàn tất công việc'));
    await tester.pumpAndSettle();
    expect(find.text('Trạng thái: Đã hoàn tất'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Máy chiếu - H203'), findsNothing);

    await tester.scrollUntilVisible(
      find.byIcon(Icons.local_fire_department_outlined),
      -180,
    );
    await tester.tap(find.byIcon(Icons.local_fire_department_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Máy chiếu - H302'), findsOneWidget);
    expect(find.text('Máy chiếu - H203'), findsNothing);

    await tester.tap(find.text('Hoàn tất').first);
    await tester.pumpAndSettle();
    expect(find.text('Máy chiếu - H203'), findsOneWidget);

    expect(find.text('Lịch sử dụng'), findsNothing);
    await tester.tap(find.byTooltip('Thông báo'));
    await tester.pumpAndSettle();
    expect(find.text('Sự cố mới cần tiếp nhận'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<BottomNavigationBar>(navigation).currentIndex, 1);
    await tester.tap(find.text('Cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('MSNV: KT-0217'), findsOneWidget);
    expect(find.text('Mã nhân viên'), findsOneWidget);
    expect(find.text('Khoa'), findsNothing);
  });
}

class _TechnicianTestStore extends TechnicianIncidentStore {
  _TechnicianTestStore(this.client) : super(client);

  final SupabaseClient client;
  late Future<List<TechnicianTask>> Function() loadJobs;

  @override
  Future<List<TechnicianTask>> jobs() => loadJobs();

  @override
  ForegroundRealtimeRefresh watchChanges(
    Future<void> Function() refresh, {
    required bool Function() isVisible,
  }) => ForegroundRealtimeRefresh(
    client,
    'test-technician',
    refresh: refresh,
    fallbackInterval: const Duration(seconds: 5),
    pollWhen: isVisible,
  );
}
