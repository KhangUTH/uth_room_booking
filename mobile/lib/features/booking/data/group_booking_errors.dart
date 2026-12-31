import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/network/connection_failure.dart';

const expiredGroupInvite = PostgrestException(message: 'group_unavailable');

bool isGroupUnavailable(Object? error) =>
    error is PostgrestException && error.message == 'group_unavailable';

String bookingGroupError(Object error) {
  if (error is RangeError && error.name == 'studentCount') {
    return 'Số sinh viên phải từ ${error.start} đến ${error.end}.';
  }
  if (isConnectionFailure(error)) {
    return 'Mất kết nối. Kiểm tra mạng rồi thử lại.';
  }
  if (error is PostgrestException) {
    return switch (error.message) {
      'student_required' =>
        'Vui lòng đăng nhập bằng tài khoản sinh viên đang hoạt động.',
      'group_unavailable' =>
        'Mã nhóm không tồn tại, đã hết hạn hoặc đã đủ người.',
      'student_room_slot_conflict' => 'Bạn đã có lịch phòng trong ca này.',
      'Invalid student group size' =>
        'Số sinh viên vượt ngoài giới hạn. Vui lòng tải lại lịch.',
      'Room unavailable' => 'Phòng hiện không khả dụng.',
      'group_cancel_not_allowed' || 'equipment_cancel_not_allowed' =>
        'Đơn đã đổi trạng thái hoặc bạn không có quyền hủy.',
      'linked_room_booking_not_allowed' =>
        'Phiếu phòng chưa đủ điều kiện mượn thiết bị.',
      'booking_already_started' ||
      'Invalid booking slot' => 'Ca đã bắt đầu hoặc không còn hợp lệ.',
      _ when error.code == '23P01' => 'Ca này đã có người đặt.',
      _ => 'Không thể thực hiện yêu cầu. Vui lòng thử lại.',
    };
  }
  return 'Không thể thực hiện yêu cầu. Vui lòng thử lại.';
}
