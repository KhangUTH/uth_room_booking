import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_privacy.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';

class LabHelpChatRepository implements ChatRepository {
  const LabHelpChatRepository(
    this.local,
    this.role, {
    this.incidents,
    this.bookings,
  });

  final ChatRepository local;
  final UserRole role;
  final IncidentReportStore? incidents;
  final BookingController? bookings;
  Future<int?> _readMinimum() async {
    try {
      return await bookings?.minimumForGroup() ??
          BookingController.minimumStudentCount;
    } catch (_) {
      return null;
    }
  }

  bool get _liveGroups => bookings?.liveGroups == true;

  static ChatReply? personLookupReply(ChatMessage message) {
    if (message.image != null || message.room != null) return null;
    final text = normalizeBookingQuestion(message.text);
    final afterLookup = message.previousTopic == ChatTopic.personLookup;
    final match =
        RegExp(
          r'\b(?:check|kiem tra|tra cuu|tim hieu|tim|xem) (?:thong tin (?:ve )?|ve )?'
          r'(giang vien|sinh vien|ky thuat vien)(?: (.*))?$',
        ).firstMatch(text) ??
        (afterLookup
            ? RegExp(r'^(giang vien|sinh vien|ky thuat vien)(?: (.*))?$')
                  .firstMatch(text)
            : null);
    final words = message.text.trim().split(RegExp(r'\s+'));
    if (match?.group(1) == 'sinh vien' &&
        !RegExp(r'^(?:uth|cua truong|nam|lop|khoa|cua minh)\b')
            .hasMatch(match?.group(2) ?? '')) {
      return ChatHistoryPrivacy.otherAccountReply;
    }
    final nameFollowUp =
        afterLookup &&
        words.length >= 2 &&
        words.length <= 6 &&
        words.every(
          (word) =>
              word.isNotEmpty &&
              word[0] == word[0].toUpperCase() &&
              word[0] != word[0].toLowerCase() &&
              word != word.toUpperCase() &&
              !RegExp(r'[\d?!.,]').hasMatch(word),
        );
    final publicDetail = RegExp(
      r'\b(?:khoa nao|thuoc khoa|don vi cong tac|dang cong tac|giang day|'
      r'chuc danh|thong tin cong khai|co cong tac)\b',
    ).hasMatch(text);
    if (publicDetail &&
        (match != null ||
            afterLookup &&
                !RegExp(r'\b(?:uth|truong|phong may|thiet bi)\b')
                    .hasMatch(text))) {
      return const ChatReply(
        ChatReplyType.text,
        'Mình chưa có danh bạ giảng viên hoặc sinh viên đã xác minh để tra theo tên. '
        'Bạn có thể kiểm tra thông tin công khai trên website của trường hoặc liên hệ khoa phụ trách nhé.',
        topic: ChatTopic.personLookup,
      );
    }
    if (match == null && !nameFollowUp) return null;
    final person = switch (match?.group(1)) {
      'giang vien' => 'giảng viên',
      'sinh vien' => 'sinh viên',
      'ky thuat vien' => 'kỹ thuật viên',
      _ => 'người',
    };
    final target = match?.group(2)?.trim() ?? '';
    final hasName =
        nameFollowUp ||
        target.isNotEmpty &&
            !RegExp(
              r'^(?:nay|do|ay|kia|giup minh|gium|minh|nhe|voi|uth|cua truong)(?: .*)?$',
            ).hasMatch(target);
    return ChatReply(
      ChatReplyType.text,
      hasName
          ? 'Bạn muốn biết $person này thuộc khoa nào hay thông tin công khai nào khác? Mình chỉ hỗ trợ thông tin có nguồn UTH, không tra cứu hồ sơ riêng.'
          : 'Bạn muốn kiểm tra thông tin gì về $person này vậy? Bạn cho mình biết tên và điều cần tìm nhé, chẳng hạn khoa hoặc đơn vị công tác.',
      topic: ChatTopic.personLookup,
    );
  }

