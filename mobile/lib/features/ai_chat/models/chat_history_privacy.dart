import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';

abstract final class ChatHistoryPrivacy {
  static const hiddenText = 'Nội dung nhạy cảm đã được ẩn.';
  static const reply = ChatReply(
    ChatReplyType.text,
    'Bạn hãy bỏ mật khẩu, mã xác thực hoặc thông tin cá nhân rồi gửi lại nhé.',
  );
  static const otherAccountReply = ChatReply(
    ChatReplyType.text,
    'Vì lý do bảo mật, mình không thể tra cứu thông tin riêng của sinh viên khác. '
    'Mình có thể giúp bạn xem thông tin và lịch của chính tài khoản bạn đang đăng nhập.',
  );

  static const teacherReply = ChatReply(
    ChatReplyType.text,
    'Vì lý do bảo mật, mình không thể tra cứu thông tin riêng của giảng viên. '
    'Mình có thể giúp bạn xem lịch của chính tài khoản bạn đang đăng nhập.',
  );
  static const userReply = ChatReply(
    ChatReplyType.text,
    'Vì lý do bảo mật, mình không thể tra cứu thông tin riêng của người khác. '
    'Mình có thể giúp bạn xem lịch của chính tài khoản bạn đang đăng nhập.',
  );
  static final _teacher = RegExp(
    r'\b(?:giang vien|gv|thay|co (?:do|kia|ay))\b',
  );
  static final _reference = RegExp(
    r'\b(?:ban|bn|nguoi|sinh vien|sv|thg|co|thay|giang vien|gv) (?:do|kia|ay|nay|khac)\b|'
    r'\b(?:thg|thang|ban|bn|sv) ngoi may \d+\b',
  );
  static final _studentLookup = RegExp(
    r'\b(?:check|tra cuu|kiem tra|tim|xin|xem|in4|info|inf|thong tin) '
    r'(?:(?:giup|gium|cua|ve|ban) )*(?:sinh vien|sv) '
    r'(?!uth\b|nam\b|lop\b|khoa\b|cua\b|co\b|duoc\b|dang\b|can\b|tai\b|o\b|la\b|truong uth\b)'
    r'(?:nay|do|kia|khac|ay|[a-z]$|[a-z]+ [a-z]+(?: [a-z]+){0,3}$)',
  );
  static const _aliases =
      r'ma so sinh vien|ma sv|msv|cmnd|tai khoan|in4|info|inf|acc|tk|fb|zl|zalo';
  static final _field = RegExp('\\b$_privateFields\\b');
  static const _privateFields =
      '(?:$_aliases|'
      r'(?:thong tin(?: ca nhan| rieng tu)?|du lieu(?: ca nhan| rieng tu)?|'
      r'lien he|so dien thoai|sdt|email|mssv|ma sinh vien|ma giang vien|'
      r'ho ten|ten day du|dia chi|cccd|so can cuoc|ho so|'
      r'lich(?: dat phong| dang ky| ca nhan| su)?|don dang ky|bao cao|'
      r'thong bao|hop thu|cong viec|de xuat bao tri))';
  static const _otherAccount =
      r'(?:nguoi khac|nguoi dung khac|tai khoan khac|'
      r'(?:sinh vien|giang vien|ky thuat vien) khac)';
  static const _namedAccount =
      r'(?:sinh vien|giang vien|ky thuat vien|nguoi dung|tai khoan)\s+'
      r'(?!uth\b|cua\b|nam\b|khoa\b|lop\b|truong\b|tai\b|o\b|thuoc\b|'
      r'co\b|can\b|duoc\b|hien\b|nay\b|minh\b|toi\b|em\b|ban\b|dang\b)[a-z0-9]+';
  static final _otherAccountRequest = RegExp(
    '\\b$_privateFields\\b.{0,80}\\b(?:$_otherAccount|cua\\s+$_namedAccount)\\b|'
    '\\b$_otherAccount\\b.{0,60}\\b$_privateFields\\b',
  );
  static final _personDetailRequest = RegExp(
    r'^(?:(?:cho|minh|ban|toi|em|xem|check|kiem tra|tra cuu|biet|muon|can) )*'
    '(?:$_aliases|'
    r'email|sdt|so dien thoai|mssv|ma sinh vien|ma giang vien|'
    r'ho so|lich(?: dat phong| dang ky| ca nhan| su)?|dia chi nha|thong tin rieng tu)'
    r'(?: (?:cua |ve )?(?:nguoi nay|nguoi do|co ay|thay ay|giang vien nay|sinh vien nay))?'
    r'(?: (?:gi|nao|la gi|bao nhieu|thi sao|duoc khong|nhe|gium|minh))*$',
  );
  static final _personLookupPrivateRequest = RegExp(
    r'\b(?:check|kiem tra|tra cuu|xem) (?:ve )?(?:giang vien|sinh vien|ky thuat vien)\b'
    r'.{0,80}\b(?:email|sdt|so dien thoai|mssv|ma sinh vien|ma giang vien|'
    r'ho so|lich (?:dat phong|dang ky|ca nhan|su)|dia chi nha|thong tin rieng tu)\b',
  );

