import 'dart:async';

import "package:flutter/material.dart";
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_connection_cubit.dart';
import 'package:uth_room_booking/core/platform/app_permissions.dart';
import 'package:uth_room_booking/core/router/app_route.dart';

import "package:uth_room_booking/shared/layouts/bottom_navigation_bar.dart";
import "package:uth_room_booking/shared/layouts/header.dart";
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/data/availability_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/booking_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_history_store.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_activity_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_help_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/technician_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/uth_campus_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/presentation/chat_screen.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_avatar.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/group_invite_cubit.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/controllers/group_booking_session.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/presentation/schedule_view.dart';
import 'package:uth_room_booking/features/booking/widgets/group_join_sheet.dart';
import 'package:uth_room_booking/features/home/presentation/home_dashboard.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/incident_report/presentation/incident_report_view.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_connection.dart';
import 'package:uth_room_booking/features/notifications/data/notice_store.dart';
import 'package:uth_room_booking/features/notifications/models/app_notice.dart';
import 'package:uth_room_booking/features/profile/data/profile_avatar_storage.dart';
import 'package:uth_room_booking/features/profile/data/profile_contact_store.dart';
import 'package:uth_room_booking/features/profile/presentation/profile_avatar_controller.dart';
import 'package:uth_room_booking/features/profile/presentation/profile_view.dart';
import 'package:uth_room_booking/features/technician/controllers/maintenance_proposal_controller.dart';
import 'package:uth_room_booking/features/technician/controllers/technician_work_controller.dart';
import 'package:uth_room_booking/features/technician/data/incident_queue.dart';
import 'package:uth_room_booking/features/technician/data/technician_incident_store.dart';
import 'package:uth_room_booking/features/technician/models/maintenance_proposal.dart';
import 'package:uth_room_booking/features/technician/models/task_filter.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';
import 'package:uth_room_booking/features/technician/presentation/technician_home_content.dart';
import 'package:uth_room_booking/features/technician/presentation/technician_work_view.dart';
import 'package:uth_room_booking/features/technician/widgets/maintenance_proposal_dialog.dart';
import 'package:uth_room_booking/features/technician/widgets/task_details.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

enum _ShellTab {
  home(
    'Trang chủ',
    Icons.home_outlined,
    activeIcon: Icons.home,
    extendsHeader: true,
  ),
  schedule(
    'Lịch',
    Icons.calendar_month_outlined,
    activeIcon: Icons.calendar_month,
    extendsHeader: true,
  ),
  reports('Báo cáo', Icons.assignment_outlined, activeIcon: Icons.assignment),
  profile('Cá nhân', Icons.person_outline, activeIcon: Icons.person),
  work(
    'Công việc',
    Icons.checklist_outlined,
    activeIcon: Icons.checklist,
    extendsHeader: true,
  );

  const _ShellTab(
    this.label,
    this.icon, {
    this.activeIcon,
    this.extendsHeader = false,
  });

  final String label;
  final IconData icon;
  final IconData? activeIcon;
  final bool extendsHeader;

  BottomNavigationBarItem get item => BottomNavigationBarItem(
    label: label,
    icon: Icon(icon),
    activeIcon: Icon(activeIcon ?? icon),
  );
}

/// Optional preloaded session snapshots supplied by callers without a remote store.
class ShellInitialData {
  const ShellInitialData({
    this.catalog,
    this.reportCatalog,
    this.courses = const [],
    this.bookings,
    this.notices = const [],
    this.jobs,
    this.proposals = const [],
    this.availableRooms,
    this.localChat,
    this.createLocalGroupSession,
  });
  final AssetCatalog? catalog;
  final AssetCatalog? reportCatalog;
  final List<CourseSection> courses;
  final List<Booking> Function(DateTime, UserRole)? bookings;
  final List<AppNotice> notices;
  final List<TechnicianTask> Function()? jobs;
  final List<MaintenanceProposal> proposals;
  final int? availableRooms;
  final ChatRepository Function(BookingChatRepository)? localChat;
  final GroupBookingSession Function(BookingController)?
  createLocalGroupSession;
}