  static bool canAnswerOverview(ChatMessage message) {
    if (message.image != null || message.room != null) {
      return false;
    }
    final text = normalizeBookingQuestion(message.text);
    if (message.previousTopic == ChatTopic.labHelp &&
        RegExp(
          r'^(?:(?:minh muon biet|cho minh xem|cho minh biet|xem|noi ve) )?'
          r'(?:tat ca|toan bo|het)(?: (?:cac chuc nang|thong tin|di|nhe|voi|a))*$',
        ).hasMatch(text)) {
      return true;
    }
    return RegExp(r'\buth lab\b').hasMatch(text) &&
        (RegExp(
              r'\b(?:gioi thieu|tong quan|la gi|dung de lam gi|lam duoc gi|'
              r'co (?:nhung )?(?:chuc nang|tinh nang|gi))\b',
            ).hasMatch(text) ||
            RegExp(
              r'\b(?:(?:huong dan(?: (?:minh|toi|em))?(?: cach)?|cach) '
              r'(?:su dung|dung) (?:ung dung |app )?uth lab|'
              r'(?:su dung|dung) (?:ung dung |app )?uth lab (?:nhu the nao|the nao|ra sao)|'
              r'uth lab (?:su dung|dung) (?:nhu the nao|the nao|ra sao))'
              r'(?: (?:voi|minh|nhe|nha|a|duoc khong))*$',
            ).hasMatch(text) ||
            RegExp(
              r'^(?:tim hieu|tat ca|toan bo) (?:ve )?(?:ung dung |app )?uth lab$',
            ).hasMatch(text)) &&
        !RegExp(r'\b(?:so sanh|khac gi|phan biet)\b').hasMatch(text);
  }

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (personLookupReply(message) case final lookup?) return lookup;
    if (canAnswerOverview(message)) {
      final text = normalizeBookingQuestion(message.text);
      final detailed =
          !text.contains('uth lab') ||
          RegExp(r'\b(?:tat ca|toan bo|chi tiet|chuc nang|tinh nang)\b')
              .hasMatch(text);
      return _overview(
        detailed: detailed,
        minimum: detailed && role == UserRole.student
            ? await _readMinimum()
            : null,
      );
    }
    if (message.image != null || message.room != null) {
      return local.replyTo(message);
    }
    final text = normalizeBookingQuestion(message.text);
    if (RegExp(
      r'^(?:xin chao|chao|hello|hi)(?: uth ai| ban)?(?: ban khoe khong)?$',
    ).hasMatch(text)) {
      return const ChatReply(
        ChatReplyType.text,
        'Chào bạn! Bạn muốn mình giúp gì trong UTH Lab?',
      );
    }
    if (RegExp(
      r'^(?:(?:cho minh|minh muon|toi muon|minh|toi|em) )?'
      r'(?:(?:xem|kiem tra) )?lich(?: dang ky)?(?: o dau)?$',
    ).hasMatch(text)) {
      return ChatReply(
        ChatReplyType.unknown,
        role == UserRole.technician
            ? 'Bạn muốn xem việc chờ nhận, đang xử lý hay đã hoàn tất?'
            : 'Bạn muốn xem lịch đã đăng ký hay tìm phòng, thiết bị còn trống?',
        topic: ChatTopic.labHelp,
      );
    }
    if (RegExp(
      r'^(?:(?:ban|hay|cho minh) )?(?:liet ke|ke ten|xem danh sach)'
      r'(?: (?:tat ca|toan bo|het|giup minh|cho minh|nhe|voi|di))*$',
    ).hasMatch(text)) {
      return const ChatReply(
        ChatReplyType.unknown,
        'Bạn muốn mình liệt kê nội dung nào?',
      );
    }
    final reportNumbers = message.previousReportNumbers;
    final choice = reportNumbers.isEmpty ? null : _reportChoice(text);
    final refersToOneReport =
        reportNumbers.length == 1 &&
        RegExp(
          r'^(?:(?:con|the|vay) )?(?:cai do|bao cao do|cai nay|bao cao nay)(?: (?:thi sao|sao roi|toi dau roi|xong chua|da xong chua))?$',
        ).hasMatch(text);
    if (role != UserRole.technician &&
        (choice != null ||
            refersToOneReport ||
            (RegExp(r'\b(?:bao cao|su co|sc ?\d+)\b').hasMatch(text) &&
                RegExp(
                  r'\b(?:trang thai|tien do|sao roi|toi dau|ai nhan|xu ly chua|xong chua|da xong|hoan tat|cua minh|cua toi)\b|^sc ?\d+$',
                ).hasMatch(text)))) {
      if (choice != null && (choice < 1 || choice > reportNumbers.length)) {
        return ChatReply(
          ChatReplyType.text,
          'Bạn chọn từ 1 đến ${reportNumbers.length} trong danh sách, hoặc gửi mã báo cáo nhé.',
          reportNumbers: reportNumbers,
        );
      }
      return _reportStatus(
        choice != null
            ? reportNumbers[choice - 1]
            : refersToOneReport
            ? reportNumbers.single
            : int.tryParse(RegExp(r'\bsc ?(\d+)\b').firstMatch(text)?[1] ?? ''),
      );
    }

