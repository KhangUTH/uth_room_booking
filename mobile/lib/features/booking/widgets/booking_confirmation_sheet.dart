import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/controllers/group_booking_session.dart';
import 'package:uth_room_booking/features/booking/data/group_booking_errors.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/widgets/group_invitation_panel.dart';
import 'package:uth_room_booking/theme/app_colors.dart';
import 'package:uth_room_booking/theme/app_theme.dart';

part 'student_count_field.dart';

const _pale = Color(0xFFDCEFEF);
const _muted = Color(0xFF526E74);
const _teal = Color(0xFF0A7A7D);
const _ink = Color(0xFF163D48);
const _chipColor = Color(0xFFE0F1EF);
const _chipInk = Color(0xFF005B5D);
const _outline = Color(0xFFC7E0E5);
const _gradient = AppColors.primaryGradient;

typedef BookingSelection = ({CourseSection? section, int? studentCount});

const _holdNoticeDuration = Duration(seconds: 10);

class _HoldEndedDialog extends StatelessWidget {
  const _HoldEndedDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      elevation: 8,
      shadowColor: AppColors.appBar.withValues(alpha: .24),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      constraints: const BoxConstraints(maxWidth: 300),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CircleAvatar(
              radius: 32,
              backgroundColor: AppColors.feedbackBackground,
              child: Icon(Icons.schedule_rounded, size: 38, color: _teal),
            ),
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: const Text(
                'Giữ chỗ đã kết thúc',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 21,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Thời gian giữ chỗ đã hết hạn.\nVui lòng chọn lại phòng còn trống.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 14, height: 1.45),
            ),
            const SizedBox(height: 18),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                style:
                    TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(152, 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ).copyWith(
                      backgroundBuilder: (_, _, child) => Ink(
                        decoration: const BoxDecoration(gradient: _gradient),
                        child: child,
                      ),
                    ),
                child: const Text('Đã hiểu'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BookingConfirmationSheet extends StatefulWidget {
  const BookingConfirmationSheet({
    super.key,
    required this.slot,
    required this.asset,
    required this.role,
    this.courses = const [],
    this.initialStudentCount,
    this.courseCode,
    this.demoGroups,
    this.onViewMine,
    this.onEquipment,
    this.resumingGroup = false,
    this.liveBookings,
    this.catalogController,
    this.loadRequirements = false,
    this.liveGroupId,
    this.minimumStudents = BookingController.minimumStudentCount,
  });

  final BookingSlot slot;
  final BookingAsset asset;
  final UserRole role;
  final List<CourseSection> courses;
  final int? initialStudentCount;
  final String? courseCode;
  final GroupBookingSession? demoGroups;
  final VoidCallback? onViewMine;
  final VoidCallback? onEquipment;
  final bool resumingGroup;
  final BookingController? liveBookings;
  final ShellCatalogController? catalogController;
  final bool loadRequirements;
  final String? liveGroupId;
  final int minimumStudents;

  @override
  State<BookingConfirmationSheet> createState() =>
      _BookingConfirmationSheetState();
}

class _BookingConfirmationSheetState extends State<BookingConfirmationSheet> {
  late int _minimum = widget.minimumStudents;
  Timer? _settingsTimer;
  AppLifecycleListener? _lifecycle;
  bool _refreshing = false;
  late bool _edited = widget.initialStudentCount != null;
  int get _maximum => widget.asset.capacity;
  late List<CourseSection> _courses = widget.courses;
  late bool _loadingRequirements = widget.loadRequirements;
  String? _requirementsError;
  bool _submitting = false;
  late String? _liveGroupId = widget.liveGroupId;
  final _form = GlobalKey<FormState>();
  late final _countInput = TextEditingController(
    text: '${widget.initialStudentCount ?? _minimum}',
  );
  CourseSection? _section;
  String? _submitError;
  late bool _startedGroup = widget.resumingGroup;
  DateTime? _holdDeadline;

  bool get _isRoom => widget.asset.capacity > 0;
  bool get _maintenance =>
      _isRoom &&
      !_startedGroup &&
      (widget.catalogController?.state.catalog?.roomUnavailable(
            widget.asset.bookingKey,
          ) ??
          widget.asset.roomUnderMaintenance);
  bool get _needsCount => _isRoom && widget.role == UserRole.student;
  bool get _needsCourse => _isRoom && widget.role == UserRole.teacher;

  @override
  void initState() {
    super.initState();
    if (_startedGroup) {
      _holdDeadline = _liveGroupId == null
          ? widget.demoGroups?.groupAt(widget.slot)?.expiresAt
          : widget.liveBookings?.groupById(_liveGroupId!)?.details.expiresAt;
    }
    if (_needsCourse) _section = _selectedCourse();
    if (widget.loadRequirements) _loadRequirements();
    if (_needsCount && widget.loadRequirements && !_startedGroup) {
      _lifecycle = AppLifecycleListener(onResume: _refreshMinimum);
      _settingsTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _refreshMinimum(),
      );
    }
  }

  Future<void> _refreshMinimum() async {
    if (_loadingRequirements ||
        _refreshing ||
        _submitting ||
        _startedGroup ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _refreshing = true;
    try {
      await widget.liveBookings!.minimumForGroup();
    } catch (_) {
      // Keep the draft. Submission checks the current rule again.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void didUpdateWidget(BookingConfirmationSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_needsCount || _startedGroup || _loadingRequirements) return;
    final minimum = widget.liveBookings?.groupSettings.minimumStudents;
    if (minimum == null || minimum == _minimum) return;
    _minimum = minimum;
    _requirementsError = _maximum < minimum
        ? 'Sức chứa phòng thấp hơn số sinh viên tối thiểu.'
        : null;
    if (!_edited && !_submitting) _countInput.text = '$minimum';
    _submitError = null;
  }

  CourseSection? _selectedCourse() => _courses
      .where((course) => course.code.toUpperCase() == widget.courseCode)
      .firstOrNull;

  Future<void> _loadRequirements() async {
    final bookings = widget.liveBookings!;
    var courses = _courses;
    var minimum = _minimum;
    String? error;
    try {
      if (_needsCourse) {
        courses = await bookings.liveCoursesFor(widget.asset)!;
        if (courses.isEmpty) error = 'Bạn chưa được phân công lớp.';
      } else {
        minimum = await bookings.minimumForGroup();
        if (_maximum < minimum) {
          error = 'Sức chứa phòng thấp hơn số sinh viên tối thiểu.';
        }
      }
    } catch (failure) {
      error = _needsCourse
          ? 'Chưa tải được lớp học phần. Thử lại.'
          : bookingGroupError(failure);
    }
    if (!mounted) return;
    setState(() {
      _courses = courses;
      if (_needsCourse) _section = _selectedCourse();
      _minimum = minimum;
      _loadingRequirements = false;
      _requirementsError = error;
      if (_needsCount && !_edited) {
        _countInput.text = '$_minimum';
      }
    });
  }

  @override
  void dispose() {
    _settingsTimer?.cancel();
    _lifecycle?.dispose();
    _countInput.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_maintenance ||
        _submitting ||
        _loadingRequirements ||
        _requirementsError != null) {
      return;
    }
    if (!_form.currentState!.validate()) {
      setState(() {});
      return;
    }
    final live = widget.liveBookings;
    final catalog = widget.catalogController;
    if (_isRoom && catalog?.load != null) {
      FocusScope.of(context).unfocus();
      setState(() {
        _submitting = true;
        _submitError = null;
      });
      await catalog!.invalidate();
      if (!mounted) return;
      setState(() {
        _submitting = false;
        if (catalog.state.failed) {
          _submitError =
              'Chưa kiểm tra được trạng thái phòng. Vui lòng thử lại.';
        }
      });
      if (_maintenance ||
          catalog.state.failed ||
          !_form.currentState!.validate()) {
        return;
      }
    }
    if (_needsCount && live != null) {
      FocusScope.of(context).unfocus();
      setState(() {
        _submitting = true;
        _submitError = null;
      });
      try {
        _edited = true;
        final id = await live.startStudentGroup(
          widget.slot,
          widget.asset,
          int.parse(_countInput.text),
          canSubmit: () => mounted && !_maintenance,
        );
        if (!mounted) return;
        _settingsTimer?.cancel();
        setState(() {
          _liveGroupId = id;
          _holdDeadline = live.groupById(id)?.details.expiresAt;
          _startedGroup = true;
        });
      } catch (error) {
        if (mounted) setState(() => _submitError = bookingGroupError(error));
      } finally {
        if (mounted) setState(() => _submitting = false);
      }
      return;
    }
    final groups = widget.demoGroups;
    if (_needsCount && groups != null) {
      FocusScope.of(context).unfocus();
      final group = groups.start(
        widget.slot,
        widget.asset,
        int.parse(_countInput.text),
      );
      setState(() {
        _startedGroup = group != null;
        _holdDeadline = group?.expiresAt;
        _submitError = group == null
            ? 'Không thể giữ chỗ. Vui lòng chọn ca khác.'
            : null;
      });
      return;
    }
    Navigator.of(context).pop<BookingSelection>((
      section: _needsCourse ? _section : null,
      studentCount: _needsCount ? int.parse(_countInput.text) : null,
    ));
  }

  String get _location {
    final parts = widget.asset.detail
        .split(RegExp(r'[·,]'))
        .map((part) => part.trim())
        .where(
          (part) =>
              part.isNotEmpty &&
              !RegExp(r'^\d+\s*máy$', caseSensitive: false).hasMatch(part),
        )
        .toList();
    final building = parts.indexWhere(
      (part) => part.startsWith('Toà ') || part.startsWith('Tòa '),
    );
    if (building > 0) parts.insert(0, parts.removeAt(building));
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    if (!_isRoom) return _equipmentSheet();
    final catalog = widget.catalogController;
    if (catalog == null) return _roomSheet();
    return BlocSelector<ShellCatalogController, CatalogState, bool>(
      bloc: catalog,
      selector: (state) =>
          state.catalog?.roomUnavailable(widget.asset.bookingKey) ?? false,
      builder: (_, _) => _roomSheet(),
    );
  }

  Future<void> _endHold({DateTime? deadline}) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final navigator = Navigator.of(context);
    final expired =
        deadline != null &&
        (widget.liveBookings?.hasHoldExpired(deadline) ??
            !deadline.isAfter(DateTime.now()));
    if (!expired) {
      navigator.pop();
      return;
    }
    final notice = DialogRoute<void>(
      context: context,
      barrierColor: const Color(0x7310292A),
      builder: (_) => const _HoldEndedDialog(),
    );
    navigator.pop();
    final timer = Timer(_holdNoticeDuration, () {
      if (notice.isCurrent) {
        navigator.pop();
      } else if (notice.isActive) {
        navigator.removeRoute(notice);
      }
    });
    try {
      await navigator.push(notice);
    } finally {
      timer.cancel();
    }
  }

  Widget _roomSheet() {
    final slot = widget.slot;
    final liveGroup = _liveGroupId == null
        ? null
        : widget.liveBookings?.groupById(_liveGroupId!);
    final group = liveGroup != null
        ? (
            slot: liveGroup.booking.slot,
            asset: liveGroup.booking.asset,
            code: liveGroup.details.inviteCode!,
            count: liveGroup.booking.studentCount!,
            joined: liveGroup.details.joinedCount,
            expiresAt: liveGroup.details.expiresAt!,
          )
        : _startedGroup
        ? widget.demoGroups?.groupAt(slot)
        : null;
    if (_startedGroup && group == null) {
      if (ModalRoute.isCurrentOf(context) == true && !_submitting) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _endHold(deadline: _holdDeadline),
        );
      }
      return const SizedBox.shrink();
    }
    return _sheetFrame(
      invitation: group != null,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _handle(40, _outline),
            SizedBox(height: group == null ? 16 : 10),
            if (group == null) ...[
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: _gradient,
                    ),
                    child: const Icon(
                      Icons.desktop_windows_outlined,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 3,
                      children: [
                        const Text(
                          'ĐẶT PHÒNG MÁY',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            height: 1.15,
                            color: _teal,
                          ),
                        ),
                        Text(
                          '${widget.asset.name.replaceFirst(RegExp(r'^Phòng máy\s+', caseSensitive: false), '')} · Ca ${slot.index + 1}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            letterSpacing: 0,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _infoPill(
                    Icons.calendar_today_outlined,
                    '${slot.date.day}/${slot.date.month}',
                  ),
                  _infoPill(
                    Icons.schedule_rounded,
                    '${bookingStartTimes[slot.index]} – ${bookingEndTimes[slot.index]}',
                  ),
                  if (_location.isNotEmpty)
                    _infoPill(Icons.location_on_outlined, _location),
                ],
              ),
            ],
            if (group != null) ...[
              GroupInvitationPanel(
                group: group,
                onEnded: () => _endHold(
                  deadline: group.joined < group.count ? group.expiresAt : null,
                ),
                demo: liveGroup == null,
                status:
                    liveGroup?.booking.status ??
                    BookingStatus.collectingMembers,
                isLeader: liveGroup?.details.isLeader ?? true,
                busy: _submitting,
                onCancel: liveGroup == null
                    ? () {
                        widget.demoGroups!.cancel(slot);
                        _endHold();
                      }
                    : liveGroup.details.isLeader &&
                          liveGroup.booking.status ==
                              BookingStatus.collectingMembers
                    ? () async {
                        if (_submitting) return;
                        setState(() {
                          _submitting = true;
                          _submitError = null;
                        });
                        try {
                          await widget.liveBookings!.cancelBooking(
                            liveGroup.booking,
                            liveGroup.id,
                          );
                          if (mounted) _endHold();
                        } catch (error) {
                          if (mounted) {
                            setState(
                              () => _submitError = bookingGroupError(error),
                            );
                          }
                        } finally {
                          if (mounted) {
                            setState(() => _submitting = false);
                          }
                        }
                      }
                    : null,
                onSimulateMember: liveGroup != null
                    ? null
                    : () => widget.demoGroups!.simulateMember(slot),
                onViewMine: () {
                  Navigator.pop(context);
                  widget.onViewMine?.call();
                },
                onEquipment:
                    liveGroup != null &&
                        !widget.liveBookings!.canBorrow(liveGroup)
                    ? null
                    : () {
                        Navigator.pop(context);
                        widget.onEquipment?.call();
                      },
              ),
              if (_submitError case final error?)
                Text(
                  error,
                  style: const TextStyle(
                    color: Color(0xFFD64545),
                    fontSize: 12,
                  ),
                ),
            ] else ...[
              if (_loadingRequirements) ...[
                const SizedBox(height: 22),
                Text(
                  _needsCourse
                      ? 'Đang tải lớp học phần…'
                      : 'Đang tải điều kiện đặt phòng…',
                  style: const TextStyle(color: _muted, fontSize: 13),
                ),
              ] else if (_requirementsError case final error?) ...[
                const SizedBox(height: 22),
                Text(
                  error,
                  style: const TextStyle(
                    color: Color(0xFFD64545),
                    fontSize: 13,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _loadingRequirements = true;
                      _requirementsError = null;
                    });
                    _loadRequirements();
                  },
                  child: const Text('Thử lại'),
                ),
              ] else if (_needsCount)
                _StudentCountField(
                  onEdited: () => _edited = true,
                  controller: _countInput,
                  minimum: _minimum,
                  maximum: _maximum,
                ),
              if (!_loadingRequirements &&
                  _requirementsError == null &&
                  _needsCourse) ...[
                const SizedBox(height: 22),
                DropdownButtonFormField<CourseSection>(
                  initialValue: _section,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Lớp học phần',
                    labelStyle: TextStyle(fontSize: 13, color: _muted),
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: _ink,
                  ),
                  items: [
                    for (final course in _courses)
                      DropdownMenuItem(
                        value: course,
                        child: Text(
                          '${course.code} · ${course.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (course) => _section = course,
                  validator: (course) =>
                      course == null ? 'Vui lòng chọn lớp học phần' : null,
                ),
              ],
              if (_maintenance)
                Semantics(
                  liveRegion: true,
                  child: const Text(
                    'Phòng vừa chuyển sang bảo trì. Vui lòng chọn phòng khác.',
                    style: TextStyle(color: Color(0xFFB54708), fontSize: 13),
                  ),
                )
              else if (_submitError case final error?)
                Text(
                  error,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFD64545),
                  ),
                ),
              const SizedBox(height: 20),
              _PressScale(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x470A7A7D),
                        offset: Offset(0, 8),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  child: FilledButton.icon(
                    onPressed:
                        _maintenance ||
                            _submitting ||
                            _loadingRequirements ||
                            _requirementsError != null
                        ? null
                        : _confirm,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: Colors.transparent,
                      backgroundBuilder: AppTheme.primaryButtonBackground,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: 0,
                      ),
                    ),
                    label: Text(_submitting ? 'Đang gửi…' : 'Đặt phòng'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sheetFrame({required Widget child, bool invitation = false}) {
    final content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        color: !invitation ? null : Colors.white,
        gradient: invitation
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Color(0xFFF4FAFB)],
              ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E10292A),
            offset: Offset(0, -8),
            blurRadius: 32,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 10, 20, invitation ? 14 : 28),
            child: child,
          ),
        ),
      ),
    );
    return Builder(
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: content,
      ),
    );
  }

  Widget _handle(double width, Color color) => Center(
    child: Container(
      width: width,
      height: 4,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    ),
  );

  Widget _infoPill(IconData icon, String label) => Container(
    constraints: const BoxConstraints(minHeight: 28),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: _chipColor,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Icon(icon, color: _chipInk, size: 14),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              color: _chipInk,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.2,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _equipmentSheet() {
    final slot = widget.slot;
    return _sheetFrame(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _handle(40, _outline),
            const SizedBox(height: 16),
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: _pale,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(
                      Icons.devices_other_outlined,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.asset.name} · Ca ${slot.index + 1}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${slot.date.day}/${slot.date.month} · ${bookingStartTimes[slot.index]} – ${bookingEndTimes[slot.index]}',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _confirm,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('Đặt thiết bị'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PressScale extends StatefulWidget {
  const _PressScale({required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final animate = widget.enabled && !MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: animate ? (_) => setState(() => _pressed = true) : null,
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: animate && _pressed ? .96 : 1,
        duration: animate ? const Duration(milliseconds: 120) : Duration.zero,
        child: widget.child,
      ),
    );
  }
}
