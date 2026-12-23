import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

Future<ChatReply> answerBookingStatus(
  ChatMessage message, {
  required Future<List<Booking>> Function(ScheduleQuestion) loadSchedule,
  Future<List<Booking>> Function()? loadHistory,
  Future<Booking?> Function(BookingSlot)? loadBookingForSlot,
}) async {
  final text = message.text.toLowerCase();
  final normalized = normalizeBookingQuestion(text);
  final question =
      normalized.contains('thiet bi') || equipmentKindIn(text) != null
      ? ScheduleQuestion.latestEquipment
      : normalized.contains('phong')
      ? ScheduleQuestion.latestRoom
      : ScheduleQuestion.latest;
  final mention = bookingAssetMention(
    text,
    equipmentOnly: question == ScheduleQuestion.latestEquipment,
  );
  final previous = message.previousSchedule?.bookings;
  final referringBack =
      message.answersBookingSelection ||
      (previous != null &&
          (RegExp(r'\b(?:don|ca|lich) (?:do|nay)\b').hasMatch(normalized) ||
              (mention == null &&
                  !RegExp(r'\b(?:don|dang ky|dat phong|dat thiet bi|lich)\b')
                      .hasMatch(normalized))));
  final campusNow = BookingStore.campusNow;
  final today = DateTime(campusNow.year, campusNow.month, campusNow.day);
  final date = readBookingDate(text, today);
  final shiftText = RegExp(r'\bca\s*(\d+)\b').firstMatch(text)?[1];
  final shift = shiftText == null ? null : int.parse(shiftText) - 1;
  final hasDate =
      message.mentionsCalendarDate || RegExp(r'ngày\s*\d').hasMatch(text);
  if (hasDate && date == null) {
    return const ChatReply(
      ChatReplyType.unknown,
      'Bạn cho mình ngày của đơn theo dạng ngày/tháng nhé.',
      retainsContext: true,
    );
  }

  List<Booking> matches;
  var namedBooking = mention != null;
  var specific =
      mention != null || referringBack || date != null || shift != null;
  if (loadHistory != null) {
    final rows = await loadHistory();
    final named = rows
        .where((row) => bookingAssetNamedIn(row.asset.name, text))
        .toList();
    namedBooking = namedBooking || named.isNotEmpty;
    specific = specific || namedBooking;
    final candidates = named.isNotEmpty ? named : rows;
    final previousSlots = referringBack
        ? previous?.map((row) => row.slot).toSet()
        : null;
    matches = candidates.reversed.where((row) {
      if (previousSlots != null && !previousSlots.contains(row.slot)) {
        return false;
      }
      if (named.isEmpty &&
          mention != null &&
          !bookingAssetNameMatches(row.asset.name, mention)) {
        return false;
      }
      if (date != null && row.slot.date != date) return false;
      if (shift != null && row.slot.index != shift) return false;
      return switch (question) {
        ScheduleQuestion.latestRoom => row.asset.capacity > 0,
        ScheduleQuestion.latestEquipment => row.asset.capacity == 0,
        _ => true,
      };
    }).toList();
  } else if (referringBack &&
      previous?.length == 1 &&
      loadBookingForSlot != null) {
    matches = [?await loadBookingForSlot(previous!.single.slot)];
  } else if (referringBack && previous != null) {
    matches = previous;
  } else {
    matches = await loadSchedule(question);
    if (mention != null) {
      matches = matches
          .where((row) => bookingAssetNameMatches(row.asset.name, mention))
          .toList();
    }
  }

  final wantsLatest = RegExp(
    r'\b(?:gan nhat|moi nhat|vua dang ky|moi dang ky)\b',
  ).hasMatch(normalized);
  final wantsCurrent =
      !specific && RegExp(r'\b(?:hien tai|bay gio)\b').hasMatch(normalized);
  if (namedBooking &&
      date == null &&
      shift == null &&
      !referringBack &&
      !wantsLatest) {
    final todayMatches = matches
        .where((row) => row.slot.date == today)
        .toList();
    if (todayMatches.isNotEmpty) matches = todayMatches;
  }
  if (specific && matches.length > 1 && !wantsLatest) {
    final sameSlot = matches.every((row) => row.slot == matches.first.slot);
    return ChatReply(
      ChatReplyType.schedule,
      sameSlot
          ? 'Có ${matches.length} đơn cùng ngày và ca. Bạn xem trạng thái từng đơn bên dưới nhé.'
          : 'Mình thấy ${matches.length} đơn phù hợp. Bạn muốn xem đơn ngày nào, ca mấy?',
      bookings: matches,
      needsBookingSelection: !sameSlot,
    );
  }
  if (matches.isEmpty && message.answersBookingSelection) {
    return const ChatReply(
      ChatReplyType.unknown,
      'Mình chưa thấy đơn nào khớp. Bạn thử chọn ngày hoặc ca khác nhé.',
      retainsContext: true,
    );
  }
  final current = wantsCurrent
      ? matches.where((row) {
          if (!row.status.holdsSlot || row.slot.date.isBefore(today)) {
            return false;
          }
          if (row.slot.date.isAfter(today)) return true;
          if (row.slot.index < 0 || row.slot.index >= bookingEndTimes.length) {
            return false;
          }
          final end = bookingEndTimes[row.slot.index].split(':');
          return campusNow.hour * 60 + campusNow.minute <
              int.parse(end[0]) * 60 + int.parse(end[1]);
        }).firstOrNull
      : null;
  final selected = current ?? matches.firstOrNull;
  final status = switch (selected?.status) {
    BookingStatus.collectingMembers => 'đang gom nhóm',
    BookingStatus.pending => 'đang chờ duyệt',
    BookingStatus.approved => 'đã được duyệt',
    BookingStatus.rejected => 'đã bị từ chối',
    BookingStatus.cancelled => 'đã bị hủy',
    BookingStatus.expired => 'đã qua ngày khi chưa được duyệt',
    BookingStatus.completed => 'đã hoàn tất',
    null => null,
  };
  return ChatReply(
    ChatReplyType.schedule,
    status == null
        ? 'Mình chưa tìm thấy đăng ký nào phù hợp của bạn.'
        : specific
        ? 'Đơn đăng ký ${selected!.asset.name} $status.'
        : current != null
        ? 'Đăng ký hiện tại của bạn $status.'
        : wantsCurrent
        ? 'Mình chưa thấy ca nào đang sử dụng hoặc sắp tới. '
              'Đăng ký gần nhất trong lịch sử của bạn $status.'
        : 'Đăng ký gần nhất của bạn $status.',
    bookings: [?selected],
  );
}