    final asksHelp = RegExp(
      r'\b(?:huong dan|cach|lam sao|the nao|o dau|bao nhieu nguoi|toi thieu|can may|vi sao|tai sao)\b',
    ).hasMatch(text);
    if (!asksHelp) return local.replyTo(message);
    final asksMinimum =
        text.contains('phong') &&
        RegExp(r'bao nhieu nguoi|toi thieu|can may nguoi').hasMatch(text);
    final asksBooking = RegExp(r'dat phong|dang ky phong').hasMatch(text);
    int? minimum;
    if (role == UserRole.student && (asksMinimum || asksBooking)) {
      minimum = await _readMinimum();
      if (minimum == null) {
        return const ChatReply(
          ChatReplyType.text,
          'Chưa tải được quy định đặt phòng. Bạn thử lại nhé.',
          topic: ChatTopic.labHelp,
        );
      }
    }
    final answer = switch (text) {
      _ when text.contains('thong bao') =>
        'Để nhận thông báo khi app ở nền trên Android:\n'
            '1. Vào Cá nhân và bật Nhận thông báo.\n'
            '2. Cho phép thông báo trong cài đặt điện thoại.\n\n'
            'Trong app, bạn vẫn xem cập nhật qua biểu tượng chuông.',
      _
          when RegExp(r'\bhuy\b').hasMatch(text) &&
              text.contains('dang ky') &&
              role != UserRole.technician =>
        'Bạn có thể hủy đăng ký đang chờ duyệt.\n'
            '1. Vào Lịch → Của tôi và mở đăng ký.\n'
            '2. Chọn Hủy đăng ký rồi xác nhận.',
      _
          when RegExp(r'bao cao|bao su co').hasMatch(text) &&
              role != UserRole.technician =>
        'Bạn có thể gửi sự cố ngay trong tab Báo cáo.\n'
            '1. Chọn phòng hoặc thiết bị gặp sự cố.\n'
            '2. Mô tả sự cố và đính kèm một ảnh nếu có.\n'
            '3. Gửi báo cáo.\n\n'
            'Theo dõi tiến độ trong Báo cáo của tôi.',
      _ when text.contains('bao tri') && role == UserRole.technician =>
        'Bạn gửi đề xuất từ Trang chủ → Đề xuất bảo trì.\n'
            '1. Chọn phòng hoặc thiết bị.\n'
            '2. Ghi lý do và gửi để quản trị viên xem xét.',
      _
          when RegExp(r'cong viec|nhan viec').hasMatch(text) &&
              role == UserRole.technician =>
        'Bạn xử lý sự cố trong tab Công việc.\n'
            '1. Mở một sự cố chờ nhận và chọn Nhận việc.\n'
            '2. Khi xử lý xong, mở lại công việc và chọn Hoàn tất.',
      _
          when text.contains('thiet bi') &&
              text.contains('dang ky') &&
              role != UserRole.technician =>
        'Bạn đăng ký sử dụng ở Lịch → Thiết bị.\n'
            '1. Chọn ngày, ca và thiết bị còn trống.\n'
            '2. Xác nhận đăng ký.\n\n'
            'Theo dõi kết quả duyệt ở Lịch → Của tôi.',
      _ when role == UserRole.student && asksMinimum =>
        'Nhóm sinh viên cần ít nhất $minimum người để đăng ký phòng máy.',
      _ when asksBooking && role == UserRole.student =>
        'Bạn đăng ký ở Lịch → Phòng máy.\n'
            '1. Chọn ngày, ca và phòng còn trống.\n'
            '2. Chọn số người và xác nhận. Nhóm cần ít nhất $minimum người, tính cả trưởng nhóm.\n\n'
            '${_liveGroups ? '3. Chia sẻ mã mời nhóm trong thời gian giữ chỗ. Khi đủ thành viên, phiếu chuyển sang Chờ duyệt.\n\n' : ''}'
            'Nếu gặp lỗi, cho mình biết ngày, ca và thông báo bạn thấy nhé.',
      _ when asksBooking && role == UserRole.teacher =>
        'Bạn đăng ký buổi thực hành ở Lịch → Phòng máy.\n'
            '1. Chọn ngày, ca và phòng còn trống.\n'
            '2. Chọn lớp học phần và xác nhận.\n\n'
            'Nếu gặp lỗi, cho mình biết phòng, ca và thông báo bạn thấy nhé.',
      _ => null,
    };
    return answer == null
        ? local.replyTo(message)
        : ChatReply(ChatReplyType.text, answer, topic: ChatTopic.labHelp);
  }

  static int? _reportChoice(String text) {
    final match = RegExp(
      r'^(?:(?:the|vay|con|xem|cho minh xem|minh chon) )*'
      r'(?:(?:cai|muc|bao cao) )?(dau tien|thu nhat|thu hai|thu ba|thu tu|thu nam|'
      r'(?:so |thu )?\d{1,2})(?: (?:thi sao|sao roi|toi dau roi|xong chua|nhe|di|a))?$',
    ).firstMatch(text);
    final value = match?[1];
    return switch (value) {
      'dau tien' || 'thu nhat' => 1,
      'thu hai' => 2,
      'thu ba' => 3,
      'thu tu' => 4,
      'thu nam' => 5,
      final String word => int.tryParse(word.split(' ').last),
      _ => null,
    };
  }

  Future<ChatReply> _reportStatus(int? number) async {
    final store = incidents;
    if (store == null) {
      return const ChatReply(
        ChatReplyType.text,
        'Bạn có thể xem các sự cố đã gửi trong Báo cáo → Báo cáo của tôi.',
      );
    }
    final rows = number == null
        ? await store.history()
        : [?await store.reportByNumber(number)];
    if (rows.isEmpty) {
      return const ChatReply(
        ChatReplyType.text,
        'Mình chưa thấy báo cáo phù hợp trong tài khoản của bạn.',
        retainsContext: true,
      );
    }
    String reportCode(int value) => 'SC-${value.toString().padLeft(4, '0')}';
    if (rows.length > 1) {
      final visible = rows.take(5).toList();
      return ChatReply(
        ChatReplyType.text,
        [
          'Bạn muốn xem báo cáo nào? Bạn có thể nói số thứ tự hoặc mã báo cáo.',
          for (final (index, row) in visible.indexed)
            '${index + 1}. ${reportCode(row.report.id)} · ${row.report.title}',
          if (rows.length > visible.length)
            '\nXem các mã còn lại trong Báo cáo của tôi.',
        ].join('\n'),
        reportNumbers: visible.map((row) => row.report.id).toList(),
      );
    }
    final row = rows.single;
    return ChatReply(
      ChatReplyType.text,
      'Báo cáo ${reportCode(row.report.id)} hiện có trạng thái: ${row.status.label}.',
      reportNumbers: [row.report.id],
      reportStatus: (
        number: row.report.id,
        title: row.report.title,
        status: row.status,
        asset: row.report.asset.trim(),
        submittedAt: row.report.submittedAt,
      ),
    );
  }

  ChatReply _overview({required bool detailed, required int? minimum}) {
    final booking = switch (role) {
      UserRole.student =>
        'Xem chỗ trống, đặt theo ca.'
            '${minimum != null ? ' Đặt phòng máy cần nhóm từ $minimum người.' : ''}',
      UserRole.teacher =>
        'Xem chỗ trống, đặt phòng cho lớp học phần hoặc đặt thiết bị theo ca.',
      UserRole.technician => null,
    };
    final features = [
      if (booking != null) ...[
        'Đặt phòng & thiết bị — $booking',
        'Lịch của tôi & lịch sử — Xem kết quả duyệt, hủy đơn, tra lượt đã dùng.',
        'Báo cáo sự cố — Gửi mô tả kèm ảnh, theo dõi xử lý.'
            '${detailed && role == UserRole.teacher ? ' Chọn cần hỗ trợ ngay nếu đang trong giờ dạy.' : ''}',
      ] else ...[
        'Công việc — Lọc, nhận và cập nhật tiến độ xử lý sự cố.',
        'Phòng & thiết bị phụ trách — Xem danh mục tài sản từ Trang chủ.',
        'Đề xuất bảo trì — Gửi đề xuất và theo dõi kết quả duyệt.',
      ],
      'Thông báo — Cập nhật về lịch, sự cố và công việc.',
      'Cá nhân — Quản lý hồ sơ, mật khẩu, quyền và tùy chọn thông báo.',
      'UTH AI — Hỏi hoặc dùng micro để tra cứu nhanh. Xem lại hội thoại trong menu chat.',
    ];
    return ChatReply(
      ChatReplyType.text,
      [
        'UTH Lab là ứng dụng quản lý phòng máy, thiết bị và sự cố tại cơ sở 3 của UTH.',
        for (final (index, feature) in features.indexed)
          '${index + 1}. $feature',
        if (detailed && role == UserRole.technician)
          '\nMở từng công việc để xem ảnh và chi tiết sự cố.',
      ].join('\n'),
      topic: ChatTopic.labHelp,
    );
  }
}
