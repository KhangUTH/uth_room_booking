import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_history_card.dart';
import 'package:uth_room_booking/shared/widgets/empty_state_card.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class MyBookingsFilters extends StatelessWidget {
  const MyBookingsFilters({
    super.key,
    required this.showAllDates,
    required this.onShowAllDatesChanged,
    this.onJoinGroup,
  });

  final bool showAllDates;
  final ValueChanged<bool> onShowAllDatesChanged;
  final VoidCallback? onJoinGroup;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [
      FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(
              showAllDates
                  ? Icons.check_rounded
                  : Icons.calendar_today_outlined,
              size: 14,
              color: showAllDates ? AppColors.primary : AppColors.textMuted,
            ),
            const Text('Tất cả ngày'),
          ],
        ),
        labelStyle: TextStyle(
          color: showAllDates ? AppColors.primary : AppColors.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        showCheckmark: false,
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        labelPadding: EdgeInsets.zero,
        shape: const StadiumBorder(),
        side: BorderSide(
          color: showAllDates ? AppColors.primary : AppColors.border,
        ),
        backgroundColor: Colors.white,
        selectedColor: AppColors.feedbackBackground,
        selected: showAllDates,
        onSelected: onShowAllDatesChanged,
      ),
      if (onJoinGroup != null)
        OutlinedButton.icon(
          onPressed: onJoinGroup,
          icon: const Icon(Icons.qr_code_scanner, size: 16),
          label: const Text('Nhập mã QR'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.primary),
            backgroundColor: Colors.white,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            shape: const StadiumBorder(),
          ),
        ),
    ],
  );
}

List<Widget> buildMyBookingItems({
  required List<int> indices,
  required Booking Function(int) bookingAt,
  required bool showAllDates,
  bool canJoinGroup = false,
  ValueChanged<int>? onCancel,
  VoidCallback? Function(int)? onBorrowEquipment,
  VoidCallback? Function(int)? onCheckin,
  bool hasGroupBookings = false,
  List<int> Function(int)? attachedEquipment,
  ValueChanged<int>? onCancelAttached,
  bool Function(int)? canCancel,
  bool Function(int)? canCancelAttached,
  VoidCallback? Function(int)? onOpenGroup,
  Object Function(int)? keyFor,
  VoidCallback? Function(int)? onBorrowAgain,
}) => [
  if (indices.isEmpty && !hasGroupBookings)
    Padding(
      padding: const EdgeInsets.only(top: 8),
      child: EmptyStateCard(
        title: showAllDates
            ? 'Chưa có lịch đăng ký nào'
            : 'Chưa có lịch đăng ký trong ngày này',
        message: canJoinGroup
            ? 'Chọn phòng ở tab Phòng máy để tạo nhóm, hoặc nhấn “Nhập mã QR” để tham gia cùng bạn bè.'
            : 'Chọn Phòng máy hoặc Thiết bị để đăng ký lịch sử dụng.',
      ),
    ),
  for (final index in indices)
    Builder(
      builder: (_) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onOpenGroup?.call(index),
              borderRadius: BorderRadius.circular(12),
              child: BookingHistoryCard(
                booking: bookingAt(index),
                onCancel: onCancel == null || canCancel?.call(index) == false
                    ? null
                    : () => onCancel(index),
              ),
            ),
            if (attachedEquipment?.call(index) case final equipment?
                when equipment.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 0, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    const Text(
                      'Thiết bị kèm theo',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    for (final item in equipment) ...[
                      _AttachedEquipmentCard(
                        key: ValueKey(keyFor?.call(item) ?? item),
                        booking: bookingAt(item),
                        onCancel:
                            onCancelAttached == null ||
                                canCancelAttached?.call(item) == false
                            ? null
                            : () => onCancelAttached(item),
                      ),
                      if (bookingAt(item).status == BookingStatus.cancelled &&
                          bookingAt(index).status.holdsSlot &&
                          onBorrowAgain?.call(index) != null)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: onBorrowAgain?.call(index),
                            child: const Text('Mượn lại'),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            if (onCheckin?.call(index) case final checkin?)
              OutlinedButton.icon(
                onPressed: checkin,
                icon: const Icon(Icons.qr_code),
                label: const Text('Mã check-in phòng'),
              ),
            if (onBorrowEquipment?.call(index) case final borrow?)
              OutlinedButton.icon(
                onPressed: borrow,
                icon: const Icon(Icons.add),
                label: Text(
                  'Mượn thêm thiết bị cho Ca ${bookingAt(index).slot.index + 1}',
                ),
              ),
          ],
        ),
      ),
    ),
];

class _AttachedEquipmentCard extends StatefulWidget {
  const _AttachedEquipmentCard({
    super.key,
    required this.booking,
    this.onCancel,
  });

  final Booking booking;
  final VoidCallback? onCancel;

  @override
  State<_AttachedEquipmentCard> createState() => _AttachedEquipmentCardState();
}

class _AttachedEquipmentCardState extends State<_AttachedEquipmentCard> {
  bool _confirming = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BookingHistoryCard(booking: widget.booking),
      if ((widget.booking.status == BookingStatus.pending ||
              widget.booking.status == BookingStatus.approved) &&
          widget.onCancel != null)
        if (_confirming)
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            children: [
              TextButton(
                onPressed: () => setState(() => _confirming = false),
                child: const Text('Giữ'),
              ),
              TextButton(
                onPressed: () {
                  setState(() => _confirming = false);
                  widget.onCancel!();
                },
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFD64545),
                ),
                child: const Text('Xác nhận hủy'),
              ),
            ],
          )
        else
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => _confirming = true),
              icon: const Icon(Icons.event_busy_outlined, size: 16),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFD64545),
              ),
              label: const Text('Hủy thiết bị'),
            ),
          ),
    ],
  );
}
