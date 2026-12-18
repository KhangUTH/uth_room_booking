import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../models/booking.dart';
import 'booking_history_card.dart';

List<Widget> buildMyBookingItems({
  required List<int> indices,
  required Booking Function(int) bookingAt,
  required bool showAllDates,
  required ValueChanged<bool> onShowAllDatesChanged,
  ValueChanged<int>? onCancel,
}) => [
  Align(
    alignment: Alignment.centerLeft,
    child: FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(
            showAllDates ? Icons.check_rounded : Icons.calendar_today_outlined,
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
  ),
  if (indices.isEmpty)
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          showAllDates
              ? 'Bạn chưa có đăng ký nào'
              : 'Bạn chưa có đăng ký trong ngày này',
        ),
      ),
    ),
  for (final index in indices)
    Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BookingHistoryCard(
        booking: bookingAt(index),
        onCancel: onCancel == null ? null : () => onCancel(index),
      ),
    ),
];