class MainShell extends StatefulWidget {
  final ShellInitialData initialData;
  final String name;
  final String id;
  final UserRole role;
  final IncidentQueue? incidentQueue;
  final IncidentReportStore? incidentStore;
  final Future<void> Function()? onSignOut;
  final String? accountEmail;
  final String? faculty;
  final ProfileAvatarStorage? avatarStorage;
  final ProfileContactStore? contactStore;
  final Future<AssetCatalog> Function()? loadCatalog;
  final ShellCatalogController? catalogController;
  final BookingStore? bookingStore;
  final NoticeStore? noticeStore;
  final TechnicianIncidentStore? technicianIncidentStore;
  final MaintenanceProposalController? maintenanceController;
  final ChatRepository Function(ChatRepository)? connectChat;
  final ChatHistoryStore? chatHistoryStore;

  const MainShell({
    super.key,
    required this.name,
    required this.id,
    this.role = UserRole.student,
    this.initialData = const ShellInitialData(),
    this.incidentQueue,
    this.incidentStore,
    this.onSignOut,
    this.accountEmail,
    this.faculty,
    this.avatarStorage,
    this.contactStore,
    this.loadCatalog,
    this.catalogController,
    this.bookingStore,
    this.noticeStore,
    this.technicianIncidentStore,
    this.maintenanceController,
    this.connectChat,
    this.chatHistoryStore,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  _ShellTab _selectedTab = _ShellTab.home;
  ({
    BookingCategory category,
    int sequence,
    BookingSlot? slot,
    int? studentCount,
    String? courseCode,
  })?
  _bookingCategoryRequest;
  final _readNotices = <int>{};
  final _savedNotices = <int>{};
  ChatController? _chat;
  late final _avatar = ProfileAvatarController(widget.avatarStorage);
  late final _assetCatalog =
      widget.catalogController ??
      ShellCatalogController(
        load: widget.loadCatalog,
        initialCatalog: widget.loadCatalog == null
            ? widget.initialData.catalog
            : null,
      );

  @override
  void initState() {
    super.initState();
    final invites = context.read<GroupInviteCubit?>();
    if (invites != null) {
      _inviteSubscription = invites.stream.listen(
        (_) => _handleInvite(invites),
      );
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _handleInvite(invites),
      );
    }
    if (!_isTechnician && widget.bookingStore != null) {
      _assetCatalog.watchRooms(widget.bookingStore!);
      _refreshHomeBookings();
    }
    if (_isTechnician) {
      _workController.start(
        onAssetsChanged: () {
          if (_assetsVisible) _assetCatalog.invalidate();
        },
        isWorkVisible: () =>
            ModalRoute.isCurrentOf(context) == true &&
            ((_selectedTab == _ShellTab.home && !_maintenanceVisible) ||
                _selectedTab == _ShellTab.work),
      );
    }
    widget.noticeStore?.start();
    if (widget.noticeStore != null && NoticeStore.supportsPush) {
      AppPermissions.onNoticeTap(
        _handleNoticeTap,
        onTokenChanged: widget.noticeStore!.tokenChanged,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleNoticeTap();
      });
    }
  }

  StreamSubscription<String?>? _inviteSubscription;
  bool _inviteOpen = false;

