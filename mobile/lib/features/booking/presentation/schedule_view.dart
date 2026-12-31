import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_connection_cubit.dart';
import 'package:uth_room_booking/core/network/connection_failure.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/controllers/group_booking_session.dart';
import 'package:uth_room_booking/features/booking/controllers/schedule_refresh_cubit.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/data/group_booking_errors.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_action_dialogs.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_asset_list.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_calendar.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_category_tabs.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_checkin_sheet.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_hint.dart';
import 'package:uth_room_booking/features/booking/widgets/group_join_sheet.dart';
import 'package:uth_room_booking/features/booking/widgets/my_bookings_section.dart';
import 'package:uth_room_booking/shared/widgets/connection_status_notice.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

enum BookingCategory { rooms, equipment, mine }

class ScheduleView extends StatefulWidget {
  const ScheduleView({
    super.key,
    required this.bookings,
    this.categoryRequest,
    this.catalog,
    this.catalogController,
    this.catalogUnavailable,
    this.refreshCatalog,
    this.active = true,
    this.noticeAccountId,
    this.createLocalGroupSession,
  });

  final BookingController bookings;
  final ({
    BookingCategory category,
    int sequence,
    BookingSlot? slot,
    int? studentCount,
    String? courseCode,
  })?
  categoryRequest;
  final AssetCatalog? catalog;
  final ShellCatalogController? catalogController;
  final Widget? catalogUnavailable;
  final Future<AssetCatalog?> Function()? refreshCatalog;
  final bool active;
  final String? noticeAccountId;
  final GroupBookingSession Function(BookingController)?
  createLocalGroupSession;

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  final _refreshState = ScheduleRefreshCubit();
  final _scroll = ScrollController();
  late GroupBookingSession? _localGroups = widget.createLocalGroupSession?.call(
    _bookings,
  );
  bool get _groupPreview =>
      _localGroups != null &&
      _bookings.store == null &&
      _bookings.role == UserRole.student;
  GroupInvitation? _linkedGroup;
  String? _linkedRoomId;
  bool _groupSheetOpen = false;
  BookingController get _bookings => widget.bookings;
  DateTime get _today => _bookings.store == null
      ? _bookings.today
      : DateUtils.dateOnly(BookingStore.campusNow);

  bool get _isMine => _category == BookingCategory.mine;
  late DateTime _date = widget.categoryRequest?.slot?.date ?? _today;
  late BookingCategory _category =
      widget.categoryRequest?.category ?? BookingCategory.rooms;
  bool _showAllBookingDates = false;
  late int _slotIndex = widget.categoryRequest?.slot?.index ?? 0;
  bool get _busy => _isMine
      ? _refreshState.state.history.loading
      : _refreshState.state.slots.loading;
  DateTime? get _slotsDay => _refreshState.state.slots.date;
  bool _saving = false;
  Object? get _loadFailure => _isMine
      ? _refreshState.state.history.failure
      : _refreshState.state.slots.failure;
  bool get _loadFailed => _loadFailure != null;
  bool get _hasVisibleData =>
      _bookings.store == null ||
      (_isMine ? _bookings.hasHistory : _slotsDay == _date);
  ({String message, bool failed})? _feedback;
  Timer? _feedbackTimer;
  ForegroundRealtimeRefresh? _historyRealtime;
  ForegroundRealtimeRefresh? _slotsRealtime;
  bool _checkingNotice = false;
  int? _openedRequest;

  @override
  void initState() {
    super.initState();
    _watchChanges();
    if (widget.active && _bookings.store != null) _refresh();
    if (widget.active) _scheduleUsageNotice();
  }

