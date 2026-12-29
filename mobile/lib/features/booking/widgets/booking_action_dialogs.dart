import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/controllers/group_booking_session.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_confirmation_sheet.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';

Future<BookingSelection?> confirmBooking(
  BuildContext context, {
  ShellCatalogController? catalogController,
  required BookingSlot slot,
  required BookingAsset asset,
  required UserRole role,
  required List<CourseSection> courses,
  int? initialStudentCount,
  String? courseCode,
  GroupBookingSession? demoGroups,
  VoidCallback? onViewMine,
  VoidCallback? onEquipment,
  bool resumingGroup = false,
  BookingController? liveBookings,
  bool loadRequirements = false,
  String? liveGroupId,
  int minimumStudents = BookingController.minimumStudentCount,
}) => showModalBottomSheet<BookingSelection>(
  context: context,
  isDismissible: true,
  enableDrag: true,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 720),
  backgroundColor: Colors.transparent,
  barrierColor: const Color(0x7310292A),
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        ),
  builder: (_) {
    BookingConfirmationSheet sheet() => BookingConfirmationSheet(
      catalogController: catalogController,
      slot: slot,
      asset: asset,
      role: role,
      courses: courses,
      initialStudentCount: initialStudentCount,
      courseCode: courseCode,
      demoGroups: demoGroups,
      onViewMine: onViewMine,
      onEquipment: onEquipment,
      resumingGroup: resumingGroup,
      liveBookings: liveBookings,
      loadRequirements: loadRequirements,
      liveGroupId: liveGroupId,
      minimumStudents: minimumStudents,
    );
    if (liveBookings != null) {
      return BlocBuilder<BookingController, BookingState>(
        bloc: liveBookings,
        builder: (_, _) => sheet(),
      );
    }
    return demoGroups == null
        ? sheet()
        : BlocBuilder<GroupBookingSession, List<GroupInvitation>>(
            bloc: demoGroups,
            builder: (_, _) => sheet(),
          );
  },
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
