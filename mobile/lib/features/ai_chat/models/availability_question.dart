import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

class AvailabilityQuestion {
  const AvailabilityQuestion(this.text, this.previous);
  final String text;
  final AvailabilitySearch? previous;

  static final correction = RegExp(
    r'\b(?:a nham|nham roi|y (?:minh|toi|em) la|thay bang|doi thanh|khong phai|ma la)\b',
  );
  static final _negativeCount = RegExp(
    r'\bkhong phai (?:\d+|[a-z]+(?: muoi(?: [a-z]+)?)?)\s*(?:nguoi|ban|sinh vien|sv)\b',
  );
  bool get rejectsCount => _negativeCount.hasMatch(text);

  static final _ordinal = RegExp(
    r'\b(?:phong|cai|lua chon|phuong an|thiet bi)(?: may)? (?:thu |so )?(dau tien|dau|nhat|hai|ba|tu|bon|nam|cuoi cung|cuoi|do|nay|\d+)\b(?!\s*(?:nguoi|ban|sinh vien|sv|cho|may|dua)\b)',
  );
  static bool referencesResult(String text) =>
      _ordinal.hasMatch(text) ||
      RegExp(
        r'\b(?:rong nhat|lon nhat|nho nhat|nhieu cho nhat|hai phong do|so sanh cac phong)\b',
      ).hasMatch(text);
  int? get ordinal {
    if (text.contains('hai phong do')) return null;
    final token = _ordinal.firstMatch(text)?[1];
    return switch (token) {
      'dau tien' || 'dau' || 'nhat' => 1,
      'hai' => 2,
      'ba' => 3,
      'bon' || 'tu' => 4,
      'nam' => 5,
      'cuoi' || 'cuoi cung' => -1,
      'do' || 'nay' => 0,
      _ => int.tryParse(token ?? ''),
    };
  }

  bool get evening =>
      RegExp(r'\b(?:buoi toi|toi nay|toi mai|ca toi)\b').hasMatch(text);

  ({RoomSearchShift? shift, List<int> indices}) get selection {
    const invalid = (shift: null, indices: <int>[]);
    if (evening) return invalid;
    final included = <int>{};
    final excluded = <int>{};
    final expanded = text.replaceAllMapped(
      RegExp(
        r'\b(ca\s*\d+)\s+(va|hoac|hay|den|toi)\s+([1-4])\b(?!\s*(?:nguoi|sv|ban|gio|sinh vien|dua))',
      ),
      (m) => '${m[1]} ${m[2]} ca ${m[3]}',
    );
    final matches = RegExp(r'\bca\s*(\d+)\b').allMatches(expanded);
    var end = 0;
    int? last;
    for (final m in matches) {
      final between = expanded.substring(end, m.start);
      final number = int.tryParse(m[1]!);
      if (number == null || number < 1 || number > 4) return invalid;
      final i = number - 1;
      if (RegExp(r'\b(?:tru|bo|khong phai|khong chon|khong lay)\s*$')
          .hasMatch(between)) {
        excluded.add(i);
      } else {
        if (correction.hasMatch(between) ||
            RegExp(r'\b(?:doi|chuyen) sang\b').hasMatch(between)) {
          included.clear();
        }
        if (last != null &&
            RegExp(r'^\s*(?:den|toi|-)\s*$').hasMatch(between)) {
          if (i < last) return invalid;
          included.addAll([for (var n = last; n < i; n++) n]);
        }
        included.add(i);
      }
      end = m.end;
      last = i;
    }
    if (matches.isNotEmpty) {
      if (included.isEmpty && text.contains('khong phai')) return invalid;
      if (included.isEmpty) {
        included.addAll(switch (text) {
          _ when text.contains('buoi sang') => [0, 1],
          _ when text.contains('buoi chieu') => [2, 3],
          _ => [0, 1, 2, 3],
        });
      }
      included.removeAll(excluded);
      if (included.isEmpty) return invalid;
      if (included.length == 1) {
        return (
          shift: RoomSearchShift
              .values[RoomSearchShift.ca1.index + included.single],
          indices: const <int>[],
        );
      }
      return (
        shift: RoomSearchShift.all,
        indices: List<int>.unmodifiable(included),
      );
    }
    final shift = _period();
    return (
      shift: shift,
      indices:
          shift == RoomSearchShift.all &&
              !RegExp(r'\b(?:ca ngay|moi ca)\b').hasMatch(text)
          ? previous?.shiftIndices ?? const <int>[]
          : const <int>[],
    );
  }