  Future<void> _handleInvite(GroupInviteCubit invites) async {
    if (!mounted || _inviteOpen || invites.state == null) return;
    if (widget.role != UserRole.student || !_bookings.liveGroups) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã giữ lời mời tạm thời. Hãy đăng nhập tài khoản sinh viên.',
          ),
        ),
      );
      return;
    }
    _inviteOpen = true;
    try {
      while (mounted && invites.state != null) {
        final invite = invites.state!;
        await showGroupJoinSheet(
          context,
          initialCode: invite,
          preview: _bookings.previewStudentGroup,
          bookings: _bookings,
          join: _bookings.joinStudentGroup,
        );
        if (mounted && invites.state == invite) invites.consume();
      }
    } finally {
      _inviteOpen = false;
    }
  }

  Future<void> _handleNoticeTap() async {
    final noticeId = await AppPermissions.takeNoticeId();
    if (mounted && noticeId != null) {
      await _openNotifications(noticeId: noticeId);
    }
  }

  @override
  void dispose() {
    _inviteSubscription?.cancel();
    _chat?.close();
    _avatar.close();
    if (widget.catalogController == null) _assetCatalog.close();
    if (_isTechnician) {
      _workController.close();
      _maintenance.close();
    } else {
      _bookings.close();
    }
    if (widget.noticeStore != null && NoticeStore.supportsPush) {
      AppPermissions.onNoticeTap(null);
    }
    widget.noticeStore?.close();
    super.dispose();
  }

  late final _incidentQueue = widget.incidentQueue;
  late final _workController = TechnicianWorkController(
    store: widget.technicianIncidentStore,
    queue: _incidentQueue,
    initialJobs: widget.initialData.jobs?.call() ?? const [],
  );

  TaskFilter? _workFilter = TaskFilter.pending;
  bool _showTechnicianAssets = false;
  late final _maintenance =
      widget.maintenanceController ??
      MaintenanceProposalController(
        initialProposals: widget.initialData.proposals,
      );

  bool _showMaintenance = false;
  BookingAsset? _maintenanceAsset;

  bool get _maintenanceVisible =>
      _selectedTab == _ShellTab.home && _showMaintenance;

  void _openMaintenance({BookingAsset? asset}) => setState(() {
    _maintenanceAsset = asset;
    _showMaintenance = true;
  });

  void _closeMaintenance() => setState(() => _showMaintenance = false);

  bool get _assetsVisible =>
      _selectedTab == _ShellTab.home && _showTechnicianAssets;

  void _setTechnicianAssets(bool value) {
    if (value && _assetCatalog.state.catalog != null) _assetCatalog.reload();
    setState(() => _showTechnicianAssets = value);
  }

  void _workChanged(TechnicianWorkState work) {
    if (_workFilter == TaskFilter.urgent &&
        !work.jobs.any(TaskFilter.urgent.matches)) {
      setState(() => _workFilter = null);
    }
  }

  bool get _isTechnician => widget.role == UserRole.technician;
  List<AppNotice> get _notices =>
      widget.noticeStore?.notices ?? widget.initialData.notices;

  void _openWork(TaskFilter? filter) {
    _workController.refresh();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _workFilter = filter;
      _selectedTab = _ShellTab.work;
    });
  }

  Future<void> _openNotifications({int? noticeId}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final store = widget.noticeStore;
    store?.refresh();
    await Navigator.of(context).pushNamed<void>(
      AppRoute.notifications,
      arguments: (
        read: store?.read ?? _readNotices,
        saved: store?.saved ?? _savedNotices,
        notices: _notices,
        store: store,
        bookingStore: widget.bookingStore,
        incidentStore: _isTechnician ? null : widget.incidentStore,
        technicianStore: widget.technicianIncidentStore,
        maintenanceController: _isTechnician ? _maintenance : null,
        initialNoticeId: noticeId,
      ),
    );
    if (mounted && store == null) setState(() {});
  }

  void _selectTab(
    _ShellTab tab, {
    BookingCategory? bookingCategory,
    BookingSlot? slot,
    int? studentCount,
    String? courseCode,
  }) {
    if (tab == _ShellTab.work) _workController.refresh();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selectedTab = tab;
      if (bookingCategory != null) {
        _bookingCategoryRequest = (
          category: bookingCategory,
          sequence: (_bookingCategoryRequest?.sequence ?? 0) + 1,
          slot: slot,
          studentCount: studentCount,
          courseCode: courseCode,
        );
      }
      _showTechnicianAssets = false;
      _showMaintenance = false;
    });
  }

  void _backWithinShell() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_maintenanceVisible) {
      _closeMaintenance();
    } else if (_assetsVisible) {
      _setTechnicianAssets(false);
    } else {
      _selectTab(_ShellTab.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = _buildWithAvatar();
    final connection = context.read<AppConnectionCubit?>();
    if (connection == null) return shell;
    return BlocListener<AppConnectionCubit, bool?>(
      bloc: connection,
      listenWhen: (previous, current) => previous == false && current == true,
      listener: (_, _) {
        _assetCatalog.invalidate();
        if (_isTechnician) {
          _workController.refresh();
        } else if (_selectedTab != _ShellTab.schedule) {
          _refreshHomeBookings();
        }
        widget.noticeStore?.refresh();
      },
      child: shell,
    );
  }

  Widget _buildWithAvatar() =>
      BlocBuilder<ProfileAvatarController, ProfileAvatarState>(
        bloc: _avatar,
        builder: (context, avatar) => _isTechnician
            ? BlocConsumer<TechnicianWorkController, TechnicianWorkState>(
                bloc: _workController,
                listener: (_, work) => _workChanged(work),
                builder: (_, _) => _buildShell(avatar),
              )
            : BlocBuilder<BookingController, BookingState>(
                bloc: _bookings,
                builder: (_, _) => _buildShell(avatar),
              ),
      );

  Widget _buildShell(ProfileAvatarState avatar) {
    final store = widget.noticeStore;
    return store == null
        ? _buildTabs(avatar)
        : BlocBuilder<NoticeStore, NoticeInboxState>(
            bloc: store,
            builder: (_, _) => _buildTabs(avatar),
          );
  }

  Widget _buildTabs(ProfileAvatarState avatar) {
    final tabs = _isTechnician
        ? const [_ShellTab.home, _ShellTab.work, _ShellTab.profile]
        : const [
            _ShellTab.home,
            _ShellTab.schedule,
            _ShellTab.reports,
            _ShellTab.profile,
          ];
    final selectedIndex = tabs.indexOf(_selectedTab);
    final canGoBackWithinShell =
        _selectedTab != _ShellTab.home || _assetsVisible || _maintenanceVisible;
    final shell = PopScope<void>(
      canPop: !canGoBackWithinShell,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canGoBackWithinShell) _backWithinShell();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: MyHeader(
          greeting: switch (widget.role) {
            UserRole.student => 'Xin chào, Sinh viên',
            UserRole.teacher => 'Xin chào, Giảng viên',
            UserRole.technician => 'Xin chào, Nhân viên kỹ thuật',
          },
          continueIntoBody:
              _selectedTab.extendsHeader &&
              !_assetsVisible &&
              !_maintenanceVisible,
          avatar: avatar.image,
          onAvatarTap:
              _selectedTab == _ShellTab.profile && widget.avatarStorage != null
              ? () => _avatar.change(context)
              : null,
          avatarBusy: _selectedTab == _ShellTab.profile && avatar.saving,
          onBellTap: _openNotifications,
          hasUnreadNotifications: _notices.any(
            (notice) =>
                !(widget.noticeStore?.read ?? _readNotices).contains(notice.id),
          ),
          name: widget.name,
          id: widget.id,
          idLabel: switch (widget.role) {
            UserRole.student => 'MSSV',
            UserRole.teacher => 'MSGV',
            UserRole.technician => 'MSNV',
          },
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: IndexedStack(
            index: selectedIndex,
            children: [
              for (final tab in tabs)
                switch (tab) {
                  _ShellTab.home =>
                    _isTechnician
                        ? _buildTechnicianHome()
                        : _buildHomeContent(),
                  _ShellTab.work => TechnicianWorkView(
                    jobs: _workController.jobs,
                    filter: _workFilter,
                    onFilter: (filter) => setState(() => _workFilter = filter),
                    onChanged: _workController.taskChanged,
                    loading: _workController.loading,
                    refreshing: _workController.refreshing,
                    active: _selectedTab == _ShellTab.work,
                    loadFailure: _workController.loadFailure,
                    onRefresh: widget.technicianIncidentStore == null
                        ? null
                        : _workController.refresh,
                  ),
                  _ShellTab.schedule => _assetCatalog.content(
                    _buildSchedule,
                    wrapUnavailable: (child) =>
                        _bookingCategoryRequest?.category ==
                            BookingCategory.mine
                        ? _buildSchedule(null, catalogUnavailable: child)
                        : child,
                  ),
                  _ShellTab.reports => _assetCatalog.content(
                    (catalog) => IncidentReportView.fromCatalog(
                      catalog: widget.loadCatalog == null
                          ? widget.initialData.reportCatalog ?? catalog
                          : catalog,
                      avatar: avatar.image,
                      name: widget.name,
                      id: widget.id,
                      role: widget.role,
                      queue: _incidentQueue,
                      store: widget.incidentStore,
                      loadCourses:
                          widget.bookingStore?.courses ??
                          () async => widget.initialData.courses,
                      draft: _reportDraft,
                      onDraftSubmitted: () =>
                          setState(() => _reportDraft = null),
                      active: _selectedTab == _ShellTab.reports,
                    ),
                    wrapUnavailable: (child) => IncidentReportConnection(
                      active: _selectedTab == _ShellTab.reports,
                      canEdit: false,
                      onReconnect: _assetCatalog.reload,
                      builder: (_) => child,
                    ),
                  ),
                  _ShellTab.profile => ProfileView(
                    id: widget.id,
                    role: widget.role,
                    onSignOut: widget.onSignOut == null
                        ? null
                        : () async {
                            try {
                              await widget.noticeStore?.unregisterPush();
                            } catch (_) {
                              // The server also checks that the session is active.
                            }
                            await widget.onSignOut!();
                          },
                    noticeStore: widget.noticeStore,
                    accountEmail: widget.accountEmail,
                    faculty: widget.faculty,
                    contactStore: widget.contactStore,
                  ),
                },
            ],
          ),
        ),
        floatingActionButton:
            _selectedTab == _ShellTab.home &&
                !_assetsVisible &&
                !_maintenanceVisible
            ? ChatLauncher(onPressed: _openChat)
            : null,
        bottomNavigationBar: AppBottomNavigationBar(
          items: [for (final tab in tabs) tab.item],
          currentIndex: selectedIndex,
          onTap: (index) => _selectTab(tabs[index]),
        ),
      ),
    );
    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: shell,
        ),
      ),
    );
  }

  Widget _buildTechnicianHome() => TechnicianHomeContent(
    work: _workController.state,
    notices: _notices,
    catalog: _assetCatalog,
    refreshCatalog: widget.loadCatalog != null,
    showAssets: _showTechnicianAssets,
    showMaintenance: _showMaintenance,
    maintenance: _maintenance,
    maintenanceAsset: _maintenanceAsset,
    onWork: _openWork,
    onNotifications: _openNotifications,
    onAssets: () => _setTechnicianAssets(true),
    onMaintenance: _openMaintenance,
  );

  late final _bookings = _createBookingController();

  BookingController _createBookingController() {
    final today = DateUtils.dateOnly(
      widget.bookingStore == null ? DateTime.now() : BookingStore.campusNow,
    );
    return BookingController(
      today: today,
      role: widget.role,
      store: widget.bookingStore,
      initialBookings: widget.bookingStore == null
          ? widget.initialData.bookings?.call(today, widget.role) ?? []
          : [],
      initialCatalog: widget.loadCatalog == null
          ? widget.initialData.catalog
          : null,
      initialCourses: widget.initialData.courses,
    );
  }

  Future<void> _refreshHomeBookings() async {
    try {
      await _bookings.refreshHistory();
    } catch (_) {
      // Keep the last successful count available for the next refresh.
    }
  }

  Future<void> _refreshHome() async {
    await Future.wait([
      _refreshHomeBookings(),
      if (widget.noticeStore case final store?) store.refresh(),
    ]);
  }

  IncidentReportDraft? _reportDraft;

  Future<void> _openChat() async {
    final chat = _chat ??= _createChatController();
    final destination = await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (chatContext) => BlocProvider.value(
          value: _assetCatalog,
          child: ChatScreen(
            name: widget.name,
            onOpenJob: _isTechnician
                ? (job) async {
                    await showTaskDetails(
                      chatContext,
                      job,
                      _workController.taskChanged,
                    );
                  }
                : null,
            onProposeEquipment: _isTechnician
                ? () async {
                    final catalog =
                        _assetCatalog.state.catalog ??
                        await _assetCatalog.reload();
                    if (!chatContext.mounted) return;
                    if (catalog == null || catalog.equipment.isEmpty) {
                      ScaffoldMessenger.of(chatContext).showSnackBar(
                        const SnackBar(
                          content: Text('Chưa có thiết bị để đề xuất.'),
                        ),
                      );
                      return;
                    }
                    await showMaintenanceProposalDialog(
                      chatContext,
                      _maintenance,
                      rooms: false,
                      assets: catalog.equipment,
                    );
                  }
                : null,
            controller: chat,
            isTechnician: _isTechnician,
            live: widget.connectChat != null,
            incidentStore: _isTechnician ? null : widget.incidentStore,
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (destination case final ChatAvailabilitySlot choice) {
      _selectTab(
        _ShellTab.schedule,
        bookingCategory: choice.isEquipment
            ? BookingCategory.equipment
            : BookingCategory.rooms,
        slot: choice.slot,
        studentCount: choice.studentCount,
        courseCode: choice.courseCode,
      );
    }
    if (destination == ChatDestination.schedule) _openMySchedule();
    if (destination == ChatDestination.rooms) {
      _selectTab(_ShellTab.schedule, bookingCategory: BookingCategory.rooms);
    }
    if (destination case final IncidentReportDraft draft) {
      _reportDraft = draft;
      _selectTab(_ShellTab.reports);
    }
    if (destination == ChatDestination.reports) _selectTab(_ShellTab.reports);
    if (destination == ChatDestination.notices) await _openNotifications();
    if (destination == ChatDestination.maintenance && _isTechnician) {
      _selectTab(_ShellTab.home);
      _openMaintenance();
    }
  }

  ChatController _createChatController() {
    final local = _isTechnician
        ? TechnicianChatRepository(
            loadJobs:
                widget.technicianIncidentStore?.jobs ??
                () async => _workController.jobs,
          )
        : BookingChatRepository(
            loadSchedule: _bookings.answerScheduleQuestion,
            loadHistory: _bookings.bookingHistory,
            loadBookingForSlot: _bookings.findBookingForSlot,
            loadScheduleForDate: (date) => _bookings.answerScheduleQuestion(
              ScheduleQuestion.today,
              date: date,
            ),
          );
    final effectiveLocal =
        local is BookingChatRepository &&
            widget.connectChat == null &&
            widget.bookingStore == null
        ? widget.initialData.localChat?.call(local) ?? local
        : local;
    final catalogLoader = widget.loadCatalog;
    final withCampus = UthCampusChatRepository(
      !_isTechnician && _bookings.store != null && catalogLoader != null
          ? AvailabilityChatRepository(effectiveLocal, _bookings, () async {
              final catalog = await _assetCatalog.reload();
              if (catalog == null) throw StateError('Catalog unavailable');
              return catalog;
            })
          : effectiveLocal,
    );
    final withHelp = LabHelpChatRepository(
      withCampus,
      widget.role,
      incidents: widget.incidentStore,
      bookings: _bookings,
    );
    return ChatController(
      LabActivityChatRepository(
        widget.connectChat?.call(withHelp) ?? withHelp,
        widget.role,
        notices: widget.noticeStore,
        maintenance: widget.maintenanceController,
      ),
      historyStore: widget.chatHistoryStore,
    );
  }

  void _openMySchedule() =>
      _selectTab(_ShellTab.schedule, bookingCategory: BookingCategory.mine);

  Widget _buildSchedule(AssetCatalog? catalog, {Widget? catalogUnavailable}) =>
      ScheduleView(
        catalogController: _assetCatalog,
        bookings: _bookings,
        noticeAccountId: widget.id,
        createLocalGroupSession: widget.bookingStore == null
            ? widget.initialData.createLocalGroupSession
            : null,
        categoryRequest: _bookingCategoryRequest,
        catalog: catalog,
        catalogUnavailable: catalogUnavailable,
        refreshCatalog: _assetCatalog.reload,
        active: _selectedTab == _ShellTab.schedule,
      );

  Widget _buildHomeContent() => HomeDashboard(
    bookings: _bookings,
    onNotifications: _openNotifications,
    onRefresh: widget.bookingStore == null && widget.noticeStore == null
        ? null
        : _refreshHome,
    notices: _notices,
    availableRooms: widget.loadCatalog == null
        ? widget.initialData.availableRooms
        : null,
    onRooms: () =>
        _selectTab(_ShellTab.schedule, bookingCategory: BookingCategory.rooms),
    onEquipment: () => _selectTab(
      _ShellTab.schedule,
      bookingCategory: BookingCategory.equipment,
    ),
    onSchedule: _openMySchedule,
  );
}
