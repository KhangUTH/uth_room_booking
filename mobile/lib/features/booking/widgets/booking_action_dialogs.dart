import 'package:flutter/material.dart';

import '../../auth/models/user_role.dart';
import '../models/booking.dart';
import 'booking_confirmation_sheet.dart';

Future<BookingSelection?> confirmBooking(
  BuildContext context, {
  required BookingSlot slot,
  required BookingAsset asset,
  required UserRole role,
  required List<CourseSection> courses,
  int? initialStudentCount,
}) => showModalBottomSheet<BookingSelection>(
  context: context,
  isDismissible: true,
  enableDrag: true,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 720),
  backgroundColor: Colors.transparent,
  barrierColor: asset.capacity > 0 ? const Color(0x7310292A) : Colors.black26,
  sheetAnimationStyle: asset.capacity <= 0
      ? null
      : MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        ),
  builder: (_) => BookingConfirmationSheet(
    slot: slot,
    asset: asset,
    role: role,
    courses: courses,
    initialStudentCount: initialStudentCount,
  ),
);

Future<bool?> confirmBookingCancellation(BuildContext context) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hủy lịch đăng ký?'),
        content: const Text('Ca này sẽ mở lại cho người khác đặt.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lịch'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFAD3037),
            ),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
