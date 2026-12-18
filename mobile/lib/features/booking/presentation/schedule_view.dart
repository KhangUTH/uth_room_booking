import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:uth_room_booking/theme/app_colors.dart';

import '../../../core/network/app_connection_cubit.dart';
import '../../../core/network/connection_failure.dart';
import '../../../core/realtime/foreground_realtime_refresh.dart';
import '../../../shared/widgets/connection_status_notice.dart';
import '../../auth/models/user_role.dart';
import '../controllers/booking_controller.dart';
import '../controllers/schedule_refresh_cubit.dart';
import '../data/asset_catalog.dart';
import '../data/booking_store.dart';
import '../data/sample_booking_data.dart';
import '../models/booking.dart';
import '../widgets/booking_asset_list.dart';
import '../widgets/booking_calendar.dart';
import '../widgets/booking_category_tabs.dart';
import '../widgets/booking_action_dialogs.dart';
import '../widgets/booking_hint.dart';
import '../widgets/my_bookings_section.dart';

enum BookingCategory { rooms, equipment, mine }

class ScheduleView extends StatefulWidget {
  const ScheduleView({
    super.key,
    required this.bookings,
    this.categoryRequest,
    this.catalog,
    this.catalogUnavailable,
    this.refreshCatalog,
    this.active = true,
    this.noticeAccountId,
  });

  final BookingController bookings;
  final ({
    BookingCategory category,
    int sequence,
    BookingSlot? slot,
    int? studentCount,
  })?
  categoryRequest;
  final AssetCatalog? catalog;
  final Widget? catalogUnavailable;
  final Future<AssetCatalog?> Function()? refreshCatalog;
  final bool active;
  final String? noticeAccountId;

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  final _refreshState = ScheduleRefreshCubit();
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

  bool _canPoll() => !_saving && ModalRoute.isCurrentOf(context) == true;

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
    final changedActivation = widget.active != oldWidget.active;
    final catalogLoaded = oldWidget.catalog == null && widget.catalog != null;
    if (widget.active && !oldWidget.active) _scheduleUsageNotice();
    final request = widget.categoryRequest;
    final changedCategory =
        request != null && request != oldWidget.categoryRequest;
    if (changedCategory) {
      _category = request.category;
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
    _openBooking(asset, initialStudentCount: request.studentCount);
  }

  void _chooseDate(DateTime date) {
    if (_saving || date == _date) return;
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
  }) async {
    if (_busy || _saving || _loadFailed) return;
    if (asset.capacity > 0 &&
        _bookings.hasStudentRoomBooking(_date, _slotIndex)) {
      return;
    }
    final slot = (date: _date, asset: asset.bookingKey, index: _slotIndex);
    final live = _bookings.store != null;
    var courses = sampleTeachingCourses;
    final liveCourses = _bookings.liveCoursesFor(asset);
    if (liveCourses != null) {
      setState(() => _saving = true);
      try {
        courses = await liveCourses;
      } catch (_) {
        if (mounted) _message('Chưa tải được lớp học phần. Thử lại.');
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      if (!mounted) return;
      if (courses.isEmpty) {
        _message('Bạn chưa được phân công lớp.');
        return;
      }
    }
    final selection = await confirmBooking(
      context,
      slot: slot,
      asset: asset,
      role: _bookings.role,
      courses: courses,
      initialStudentCount: initialStudentCount,
    );
    if (!mounted || selection == null) return;
    await _save(
      () => _bookings.submit(
        slot,
        asset,
        section: selection.section,
        studentCount: selection.studentCount,
      ),
      live ? 'Đã gửi · Chờ duyệt' : 'Đăng ký mẫu · Chờ duyệt',
      live
          ? 'Ca có thể đã có người đặt hoặc đã bắt đầu.'
          : 'Không thể đăng ký ca này.',
    );
  }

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
    } catch (_) {
      if (mounted) _message(failure);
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
          builder: (context, _) => _buildSchedule(context),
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
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              children: [
                BookingCalendar(
                  date: _date,
                  today: _today,
                  hasApprovedSchedule: _bookings.hasApprovedSchedule,
                  onDateChanged: _chooseDate,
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
                  ...buildMyBookingItems(
                    indices: bookingIndices,
                    bookingAt: _bookings.bookingAt,
                    showAllDates: _showAllBookingDates,
                    onShowAllDatesChanged: (value) =>
                        setState(() => _showAllBookingDates = value),
                    onCancel: _bookings.role == UserRole.technician
                        ? null
                        : _cancelBooking,
                  )
                else if (_hasVisibleData)
                  BookingAssetList(
                    assets: assets,
                    isRoom: isRoom,
                    slotIndex: _slotIndex,
                    past: _bookings.hasStarted(_date, _slotIndex),
                    roomSlotTaken:
                        isRoom &&
                        _bookings.hasStudentRoomBooking(_date, _slotIndex),
                    availableCount: (index) => _bookings.availableCount(
                      _date,
                      assets,
                      index,
                      isRoom: isRoom,
                    ),
                    statusFor: (asset) =>
                        _bookings.statusFor(_date, asset, _slotIndex),
                    onSlotSelected: (index) =>
                        setState(() => _slotIndex = index),
                    onAssetSelected: _openBooking,
                  ),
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
        _clearFeedback();
      });
      _watchSlots();
      if (!_isMine) _refreshSlots(silent: _slotsDay == _date);
    },
  );

  Future<void> _cancelBooking(int index) async {
    if (_saving) return;
    final bookingId = _bookings.savedBookingId(index);
    final booking = _bookings.bookingAt(index);
    final confirmed = await confirmBookingCancellation(context);
    if (confirmed != true || !mounted) return;
    await _save(
      () => _bookings.cancelBooking(booking, bookingId),
      'Đã hủy đăng ký.',
      'Đơn có thể đã đổi trạng thái.',
    );
  }
}
