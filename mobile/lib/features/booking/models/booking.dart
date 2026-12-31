import 'package:uth_room_booking/core/text/vietnamese_text.dart';

const bookingStartTimes = ['07:00', '09:30', '13:00', '15:30'];
const bookingEndTimes = ['09:00', '11:30', '15:00', '17:30'];

typedef CourseSection = ({String code, String name});

enum SlotStatus { free, booked, mine, maintenance }

enum ScheduleQuestion {
  today,
  tomorrow,
  dayAfterTomorrow,
  next,
  latest,
  latestRoom,
  latestEquipment;

  bool get isLatest =>
      this == latest || this == latestRoom || this == latestEquipment;

  static ScheduleQuestion? fromMessage(String message) {
    final words = foldVietnamese(message)
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true));
    final text = ' ${words.where((word) => word.isNotEmpty).join(' ')} ';
    if (text.contains(' ngay mot ') || text.contains(' ngay kia ')) {
      return dayAfterTomorrow;
    }
    if (text.contains(' mai ') || text.contains(' bua sau ')) {
      return tomorrow;
    }
    if (text.contains(' hom nay ') || text.contains(' bua nay ')) {
      return today;
    }
    if (text.contains(' tiep theo ') ||
        text.contains(' sap toi ') ||
        text.contains(' ke tiep ') ||
        text.contains(' gan nhat ')) {
      return next;
    }
    return null;
  }
}

DateTime? readBookingDate(String input, DateTime today) {
  final text = foldVietnamese(input);
  final numeric = RegExp(
    r'\b(\d{1,2})(?:\s*/\s*|\s+thang\s+)(\d{1,2})'
    r'(?:(?:\s*/\s*|\s+nam\s+)(\d{4}))?\b',
  ).firstMatch(text);
  if (numeric != null) {
    final day = int.parse(numeric.group(1)!);
    final month = int.parse(numeric.group(2)!);
    final year = int.tryParse(numeric.group(3) ?? '') ?? today.year;
    final date = DateTime(year, month, day);
    return date.day == day && date.month == month ? date : null;
  }
  const weekdays = ['hai', 'ba', 'tu', 'nam', 'sau', 'bay', 'chu nhat'];
  final weekday = RegExp(
    r'thu\s*(hai|ba|tu|nam|sau|bay|[2-7])(?=\s|[,.?!]|$)|chu nhat',
  ).firstMatch(text);
  if (weekday != null) {
    final value = weekday.group(1) ?? 'chu nhat';
    final number = int.tryParse(value);
    final target = number == null ? weekdays.indexOf(value) + 1 : number - 1;
    final difference = target - today.weekday;
    final offset = text.contains('tuan sau')
        ? difference + 7
        : text.contains('tuan nay')
        ? difference
        : difference % 7;
    return DateTime(today.year, today.month, today.day + offset);
  }
  if (text.contains('tuan') || RegExp(r'ngay\s*\d').hasMatch(text)) {
    return null;
  }
  final offset = switch (ScheduleQuestion.fromMessage(text)) {
    ScheduleQuestion.dayAfterTomorrow => 2,
    ScheduleQuestion.tomorrow => 1,
    ScheduleQuestion.today => 0,
    _ => RegExp(r'\bnay\b').hasMatch(text) ? 0 : null,
  };
  return offset == null
      ? null
      : DateTime(today.year, today.month, today.day + offset);
}

enum BookingStatus {
  collectingMembers,
  pending,
  approved,
  rejected,
  cancelled,
  expired,
  completed;

  bool get holdsSlot =>
      this == collectingMembers || this == pending || this == approved;

  /// The booking date is a Vietnam campus calendar day, independent of device zone.
  DateTime? deadline(DateTime bookingDay, {DateTime? expiresAt}) =>
      switch (this) {
        collectingMembers => expiresAt,
        pending => DateTime.utc(
          bookingDay.year,
          bookingDay.month,
          bookingDay.day + 1,
        ).subtract(const Duration(hours: 7)),
        _ => null,
      };

  BookingStatus effectiveAt(
    DateTime bookingDay,
    DateTime now, {
    DateTime? expiresAt,
  }) {
    final end = deadline(bookingDay, expiresAt: expiresAt);
    if (end == null || end.isAfter(now)) return this;
    return this == pending ? expired : cancelled;
  }
}

typedef BookingAsset = ({
  String? id,
  String name,
  String detail,
  int capacity,
  List<SlotStatus> slots,
});

typedef BookingSlot = ({DateTime date, String asset, int index});

extension BookingAssetIdentity on BookingAsset {
  String get bookingKey => id ?? name;
  bool get roomUnderMaintenance =>
      capacity > 0 &&
      slots.isNotEmpty &&
      slots.every((slot) => slot == SlotStatus.maintenance);
}

typedef Booking = ({
  BookingSlot slot,
  BookingAsset asset,
  CourseSection? section,
  int? studentCount,
  BookingStatus status,
});

typedef BookingDetails = ({
  bool isLeader,
  String? inviteCode,
  DateTime? expiresAt,
  int joinedCount,
  String? checkinToken,
  String? checkinShortCode,
  String? linkedRoomId,
});

typedef GroupBookingSettings = ({int minimumStudents, bool approvedOnly});

typedef StudentGroup = ({String id, Booking booking, BookingDetails details});

typedef GroupInvitePreview = ({
  Duration remaining,
  String location,
  int joined,
  int count,
  String room,
  String leader,
  DateTime date,
  int slot,
});

typedef GroupInvitation = ({
  BookingSlot slot,
  BookingAsset asset,
  String code,
  int count,
  int joined,
  DateTime expiresAt,
});