  static bool asksOtherAccountData(
    String text, {
    bool afterPersonLookup = false,
  }) {
    final normalized = normalizeBookingQuestion(_normalized(text));
    return _studentLookup.hasMatch(normalized) ||
        (_field.hasMatch(normalized) && _reference.hasMatch(normalized)) ||
        _otherAccountRequest.hasMatch(normalized) ||
        _personLookupPrivateRequest.hasMatch(normalized) ||
        (afterPersonLookup && _personDetailRequest.hasMatch(normalized));
  }

  static ChatReply? refusal(
    String text, {
    bool afterPersonLookup = false,
    bool teacherContext = false,
  }) {
    if (!asksOtherAccountData(text, afterPersonLookup: afterPersonLookup)) {
      return null;
    }
    final question = normalizeBookingQuestion(text);
    if (_teacher.hasMatch(question)) return teacherReply;
    if (RegExp(r'\b(?:ky thuat vien|nguoi khac|nguoi dung|tai khoan khac)\b')
        .hasMatch(question)) {
      return userReply;
    }
    if (teacherContext &&
        !RegExp(r'\b(?:sinh vien|sv|mssv|msv)\b').hasMatch(question)) {
      return teacherReply;
    }
    return otherAccountReply;
  }

  static final _privateContext = RegExp(
    r'\b(?:sv|gv|sinh vien|giang vien|mssv|msv|sdt|cccd|cmnd|email|otp|token|'
    r'mat khau|password|api key|tai khoan|ho ten|ten toi|ten minh|bao cao|lich cua|'
    r'dat phong|ho so|dia chi nha|so dien thoai|zalo|fb|https?)\b',
  );

  // Send only complete public exchanges. Never serialize cards or personal records.
  static List<Map<String, String>> publicHistory(
    Iterable<ChatMessage> newestFirst,
  ) {
    final history = <Map<String, String>>[];
    for (final turn in newestFirst.toList().reversed) {
      final answer = turn.reply;
      if (answer == null ||
          turn.image != null ||
          turn.hadImage ||
          (answer.topic != ChatTopic.university &&
              answer.topic?.isUniversityCatalog != true)) {
        continue;
      }
      if ([turn.text, answer.text].any(
        (value) =>
            value.isEmpty ||
            value.length > 1000 ||
            value.contains('•••') ||
            containsSensitiveText(value) ||
            asksOtherAccountData(value) ||
            _privateContext.hasMatch(normalizeBookingQuestion(value)),
      )) {
        continue;
      }
      history.add({'role': 'user', 'content': turn.text});
      history.add({'role': 'assistant', 'content': answer.text});
    }
    return history;
  }

  static final _sensitive = RegExp(
    r'[^\s@]+@[^\s@]+\.[^\s@]+|'
    r'(?<!\d)\d(?:[ .-]?\d){5,}(?!\d)|'
    r'\b(?:AIza[\w-]{20,}|sb_(?:secret|publishable)_[\w-]{12,}|sk-[\w-]{12,}|'
    r'gh[pousr]_[\w-]{12,}|eyJ[\w-]+\.[\w-]+\.[\w-]+)\b|'
    r'-----BEGIN [A-Z ]*PRIVATE KEY-----|'
    r'(?:m[ậa]t kh[ẩa]u|pass(?:word|phrase)?|api[ _-]?key|secret(?: key)?|'
    r'(?:access |refresh )?token|otp|m[ãa] x[áa]c th[ựu]c|cccd|'
    r'(?:mssv|msv|m[ãa] (?:s[ốo] )?(?:sinh vi[êe]n|sv))'
    r'(?!\s+l[àa]\s+(?:j|g[ìi])(?:\s+(?:v|v[ậa]y))?[?!. ]*$))'
    r'\s*(?:(?:c[ủu]a (?:t[ôo]i|m[ìi]nh|em)\s*)?(?:l[àa]\s+|[:=]\s*)|'
    r'(?=\S{8,}(?:\s|$))\s+)\S+',
    caseSensitive: false,
    unicode: true,
  );

  static String _normalized(String text) => String.fromCharCodes(
    text.runes.map(
      (rune) => rune >= 0xff01 && rune <= 0xff5e ? rune - 0xfee0 : rune,
    ),
  ).replaceAll(RegExp(r'[\u200b-\u200d\ufeff]'), '');

  static bool containsSensitiveText(String text) =>
      _sensitive.hasMatch(_normalized(text));

  static Map<String, dynamic> scrub(Map<String, dynamic> payload) {
    final text = payload['text'];
    if (text is String && containsSensitiveText(text)) {
      final normalized = _normalized(text);
      // A private key may span multiple lines beyond its opening marker.
      final masked = normalized.toUpperCase().contains('PRIVATE KEY-----')
          ? hiddenText
          : normalized.replaceAll(_sensitive, '•••');
      final refusal = payload['reply'];
      final safeReply = switch (refusal) {
        {'text': final value} when value == otherAccountReply.text =>
          otherAccountReply,
        {'text': final value} when value == teacherReply.text => teacherReply,
        {'text': final value} when value == userReply.text => userReply,
        _ => reply,
      };
      return {
        'text': masked.trim() == '•••' ? hiddenText : masked,
        'reply': {'type': safeReply.type.name, 'text': safeReply.text},
      };
    }
    return payload;
  }
}
