import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/models/user_role.dart';
import '../controllers/booking_controller.dart';
import '../data/sample_booking_data.dart';
import '../models/booking.dart';

import 'package:uth_room_booking/theme/app_colors.dart';
import 'package:uth_room_booking/theme/app_theme.dart';

const _pale = Color(0xFFDCEFEF);
const _line = Color(0xFFACD6D6);
const _muted = Color(0xFF526E74);
const _teal = Color(0xFF0A7A7D);
const _ink = Color(0xFF163D48);
const _chipColor = Color(0xFFE0F1EF);
const _chipInk = Color(0xFF005B5D);
const _outline = Color(0xFFC7E0E5);
const _gradient = AppColors.primaryGradient;

typedef BookingSelection = ({CourseSection? section, int? studentCount});

class BookingConfirmationSheet extends StatefulWidget {
  const BookingConfirmationSheet({
    super.key,
    required this.slot,
    required this.asset,
    required this.role,
    this.courses = sampleTeachingCourses,
    this.initialStudentCount,
  });

  final BookingSlot slot;
  final BookingAsset asset;
  final UserRole role;
  final List<CourseSection> courses;
  final int? initialStudentCount;

  @override
  State<BookingConfirmationSheet> createState() =>
      _BookingConfirmationSheetState();
}

class _BookingConfirmationSheetState extends State<BookingConfirmationSheet> {
  static const _minimum = BookingController.minimumStudentCount;
  static const _presetCounts = [_minimum, 15, 20];
  final _form = GlobalKey<FormState>();
  final _countField = GlobalKey<FormFieldState<String>>();
  final _countFocus = FocusNode();
  late final _countInput = TextEditingController(
    text: '${widget.initialStudentCount ?? _minimum}',
  );
  late bool _customCount =
      !_presetCounts.contains(int.tryParse(_countInput.text)) ||
      (int.tryParse(_countInput.text) ?? 0) > widget.asset.capacity;
  CourseSection? _section;

  bool get _isRoom => widget.asset.capacity > 0;
  bool get _needsCount => _isRoom && widget.role == UserRole.student;
  bool get _needsCourse => _isRoom && widget.role == UserRole.teacher;

  @override
  void initState() {
    super.initState();
    _countFocus.addListener(_onCountFocus);
  }

  void _onCountFocus() => setState(() {});

  @override
  void dispose() {
    _countFocus.dispose();
    _countInput.dispose();
    super.dispose();
  }

  String? _validateCount(String? value) {
    final count = int.tryParse(value ?? '');
    if (count == null || count < _minimum) {
      return 'Cần ít nhất $_minimum sinh viên';
    }
    if (count > widget.asset.capacity) return 'Vượt sức chứa của phòng';
    return null;
  }

  void _setCount(int count) {
    _countInput.text = '$count';
    _onCountChanged(_countInput.text);
  }

  void _onCountChanged(String value) {
    final count = int.tryParse(value);
    setState(() {
      _customCount =
          !_presetCounts.contains(count) ||
          (count ?? 0) > widget.asset.capacity;
      _countField.currentState?.validate();
    });
  }

