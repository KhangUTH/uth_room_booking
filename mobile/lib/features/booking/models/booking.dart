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
    final words = message.toLowerCase().split(
      RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    );
    final text = ' ${words.where((word) => word.isNotEmpty).join(' ')} ';
    if (text.contains(' ngày mốt ') || text.contains(' ngày kia ')) {
      return dayAfterTomorrow;
    }
    if (text.contains(' ngày mai ') || text.contains(' mai ')) {
      return tomorrow;
    }
    if (text.contains(' hôm nay ') || text.contains(' ngày hôm nay ')) {
      return today;
    }
    if (text.contains(' tiếp theo ') || text.contains(' sắp tới ')) {
      return next;
    }
    return null;
  }
}

DateTime? readBookingDate(String text, DateTime today) {
  final numeric = RegExp(
    r'\b(\d{1,2})(?:\s*/\s*|\s+tháng\s+)(\d{1,2})'
    r'(?:(?:\s*/\s*|\s+năm\s+)(\d{4}))?\b',
  ).firstMatch(text);
  if (numeric != null) {
    final day = int.parse(numeric.group(1)!);
    final month = int.parse(numeric.group(2)!);
    final year = int.tryParse(numeric.group(3) ?? '') ?? today.year;
    final date = DateTime(year, month, day);
    return date.day == day && date.month == month ? date : null;
  }
  const weekdays = ['hai', 'ba', 'tư', 'năm', 'sáu', 'bảy', 'chủ nhật'];
  final weekday = RegExp(
    r'thứ\s*(hai|ba|tư|năm|sáu|bảy|[2-7])(?=\s|[,.?!]|$)|chủ nhật',
  ).firstMatch(text);
  if (weekday != null) {
    final value = weekday.group(1) ?? 'chủ nhật';
    final number = int.tryParse(value);
    final target = number == null ? weekdays.indexOf(value) + 1 : number - 1;
    final difference = target - today.weekday;
    final offset = text.contains('tuần sau')
        ? difference + 7
        : text.contains('tuần này')
        ? difference
        : difference % 7;
    return DateTime(today.year, today.month, today.day + offset);
  }
  if (text.contains('tuần') || RegExp(r'ngày\s*\d').hasMatch(text)) {
    return null;
  }
  final offset = RegExp(r'ngày\s+(?:kia|mốt)').hasMatch(text)
      ? 2
      : RegExp(r'\bmai\b').hasMatch(text)
      ? 1
      : RegExp(r'\bnay\b').hasMatch(text)
      ? 0
      : null;
  return offset == null
      ? null
      : DateTime(today.year, today.month, today.day + offset);
}

enum BookingStatus {
  pending,
  approved,
  rejected,
  cancelled,
  completed;

  bool get holdsSlot => this == pending || this == approved;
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
}

typedef Booking = ({
  BookingSlot slot,
  BookingAsset asset,
  CourseSection? section,
  int? studentCount,
  BookingStatus status,
});
