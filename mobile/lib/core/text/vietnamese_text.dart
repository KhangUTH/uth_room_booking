const _vietnameseLetters = {
  'a': 'àáảãạăằắẳẵặâầấẩẫậ',
  'e': 'èéẻẽẹêềếểễệ',
  'i': 'ìíỉĩị',
  'o': 'òóỏõọôồốổỗộơờớởỡợ',
  'u': 'ùúủũụưừứửữự',
  'y': 'ỳýỷỹỵ',
  'd': 'đ',
};

final _letterPattern = RegExp(
  '[${_vietnameseLetters.values.join()}\\u0300-\\u036f]',
);
final _lettersWithoutMarks = {
  for (final entry in _vietnameseLetters.entries)
    for (final letter in entry.value.split('')) letter: entry.key,
};

String foldVietnamese(String input) => input.toLowerCase().replaceAllMapped(
  _letterPattern,
  (match) => _lettersWithoutMarks[match[0]] ?? '',
);
