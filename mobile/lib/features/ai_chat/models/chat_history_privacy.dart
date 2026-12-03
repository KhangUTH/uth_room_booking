import 'chat_message.dart';

abstract final class ChatHistoryPrivacy {
  static const hiddenText = 'Nội dung nhạy cảm đã được ẩn.';
  static const reply = ChatReply(
    ChatReplyType.text,
    'Bạn hãy bỏ mật khẩu, mã xác thực hoặc thông tin cá nhân rồi gửi lại nhé.',
  );

  static final _sensitive = RegExp(
    r'[^\s@]+@[^\s@]+\.[^\s@]+|'
    r'(?<!\d)\d(?:[ .-]?\d){5,}(?!\d)|'
    r'\b(?:AIza[\w-]{20,}|sb_(?:secret|publishable)_[\w-]{12,}|sk-[\w-]{12,}|'
    r'gh[pousr]_[\w-]{12,}|eyJ[\w-]+\.[\w-]+\.[\w-]+)\b|'
    r'-----BEGIN [A-Z ]*PRIVATE KEY-----|'
    r'(?:m[ậa]t kh[ẩa]u|pass(?:word|phrase)?|api[ _-]?key|secret(?: key)?|'
    r'(?:access |refresh )?token|otp|m[ãa] (?:x[áa]c th[ựu]c|sinh vi[êe]n)|cccd|mssv)'
    r'\s*(?:(?:c[ủu]a (?:t[ôo]i|m[ìi]nh|em)\s*)?(?:l[àa]\s+|[:=]\s*)|'
    r'(?=\S{8,}(?:\s|$))\s+)\S+',
    caseSensitive: false,
    unicode: true,
  );

  static bool containsSensitiveText(String text) => _sensitive.hasMatch(
    String.fromCharCodes(
      text.runes.map(
        (rune) => rune >= 0xff01 && rune <= 0xff5e ? rune - 0xfee0 : rune,
      ),
    ).replaceAll(RegExp(r'[\u200b-\u200d\ufeff]'), ''),
  );

  static Map<String, dynamic> scrub(Map<String, dynamic> payload) {
    final text = payload['text'];
    if (text is String && containsSensitiveText(text)) {
      return {
        'text': hiddenText,
        'reply': {'type': reply.type.name, 'text': reply.text},
      };
    }
    return payload;
  }
}