  void _scheduleUsageNotice() {
    final account = widget.noticeAccountId;
    final role = _bookings.role;
    if (account == null || role == UserRole.technician || _checkingNotice) {
      return;
    }
    _checkingNotice = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        await BookingUsageNotice.showOnce(
          context,
          role: role.name,
          account: account,
          isActive: () => widget.active,
        );
      } finally {
        _checkingNotice = false;
        if (mounted) _openRequestedBooking();
      }
    });
  }

  @override
  void dispose() {
    _refreshState.close();
    _scroll.dispose();
    _localGroups?.close();
    _feedbackTimer?.cancel();
    _historyRealtime?.dispose();
    _slotsRealtime?.dispose();
    super.dispose();
  }

  void _watchChanges() {
    _historyRealtime?.dispose();
    final store = _bookings.store;
    final topic = store?.ownBookingsTopic;
    _historyRealtime = widget.active && topic != null
        ? store!.watchChanges(
            topic,
            () => _refreshHistory(silent: _bookings.hasHistory),
            isVisible: _canPoll,
          )
        : null;
    _watchSlots();
  }

  bool _canPoll() =>
      !_saving && (_groupSheetOpen || ModalRoute.isCurrentOf(context) == true);

  void _watchSlots() {
    _slotsRealtime?.dispose();
    _slotsRealtime = widget.active && !_isMine && widget.catalog != null
        ? _bookings.store?.watchChanges(
            BookingStore.slotsTopic(
              _date,
              isRoom: _category == BookingCategory.rooms,
            ),
            () => _refreshSlots(silent: _slotsDay == _date),
            isVisible: _canPoll,
          )
        : null;
  }

  Future<void> _refresh({bool reloadCatalog = false}) async {
    if (reloadCatalog && !_isMine) await widget.refreshCatalog?.call();
    if (!mounted) return;
    await Future.wait([
      _refreshHistory(silent: _bookings.hasHistory, checkConnection: _isMine),
      if (!_isMine) _refreshSlots(silent: _slotsDay == _date),
    ]);
    if (mounted) _openRequestedBooking();
  }

  Future<void> _refreshHistory({
    required bool silent,
    bool checkConnection = false,
  }) => _refreshState.history(
    _bookings,
    silent: silent,
    checkConnection: checkConnection,
  );

  Future<void> _refreshSlots({required bool silent}) {
    if (widget.catalog == null || _isMine) return Future.value();
    return _refreshState.slots(
      _bookings,
      _date,
      silent: silent,
      stillVisible: (date) => date == _date && !_isMine,
    );
  }

  @override
  void didUpdateWidget(covariant ScheduleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedSource = widget.bookings != oldWidget.bookings;
    if (changedSource) {
      _localGroups?.close();
      _localGroups = widget.createLocalGroupSession?.call(_bookings);
      _linkedGroup = null;
      _linkedRoomId = null;
    }
    final changedActivation = widget.active != oldWidget.active;
    final catalogLoaded = oldWidget.catalog == null && widget.catalog != null;
    if (widget.active && !oldWidget.active) _scheduleUsageNotice();
    final request = widget.categoryRequest;
    final changedCategory =
        request != null && request != oldWidget.categoryRequest;
    if (changedCategory) {
      _category = request.category;
      _linkedGroup = null;
      _linkedRoomId = null;
      if (request.slot case final slot?) {
        _date = slot.date;
        _slotIndex = slot.index;
        _showAllBookingDates = false;
      }
      _clearFeedback();
    }
    if (changedSource || changedActivation) {
      _watchChanges();
    } else if (changedCategory || catalogLoaded) {
      _watchSlots();
    }
    if (widget.active &&
        (changedSource ||
            changedActivation ||
            ((changedCategory || catalogLoaded) && request?.slot != null))) {
      _refresh();
    } else if (widget.active && changedCategory && _isMine) {
      _refreshHistory(silent: _bookings.hasHistory, checkConnection: true);
    } else if (widget.active && (changedCategory || catalogLoaded)) {
      _refreshSlots(silent: _slotsDay == _date);
    }
  }

  void _openRequestedBooking() {
    final request = widget.categoryRequest;
    final slot = request?.slot;
    final catalog = widget.catalog;
    if (request == null ||
        slot == null ||
        catalog == null ||
        _openedRequest == request.sequence ||
        !widget.active ||
        _checkingNotice ||
        _busy ||
        _loadFailed ||
        _refreshState.state.history.loading ||
        _refreshState.state.history.failure != null ||
        _slotsDay != slot.date ||
        _date != slot.date ||
        _slotIndex != slot.index ||
        _category != request.category) {
      return;
    }
    _openedRequest = request.sequence;
    final asset = _bookings
        .assetsFor(catalog, isRoom: request.category == BookingCategory.rooms)
        .where((asset) => asset.bookingKey == slot.asset)
        .firstOrNull;
    if (asset == null ||
        _bookings.hasStarted(slot.date, slot.index) ||
        _bookings.statusFor(slot.date, asset, slot.index) != SlotStatus.free ||
        (asset.capacity > 0 &&
            _bookings.hasStudentRoomBooking(slot.date, slot.index))) {
      _message('Ca đã chọn không còn trống. Bạn chọn ca khác nhé.');
      return;
    }
    _openBooking(
      asset,
      initialStudentCount: request.studentCount,
      courseCode: request.courseCode,
    );
  }

  void _chooseDate(DateTime date) {
    if (_saving || date == _date || _linkedGroup != null) return;
    setState(() {
      _date = date;
      _showAllBookingDates = false;
      _clearFeedback();
    });
    if (!_isMine) {
      _watchSlots();
      _refreshSlots(silent: false);
    }
  }

  Future<void> _openBooking(
    BookingAsset asset, {
    int? initialStudentCount,
    String? courseCode,
  }) async {
    if (_busy || _saving || _loadFailed) return;
    if (asset.capacity > 0 &&
        (_bookings.hasStudentRoomBooking(_date, _slotIndex) ||
            (_groupPreview && _localGroups!.holdsShift(_date, _slotIndex)))) {
      return;
    }
    final slot = (date: _date, asset: asset.bookingKey, index: _slotIndex);
    final live = _bookings.store != null;
    final liveGroup = _bookings.liveGroups && asset.capacity > 0;
    final loadRequirements =
        liveGroup ||
        (live && asset.capacity > 0 && _bookings.role == UserRole.teacher);
    _groupSheetOpen = liveGroup;
    final selection = await confirmBooking(
      context,
      catalogController: asset.capacity > 0 ? widget.catalogController : null,
      slot: slot,
      asset: asset,
      role: _bookings.role,
      courses: _bookings.initialCourses,
      initialStudentCount: initialStudentCount,
      courseCode: courseCode,
      demoGroups: _groupPreview && asset.capacity > 0 ? _localGroups! : null,
      liveBookings: loadRequirements ? _bookings : null,
      loadRequirements: loadRequirements,
      minimumStudents: liveGroup
          ? _bookings.groupSettings.minimumStudents
          : BookingController.minimumStudentCount,
      onViewMine: _showMine,
      onEquipment: () => _borrowFor(slot),
    );
    _groupSheetOpen = false;
    if (!mounted) return;
    if (liveGroup) {
      await _refresh();
      return;
    }
    if (selection == null) return;
    await _save(
      () async {
        if (_linkedRoomId != null && asset.capacity == 0) {
          await _bookings.submitLinkedEquipment(_linkedRoomId!, asset);
          return true;
        }
        final saved = await _bookings.submit(
          slot,
          asset,
          section: selection.section,
          studentCount: selection.studentCount,
        );
        if (saved &&
            _groupPreview &&
            asset.capacity == 0 &&
            _linkedGroup != null) {
          _localGroups!.linkLatestEquipment(_linkedGroup!);
        }
        return saved;
      },
      live ? 'Đã gửi · Chờ duyệt' : 'Đăng ký mẫu · Chờ duyệt',
      live
          ? 'Ca có thể đã có người đặt hoặc đã bắt đầu.'
          : 'Không thể đăng ký ca này.',
    );
  }

  void _scrollToTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _showMine() {
    if (!mounted) return;
    setState(() {
      _category = BookingCategory.mine;
      _linkedGroup = null;
      _linkedRoomId = null;
      _clearFeedback();
    });
    _scrollToTop();
    if (_bookings.liveGroups) _watchSlots();
  }

  StudentGroup? _groupForSlot(BookingSlot slot) {
    for (final index in _bookings.indicesFor(slot.date)) {
      final id = _bookings.savedBookingId(index);
      if (id != null && _bookings.bookingAt(index).slot == slot) {
        final group = _bookings.groupById(id);
        if (group != null && _bookings.canBorrow(group)) return group;
      }
    }
    return null;
  }

  void _borrowFor(BookingSlot slot) {
    final live = _bookings.liveGroups ? _groupForSlot(slot) : null;
    final group = live == null
        ? _localGroups?.groupAt(slot)
        : (
            slot: live.booking.slot,
            asset: live.booking.asset,
            code: live.details.inviteCode!,
            count: live.booking.studentCount!,
            joined: live.details.joinedCount,
            expiresAt: live.details.expiresAt!,
          );
    if (!mounted || group == null) return;
    setState(() {
      _linkedGroup = group;
      _linkedRoomId = live?.id;
      _category = BookingCategory.equipment;
      _date = slot.date;
      _slotIndex = slot.index;
      _clearFeedback();
    });
    _scrollToTop();
    if (_bookings.liveGroups) {
      _watchSlots();
      _refreshSlots(silent: false);
    }
  }

  Future<void> _reopenGroup(GroupInvitation group) async {
    await confirmBooking(
      context,
      slot: group.slot,
      asset: group.asset,
      role: _bookings.role,
      courses: const [],
      demoGroups: _localGroups!,
      resumingGroup: true,
      onViewMine: _showMine,
      onEquipment: () => _borrowFor(group.slot),
    );
  }

  Future<void> _reopenLiveGroup(StudentGroup group) async {
    _groupSheetOpen = true;
    await confirmBooking(
      context,
      slot: group.booking.slot,
      asset: group.booking.asset,
      role: _bookings.role,
      courses: const [],
      liveBookings: _bookings,
      liveGroupId: group.id,
      resumingGroup: true,
      onViewMine: _showMine,
      onEquipment: () => _borrowFor(group.booking.slot),
    );
    _groupSheetOpen = false;
    if (mounted) await _refresh();
  }

  List<int> _linkedEquipmentFor(int roomIndex) {
    final roomId = _bookings.savedBookingId(roomIndex);
    if (roomId == null) return [];
    final leader = _bookings.detailsAt(roomIndex)?.isLeader == true;
    return [
      for (final index in _bookings.indicesFor(null))
        if (_bookings.detailsAt(index)?.linkedRoomId == roomId &&
            (leader ||
                _bookings.bookingAt(index).status == BookingStatus.pending ||
                _bookings.bookingAt(index).status == BookingStatus.approved))
          index,
    ];
  }

  Future<void> _openCheckin(String id) async {
    _groupSheetOpen = true;
    await showBookingCheckinSheet(context, bookings: _bookings, bookingId: id);
    _groupSheetOpen = false;
  }

  Future<void> _joinGroup() async {
    await showGroupJoinSheet(
      context,
      bookings: _bookings.liveGroups ? _bookings : null,
      preview: _bookings.liveGroups ? _bookings.previewStudentGroup : null,
      join: _bookings.liveGroups
          ? (code) async {
              final id = await _bookings.joinStudentGroup(code);
              if (mounted) setState(() => _showAllBookingDates = true);
              return id;
            }
          : null,
    );
    if (mounted && _bookings.liveGroups) await _refresh();
  }

  bool _holdsRoomShift(int index) =>
      _bookings.hasStudentRoomBooking(_date, index) ||
      (_groupPreview && _localGroups!.holdsShift(_date, index));

  void _clearFeedback() {
    _feedbackTimer?.cancel();
    _feedback = null;
  }

  void _message(String message, {bool failed = true}) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = (message: message, failed: failed));
    _feedbackTimer = Timer(
      Duration(seconds: failed ? 4 : 2),
      () => setState(_clearFeedback),
    );
  }

  Future<void> _save(
    Future<bool> Function() operation,
    String success,
    String failure,
  ) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _clearFeedback();
    });
    try {
      final saved = await operation();
      if (mounted) _message(saved ? success : failure, failed: !saved);
    } catch (error) {
      if (mounted) {
        _message(_bookings.liveGroups ? bookingGroupError(error) : failure);
      }
    } finally {
      if (mounted) {
        if (_bookings.store != null) await _refresh();
        if (mounted) setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedule = _buildWithRefreshState();
    final connection = context.read<AppConnectionCubit?>();
    if (connection == null) return schedule;
    return BlocListener<AppConnectionCubit, bool?>(
      bloc: connection,
      listenWhen: (previous, current) => previous == false && current == true,
      listener: (_, _) {
        if (widget.active && !_saving) _refresh();
      },
      child: schedule,
    );
  }

  Widget _buildWithRefreshState() =>
      BlocBuilder<ScheduleRefreshCubit, ScheduleRefreshState>(
        bloc: _refreshState,
        builder: (_, _) => BlocBuilder<BookingController, BookingState>(
          bloc: _bookings,
          builder: (context, _) => _localGroups == null
              ? _buildSchedule(context)
              : BlocBuilder<GroupBookingSession, List<GroupInvitation>>(
                  bloc: _localGroups!,
                  builder: (context, _) => _buildSchedule(context),
                ),
        ),
      );

  Widget _buildSchedule(BuildContext context) {
    final online = context.select<AppConnectionCubit?, bool>(
      (connection) => connection?.state == true,
    );
    final isRoom = _category == BookingCategory.rooms;
    final assets = _isMine
        ? const <BookingAsset>[]
        : _bookings.assetsFor(widget.catalog, isRoom: isRoom);
    final bookingIndices = _isMine
        ? _bookings.indicesFor(
            _showAllBookingDates ? null : _date,
            cancelledLast: true,
            collectingFirst: _showAllBookingDates,
          )
        : const <int>[];
    final content = Stack(
      children: [
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 28,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: AppColors.appBarGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
          ),
        ),
        if (widget.catalogUnavailable case final unavailable? when !_isMine)
          unavailable
        else
          _refreshable(
            ListView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              children: [
                BookingCalendar(
                  date: _date,
                  today: _today,
                  hasApprovedSchedule: _bookings.hasApprovedSchedule,
                  onDateChanged: _chooseDate,
                  locked: _linkedGroup != null,
                ),
                const SizedBox(height: 12),
                _buildCategories(),
                if ((_busy && !_loadFailed) || _saving)
                  const LinearProgressIndicator(),
                if (online && isConnectionFailure(_loadFailure))
                  TextButton(
                    onPressed: _busy || _saving ? null : _refresh,
                    child: const Text('Chưa tải được lịch. Thử lại'),
                  ),
                if (_hasVisibleData && _isMine)
                  MyBookingsFilters(
                    showAllDates: _showAllBookingDates,
                    onShowAllDatesChanged: (value) =>
                        setState(() => _showAllBookingDates = value),
                    onJoinGroup: (_groupPreview || _bookings.liveGroups)
                        ? _joinGroup
                        : null,
                  ),
                if (_hasVisibleData && _isMine && _groupPreview) ...[
                  for (final group in _localGroups!.state)
                    if (group.joined < group.count &&
                        (_showAllBookingDates || group.slot.date == _date))
                      Card(
                        child: ListTile(
                          onTap: () => _reopenGroup(group),
                          leading: const Icon(
                            Icons.groups_outlined,
                            color: AppColors.primary,
                          ),
                          title: Text(group.asset.name),
                          subtitle: Text(
                            'Đang gom nhóm · ${group.joined}/${group.count} · Ca ${group.slot.index + 1}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      ),
                ],
                if (_hasVisibleData && _isMine)
                  ...buildMyBookingItems(
                    canJoinGroup: _groupPreview || _bookings.liveGroups,
                    indices: _bookings.liveGroups
                        ? bookingIndices
                              .where(
                                (index) =>
                                    _bookings.detailsAt(index)?.linkedRoomId ==
                                    null,
                              )
                              .toList()
                        : _groupPreview
                        ? bookingIndices
                              .where(
                                (index) =>
                                    _localGroups!.parentOf(index) == null,
                              )
                              .toList()
                        : bookingIndices,
                    canCancel: _bookings.liveGroups
                        ? (index) =>
                              _bookings.detailsAt(index)?.isLeader == true
                        : null,
                    canCancelAttached: _bookings.liveGroups
                        ? (index) =>
                              _bookings.detailsAt(index)?.isLeader == true &&
                              !_bookings.hasStarted(
                                _bookings.bookingAt(index).slot.date,
                                _bookings.bookingAt(index).slot.index,
                              )
                        : null,
                    onOpenGroup: _bookings.liveGroups
                        ? (index) {
                            final id = _bookings.savedBookingId(index);
                            final group = id == null
                                ? null
                                : _bookings.groupById(id);
                            return group != null &&
                                    group.booking.status ==
                                        BookingStatus.collectingMembers
                                ? () => _reopenLiveGroup(group)
                                : null;
                          }
                        : null,
                    onCancelAttached: (_groupPreview || _bookings.liveGroups)
                        ? (index) =>
                              _cancelBooking(index, confirmedInline: true)
                        : null,
                    attachedEquipment: _bookings.liveGroups
                        ? _linkedEquipmentFor
                        : _groupPreview
                        ? _localGroups!.equipmentFor
                        : null,
                    onBorrowAgain: _bookings.liveGroups
                        ? (index) {
                            final id = _bookings.savedBookingId(index);
                            final group = id == null
                                ? null
                                : _bookings.groupById(id);
                            return group != null && _bookings.canBorrow(group)
                                ? () => _borrowFor(group.booking.slot)
                                : null;
                          }
                        : _groupPreview
                        ? (roomIndex) {
                            final booking = _bookings.bookingAt(roomIndex);
                            return () => _borrowFor(booking.slot);
                          }
                        : null,
                    bookingAt: _bookings.bookingAt,
                    keyFor: (index) => _bookings.savedBookingId(index) ?? index,
                    showAllDates: _showAllBookingDates,
                    hasGroupBookings:
                        _groupPreview &&
                        _localGroups!.state.any(
                          (group) =>
                              group.joined < group.count &&
                              (_showAllBookingDates ||
                                  group.slot.date == _date),
                        ),
                    onCheckin: _bookings.liveGroups
                        ? (index) {
                            final booking = _bookings.bookingAt(index);
                            final details = _bookings.detailsAt(index);
                            final id = _bookings.savedBookingId(index);
                            return id != null &&
                                    booking.status == BookingStatus.approved &&
                                    details?.checkinToken != null &&
                                    details?.checkinShortCode != null
                                ? () => _openCheckin(id)
                                : null;
                          }
                        : _groupPreview
                        ? (index) {
                            final booking = _bookings.bookingAt(index);
                            return booking.status == BookingStatus.approved &&
                                    booking.asset.capacity > 0
                                ? () {
                                    final code = _localGroups!.checkinCode;
                                    showLocalCheckinSheet(
                                      context,
                                      token: code.token,
                                      shortCode: code.shortCode,
                                    );
                                  }
                                : null;
                          }
                        : null,
                    onBorrowEquipment: _bookings.liveGroups
                        ? (index) {
                            final id = _bookings.savedBookingId(index);
                            final group = id == null
                                ? null
                                : _bookings.groupById(id);
                            return group != null && _bookings.canBorrow(group)
                                ? () => _borrowFor(group.booking.slot)
                                : null;
                          }
                        : _groupPreview
                        ? (index) {
                            final booking = _bookings.bookingAt(index);
                            final group = _localGroups!.groupAt(booking.slot);
                            return booking.status == BookingStatus.pending &&
                                    group != null &&
                                    group.joined == group.count
                                ? () => _borrowFor(booking.slot)
                                : null;
                          }
                        : null,
                    onCancel: _bookings.role == UserRole.technician
                        ? null
                        : _cancelBooking,
                  )
                else if (_hasVisibleData) ...[
                  if (_linkedGroup case final group?)
                    Card(
                      color: const Color(0xFFE0F1EF),
                      child: ListTile(
                        title: Text(
                          'Mượn kèm cho: ${group.asset.name} · ${group.slot.date.day}/${group.slot.date.month} · Ca ${group.slot.index + 1}',
                        ),
                        trailing: TextButton(
                          onPressed: () => setState(() {
                            _linkedGroup = null;
                            _linkedRoomId = null;
                          }),
                          child: const Text('Bỏ'),
                        ),
                      ),
                    ),
                  BookingAssetList(
                    assets: assets,
                    isRoom: isRoom,
                    slotIndex: _slotIndex,
                    slotLocked: _linkedGroup != null,
                    past: _bookings.hasStarted(_date, _slotIndex),
                    roomSlotTaken: isRoom && _holdsRoomShift(_slotIndex),
                    availableCount: (index) => isRoom && _holdsRoomShift(index)
                        ? 0
                        : _bookings.availableCount(
                            _date,
                            assets,
                            index,
                            isRoom: isRoom,
                          ),
                    statusFor: (asset) =>
                        _bookings.statusFor(_date, asset, _slotIndex),
                    onSlotSelected: (index) {
                      if (_linkedGroup == null) {
                        setState(() => _slotIndex = index);
                      }
                    },
                    onAssetSelected: _openBooking,
                  ),
                ],
              ],
            ),
          ),
        Positioned.fill(
          child: ConnectionStatusNotice(
            key: ValueKey((_category, _isMine ? null : _date)),
            active: widget.active && !_saving,
            loadFailure: _loadFailure,
            loadErrorTitle: 'Chưa tải được lịch',
            hasCachedData: _hasVisibleData,
            reconnecting: _busy,
            onRetry: _refresh,
          ),
        ),
      ],
    );
    final feedback = _feedback;
    return Column(
      children: [
        Expanded(child: content),
        if (feedback != null)
          BookingFeedback(message: feedback.message, failed: feedback.failed),
      ],
    );
  }

  Widget _refreshable(Widget child) => _bookings.store == null
      ? child
      : RefreshIndicator(
          onRefresh: () async {
            if (!_saving) await _refresh(reloadCatalog: true);
          },
          child: child,
        );

  Widget _buildCategories() => BookingCategoryTabs(
    options: const [
      (BookingCategory.rooms, 'Phòng máy'),
      (BookingCategory.equipment, 'Thiết bị'),
      (BookingCategory.mine, 'Của tôi'),
    ],
    selected: _category,
    onChanged: (category) {
      if (category == _category) return;
      setState(() {
        _category = category;
        if (category != BookingCategory.equipment) {
          _linkedGroup = null;
          _linkedRoomId = null;
        }
        _clearFeedback();
      });
      _scrollToTop();
      _watchSlots();
      if (!_isMine) _refreshSlots(silent: _slotsDay == _date);
    },
  );

  Future<void> _cancelBooking(int index, {bool confirmedInline = false}) async {
    if (_saving) return;
    final bookingId = _bookings.savedBookingId(index);
    final booking = _bookings.bookingAt(index);
    final confirmed =
        confirmedInline || await confirmBookingCancellation(context) == true;
    if (!confirmed || !mounted) return;
    await _save(
      () async {
        final cancelled = await _bookings.cancelBooking(booking, bookingId);
        if (cancelled && _groupPreview && booking.asset.capacity > 0) {
          _localGroups!.cancel(booking.slot);
        }
        return cancelled;
      },
      'Đã hủy đăng ký.',
      'Đơn có thể đã đổi trạng thái.',
    );
  }
}