  RoomSearchShift? _period() {
    final timeWords = text.replaceAll(RegExp(r'\b(?:doi|chuyen) sang\b'), ' ');
    final morning = RegExp(r'\bsang\b').hasMatch(timeWords);
    final afternoon = RegExp(r'\bchieu\b').hasMatch(timeWords);
    final clock = RegExp(
      r'\b(\d{1,2})(?:(?::|h)(\d{2})|h| gio)?\s*(am|pm)\b|\b(\d{1,2})(?:h|:| gio)(\d{2})?\b',
    ).allMatches(timeWords).lastOrNull;
    int? clockShift;
    if (clock != null) {
      var hour = int.parse(clock[1] ?? clock[4]!);
      final minute = int.parse(clock[2] ?? clock[5] ?? '0');
      final period = clock[3];
      if (period == 'pm' && hour < 12 ||
          period == null && afternoon && hour < 7) {
        hour += 12;
      }
      if (period == 'am' && hour == 12) hour = 0;
      final time = hour * 60 + minute;
      int minutes(String value) =>
          int.parse(value.substring(0, 2)) * 60 + int.parse(value.substring(3));
      if (minute < 60) {
        for (var i = 0; i < bookingStartTimes.length; i++) {
          if (time >= minutes(bookingStartTimes[i]) &&
              time < minutes(bookingEndTimes[i])) {
            clockShift = i;
            break;
          }
        }
      }
    }
    return switch (text) {
      _ when clockShift != null =>
        RoomSearchShift.values[RoomSearchShift.ca1.index + clockShift],
      _ when clock != null => null,
      _ when RegExp(r'buoi toi|toi nay|\d\s*(?:h\b|gio)').hasMatch(text) =>
        null,
      _ when text.contains('ca ngay') || text.contains('moi ca') =>
        RoomSearchShift.all,
      _ when RegExp(r'\b(?:ca cuoi|luot cuoi buoi)\b').hasMatch(text) =>
        RoomSearchShift.ca4,
      _ when morning && !afternoon => RoomSearchShift.morning,
      _ when text.contains('trua') => RoomSearchShift.ca3,
      _ when afternoon && !morning => RoomSearchShift.afternoon,
      _ when RegExp(r'\bca\s+chua\b').hasMatch(text) => null,
      _ => previous?.shift,
    };
  }

  // A target size replaces the total. Only explicit additions/subtractions
  // are relative to the previous group.
  static final _targetSize = RegExp(
    r'\b(?:(?:si so|quy mo (?:lop|nhom))\s+(?:(?:hien tai|bay gio|lop|nhom)\s+)?(?:la |con |thanh |len |xuong |(?:tang|giam|doi) (?:len|xuong|con|thanh) )?|(?:tang len|giam (?:xuong|con)|doi thanh)\s+)(\d+)\b(?!\s*(?:ca|gio|phong|may|%|phan tram))',
  );

  static int? targetSize(String text) {
    final match = _targetSize.allMatches(text).lastOrNull;
    if (match == null) return null;
    if (!text.contains('si so') &&
        !text.contains('quy mo') &&
        !RegExp(r'^\s*(?:em|ban|sv|sinh vien|nguoi|dua)\b')
            .hasMatch(text.substring(match.end))) {
      return null;
    }
    return int.tryParse(match[1]!);
  }

  int? get people {
    final target = targetSize(this.text);
    if (target != null) return target;
    final text = this.text
        .replaceAll(_negativeCount, ' ')
        .replaceAll(RegExp(r'\bca\s*\d+\b'), ' ')
        .replaceAll(RegExp(r'\b(?:dua|mang)\b'), 'nguoi')
        .replaceAllMapped(RegExp(r'\b(\d+) chuc\b'), (m) => '${m[1]}0')
        .replaceAll('hai chuc', 'hai muoi');
    final delta = RegExp(
      r'\b(them|bot|giam|tang)(?: di| them)? (\d+)\s*(?:nguoi|ban|sv|sinh vien|em)\b',
    ).allMatches(text).lastOrNull;
    if (delta != null) {
      final base = previous?.people;
      final amount = int.tryParse(delta[2]!);
      if (base == null || amount == null) return null;
      return base +
          (delta[1] == 'bot' || delta[1] == 'giam' ? -amount : amount);
    }
    final numeric = RegExp(r'\b(\d+)\s*(?:nguoi|ban|sinh vien|sv|em)\b')
        .allMatches(text)
        .lastOrNull;
    const values = {
      'mot': 1,
      'hai': 2,
      'ba': 3,
      'bon': 4,
      'tu': 4,
      'nam': 5,
      'lam': 5,
      'sau': 6,
      'bay': 7,
      'tam': 8,
      'chin': 9,
      'muoi': 10,
    };
    final units = values.keys.where((word) => word != 'muoi').join('|');
    final spoken = RegExp(
      '\\b(?:($units) muoi(?: ($units))?|muoi(?: ($units))?|($units)) '
      '(?:nguoi|ban|sinh vien|sv|em)\\b',
    ).allMatches(text).lastOrNull;
    if (numeric != null && (spoken == null || numeric.start > spoken.start)) {
      return int.tryParse(numeric[1]!);
    }
    if (spoken == null) return null;
    return (values[spoken[1]] ?? (spoken[4] == null ? 1 : 0)) * 10 +
        (values[spoken[2] ?? spoken[3] ?? spoken[4]] ?? 0);
  }
}