  void _confirm() {
    if (!_form.currentState!.validate()) {
      setState(() {});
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
    if (!_isRoom) return _equipmentSheet(context);
    final slot = widget.slot;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Color(0xFFF4FAFB)],
          ),
          boxShadow: [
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
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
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
                    if (_needsCount) ..._countControls(),
                    if (_needsCourse) ...[
                      const SizedBox(height: 22),
                      DropdownButtonFormField<CourseSection>(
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
                          for (final course in widget.courses)
                            DropdownMenuItem(
                              value: course,
                              child: Text(
                                '${course.code} · ${course.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (course) => _section = course,
                        validator: (course) => course == null
                            ? 'Vui lòng chọn lớp học phần'
                            : null,
                      ),
                    ],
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
                          onPressed: _confirm,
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
                          icon: const Icon(Icons.check_rounded, size: 20),
                          label: const Text('Đặt phòng'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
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

  List<Widget> _countControls() {
    final count = int.tryParse(_countInput.text) ?? 0;
    return [
      const SizedBox(height: 22),
      const Row(
        spacing: 6,
        children: [
          Icon(Icons.group_outlined, size: 16, color: _teal),
          Text(
            'SỐ NGƯỜI',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              height: 1.2,
              letterSpacing: .3,
              color: Color(0xFF4A6B6B),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        spacing: 8,
        children: [
          for (final preset in _presetCounts)
            Expanded(
              child: _countChip(
                '$preset',
                !_customCount && count == preset,
                preset <= widget.asset.capacity
                    ? () => _setCount(preset)
                    : null,
              ),
            ),
          Expanded(
            child: _countChip(
              'Khác',
              _customCount,
              widget.asset.capacity > _minimum
                  ? () {
                      setState(() => _customCount = true);
                      _countFocus.requestFocus();
                    }
                  : null,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFEFEFE), Color(0xFFEEF7FB)],
            stops: [.35, 1],
          ),
          border: Border.all(color: _outline),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          spacing: 8,
          children: [
            _stepButton(
              Icons.remove,
              'Giảm số người',
              count > 1 ? () => _setCount(count - 1) : null,
            ),
            Expanded(
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: _countFocus.hasFocus
                      ? Colors.white
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: _countFocus.hasFocus
                      ? Border.all(color: _teal, width: 2)
                      : null,
                ),
                child: Center(
                  child: TextFormField(
                    key: _countField,
                    controller: _countInput,
                    focusNode: _countFocus,
                    selectAllOnFocus: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    textAlign: TextAlign.center,
                    textAlignVertical: TextAlignVertical.center,
                    cursorColor: _teal,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      letterSpacing: 0,
                      color: _ink,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                    ),
                    errorBuilder: (_, _) => const SizedBox.shrink(),
                    validator: _validateCount,
                    onChanged: _onCountChanged,
                  ),
                ),
              ),
            ),
            _stepButton(
              Icons.add,
              'Tăng số người',
              count < widget.asset.capacity && count < 99
                  ? () => _setCount(count + 1)
                  : null,
            ),
          ],
        ),
      ),
      if (_countField.currentState?.errorText case final error?) ...[
        const SizedBox(height: 6),
        Text(
          error,
          style: const TextStyle(
            fontSize: 12,
            height: 1.3,
            color: Color(0xFFD64545),
          ),
        ),
      ],
    ];
  }

  Widget _countChip(String label, bool selected, VoidCallback? onTap) =>
      _PressScale(
        enabled: onTap != null,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: selected ? null : Colors.white,
            gradient: selected ? _gradient : null,
            border: Border.all(
              color: selected ? const Color(0xFF0A6F72) : _outline,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(canvasColor: Colors.transparent),
            child: ChoiceChip(
              label: Center(child: Text(label)),
              selected: selected,
              onSelected: onTap == null ? null : (_) => onTap(),
              showCheckmark: false,
              color: const WidgetStatePropertyAll(Colors.transparent),
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              labelPadding: EdgeInsets.zero,
              labelStyle: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.2,
                letterSpacing: 0,
                color: onTap == null
                    ? _muted
                    : selected
                    ? Colors.white
                    : _chipInk,
              ),
            ),
          ),
        ),
      );

  Widget _stepButton(IconData icon, String tooltip, VoidCallback? onTap) =>
      _PressScale(
        enabled: onTap != null,
        child: SizedBox.square(
          dimension: 44,
          child: IconButton(
            onPressed: onTap,
            tooltip: tooltip,
            style: IconButton.styleFrom(
              backgroundColor: _chipColor,
              foregroundColor: _chipInk,
              disabledBackgroundColor: _chipColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: Icon(icon),
          ),
        ),
      );

  Widget _equipmentSheet(BuildContext context) {
    final slot = widget.slot;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final inset = MediaQuery.sizeOf(context).width < 360 ? 16.0 : 24.0;
    return Padding(
      padding: EdgeInsets.only(
        bottom: keyboard > 0
            ? keyboard
            : kBottomNavigationBarHeight +
                  MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Material(
        color: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          side: BorderSide(color: _line),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(inset, 14, inset, 24),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _handle(36, _line),
                const SizedBox(height: 18),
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
