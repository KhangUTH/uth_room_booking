import 'package:uth_room_booking/core/text/vietnamese_text.dart';

const _equipmentAliases = {
  'headset': 'tai nghe',
  'mic': 'micro',
  'o dien': 'o cam',
};

final _spokenShift = RegExp(
  r'\bca\s+(một|mot|hai|ba|bốn|bon|tư|tu)(?=$|[\s,.!?…])',
  caseSensitive: false,
);

String foldBookingShiftWords(String question) => foldVietnamese(
  question.replaceAllMapped(_spokenShift, (match) {
    final shift = switch (foldVietnamese(match[1]!)) {
      'mot' => 1,
      'hai' => 2,
      'ba' => 3,
      _ => 4,
    };
    return 'ca $shift';
  }),
);

String normalizeBookingQuestion(String input) {
  final text = foldVietnamese(input);
  return text.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').replaceAllMapped(
    RegExp(r'\b(h|i|kr|dm) (\d{2,4})\b'),
    (match) {
      return '${match[1]}${match[2]}';
    },
  ).trim();
}

String? courseCodeIn(String question) =>
    RegExp(r'\blop(?: hoc phan)? ([a-z]+\d+[a-z0-9]*)\b')
        .allMatches(normalizeBookingQuestion(question))
        .lastOrNull?[1]
        ?.toUpperCase();

String? equipmentKindIn(String question) {
  final text = normalizeBookingQuestion(question);
  final match = RegExp(
    r'\b(tai nghe|headset|ban phim|chuot|micro|mic|o cam|o dien|may chieu|loa)\b',
  ).firstMatch(text);
  final kind = match?[0];
  return _equipmentAliases[kind] ?? kind;
}

String? bookingAssetMention(String question, {bool equipmentOnly = false}) {
  final normalized = normalizeBookingQuestion(question);
  final text = equipmentOnly
      ? normalized.replaceAll(RegExp(r'\b(?:o|tai|phong|toa) [hi]\d{3}\b'), ' ')
      : normalized;
  final code = RegExp(
    r'\b(?!ca\d)(?:[a-z]{1,7}\d{2,}[a-z0-9]*|\d{2,}[a-z][a-z0-9]*)\b',
  ).firstMatch(text)?[0];
  if (code != null) return code;
  if (!equipmentOnly && text.contains('thu vien')) return 'thu vien';
  final kind = equipmentKindIn(question);
  if (kind != null) return kind;
  final resource =
      RegExp(r'\b(?:phong(?: may)?|thiet bi(?: chung)?) (.+)')
          .firstMatch(text)?[1] ??
      RegExp(r'\bdon(?: dang ky)? (.+)').firstMatch(text)?[1];
  if (resource == null) return null;
  final name = resource
      .split(
        RegExp(
          r'\b(?:phong|thiet bi|cua|da|dang|duoc|bi|hien|ngay|ca|hom nay|mai|'
          r'truoc|sau|gan nhat|moi nhat|vua|trang thai|sao roi|chua|co|con|'
          r'khong|trong|nao|nay|do|cho|voi|xin|giup)\b',
        ),
      )
      .first
      .trim();
  return name.isEmpty || name == 'may' || name == 'chung' ? null : name;
}

bool bookingAssetNameMatches(String assetName, String mention) {
  final name = normalizeBookingQuestion(assetName);
  final term = normalizeBookingQuestion(mention);
  final query = _equipmentAliases[term] ?? term;
  return query.isNotEmpty &&
      (' $name '.contains(' $query ') || equipmentKindIn(assetName) == query);
}

bool bookingAssetNamedIn(String assetName, String question) =>
    ' ${normalizeBookingQuestion(question)} '.contains(
      ' ${normalizeBookingQuestion(assetName)} ',
    );
