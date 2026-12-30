import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/notifications/data/notice_store.dart';
import 'package:uth_room_booking/features/technician/controllers/maintenance_proposal_controller.dart';
import 'package:uth_room_booking/features/technician/models/maintenance_proposal.dart';

class LabActivityChatRepository implements ChatRepository {
  const LabActivityChatRepository(
    this.local,
    this.role, {
    this.notices,
    this.maintenance,
  });

  final ChatRepository local;
  final UserRole role;
  final NoticeStore? notices;
  final MaintenanceProposalController? maintenance;

  static final _help = RegExp(
    r'\b(?:cach|huong dan|lam sao|the nao|o dau|vi sao|tai sao|'
    r'(?:bat|tat) (?:nhan )?(?:thong bao|chuong)|gui de xuat|tao de xuat|huy de xuat)\b',
  );
  static final _notice = RegExp(r'\b(?:thong bao|hop thu|bieu tuong chuong)\b');
  static final _publicNotice = RegExp(
    r'\b(?:uth(?! lab\b)|(?:cua|nha) truong|truong (?:minh|co|da|chua|se)|'
    r'dai hoc giao thong|phong dao tao|'
    r'tuyen sinh|xet tuyen|diem chuan|hoc phi|lich thi|nghi tet|nghi le|'
    r'chuong trinh dao tao)\b',
  );
  static final _personalNotice = RegExp(
    r'\b(?:uth lab|trong app|tren app|ung dung|hop thu|bieu tuong chuong|'
    r'thong bao cua (?:toi|minh|em))\b',
  );
  static final _proposal = RegExp(r'\b(?:de xuat|yeu cau bao tri)\b');
  static final _otherTopic = RegExp(
    r'\b(?:lich|dang ky|dat phong|bao cao|su co|cong viec|uth|tuyen sinh)\b',
  );
  static final _latest = RegExp(r'\b(?:moi nhat|gan nhat|vua roi)\b');
  static final _unread = RegExp(r'\b(?:chua doc|thong bao moi)\b');
  static final _read = RegExp(r'\bda doc\b');
  static final _all = RegExp(r'\b(?:tat ca|toan bo|xem het)\b');
  static final _asksDecision = RegExp(
    r'\b(?:duyet (?:hay )?chua|sao roi|toi dau roi|trang thai)\b',
  );

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (message.image != null || message.room != null) {
      return local.replyTo(message);
    }
    final text = normalizeBookingQuestion(message.text);
    if (role == UserRole.technician &&
        RegExp(r'\bde xuat\b.*\bthiet bi\b').hasMatch(text) &&
        !RegExp(
          r'\b(?:duyet|trang thai|da gui|cua toi|cua minh|danh sach|huy|lich su)\b',
        ).hasMatch(text)) {
      return const ChatReply(
        ChatReplyType.text,
        'Chọn thiết bị và mô tả lý do cần bảo trì hoặc thay mới. Bạn có thể kiểm tra lại trước khi gửi.',
        topic: ChatTopic.equipmentProposal,
      );
    }
    if (_notice.hasMatch(text) &&
        _publicNotice.hasMatch(text) &&
        !_personalNotice.hasMatch(text)) {
      return local.replyTo(message);
    }
    if (_help.hasMatch(text)) return local.replyTo(message);
    final asksDecision = _asksDecision.hasMatch(text);
    final status = asksDecision ? null : _proposalStatus(text);
    final asset = bookingAssetMention(text);
    final followUp = !_otherTopic.hasMatch(text);
    final asksNotices =
        _notice.hasMatch(text) ||
        (followUp &&
            !_proposal.hasMatch(text) &&
            message.previousTopic?.isLabNotice == true &&
            (_unread.hasMatch(text) ||
                _read.hasMatch(text) ||
                _all.hasMatch(text) ||
                _latest.hasMatch(text)));
    if (asksNotices) return _readNotices(text, message.previousTopic);
    final asksProposals =
        (_proposal.hasMatch(text) && !_publicNotice.hasMatch(text)) ||
        (followUp &&
            message.previousTopic == ChatTopic.labMaintenance &&
            (asksDecision ||
                status != null ||
                asset != null ||
                _latest.hasMatch(text) ||
                _all.hasMatch(text)));
    if (asksProposals && role == UserRole.technician) {
      return _readProposals(text, status, asset);
    }
    return local.replyTo(message);
  }

  Future<ChatReply> _readNotices(String text, ChatTopic? previous) async {
    final latest = _latest.hasMatch(text);
    final topic = switch (text) {
      _ when _unread.hasMatch(text) => ChatTopic.labUnreadNotices,
      _ when _read.hasMatch(text) => ChatTopic.labReadNotices,
      _ when !_all.hasMatch(text) && latest && previous?.isLabNotice == true =>
        previous!,
      _ => ChatTopic.labNotices,
    };
    final store = notices;
    if (store == null) {
      return ChatReply(
        ChatReplyType.text,
        'Bạn mở biểu tượng chuông để xem thông báo của mình.',
        topic: topic,
      );
    }
    await store.refresh();
    if (store.loadFailed) {
      return ChatReply(
        ChatReplyType.error,
        'Mình chưa tải được thông báo. Bạn thử lại nhé.',
        topic: topic,
      );
    }
    final read = switch (topic) {
      ChatTopic.labUnreadNotices => false,
      ChatTopic.labReadNotices => true,
      _ => null,
    };
    final rows = store.notices
        .where((row) => read == null || store.read.contains(row.id) == read)
        .toList();
    final label = read == null
        ? 'thông báo'
        : read
        ? 'thông báo đã đọc'
        : 'thông báo chưa đọc';
    if (rows.isEmpty) {
      return ChatReply(ChatReplyType.text, 'Bạn chưa có $label.', topic: topic);
    }
    return ChatReply(
      ChatReplyType.text,
      [
        latest
            ? 'Thông báo gần nhất trong mục này.'
            : 'Có ${rows.length} $label trong hộp thư.',
        for (final row in rows.take(latest ? 1 : 5))
          latest ? '${row.title}\n${row.message}' : '• ${row.title}',
        if (!latest && rows.length > 5)
          'Mở biểu tượng chuông để xem các thông báo còn lại.',
      ].join('\n'),
      topic: topic,
    );
  }

  static MaintenanceStatus? _proposalStatus(String text) => switch (text) {
    _
        when RegExp(r'\b(?:cho duyet|chua (?:duoc )?duyet|dang cho)\b')
            .hasMatch(text) =>
      MaintenanceStatus.pending,
    _ when RegExp(r'\b(?:tu choi|khong duyet)\b').hasMatch(text) =>
      MaintenanceStatus.rejected,
    _ when RegExp(r'\b(?:da huy|bi huy)\b').hasMatch(text) =>
      MaintenanceStatus.cancelled,
    _ when RegExp(r'\b(?:da duyet|duoc duyet)\b').hasMatch(text) =>
      MaintenanceStatus.approved,
    _ => null,
  };

  Future<ChatReply> _readProposals(
    String text,
    MaintenanceStatus? status,
    String? asset,
  ) async {
    const topic = ChatTopic.labMaintenance;
    final source = maintenance;
    if (source == null || !source.isLive) {
      return const ChatReply(
        ChatReplyType.text,
        'Bạn mở Đề xuất bảo trì để xem các đề xuất đã gửi.',
        topic: topic,
      );
    }
    try {
      await source.refresh();
    } catch (_) {
      return const ChatReply(
        ChatReplyType.error,
        'Mình chưa tải được đề xuất bảo trì. Bạn thử lại nhé.',
        topic: topic,
      );
    }
    final rows = source.proposals
        .where(
          (proposal) =>
              (status == null || proposal.status == status) &&
              (asset == null ||
                  bookingAssetNameMatches(proposal.asset.name, asset)),
        )
        .toList();
    final latest = _latest.hasMatch(text) || _asksDecision.hasMatch(text);
    final scope = [
      ?asset,
      if (status != null) status.label.toLowerCase(),
    ].join(' ');
    if (rows.isEmpty) {
      return ChatReply(
        ChatReplyType.text,
        scope.isEmpty
            ? 'Bạn chưa có đề xuất bảo trì.'
            : 'Mình chưa tìm thấy đề xuất bảo trì phù hợp ($scope).',
        topic: topic,
      );
    }
    return ChatReply(
      ChatReplyType.text,
      [
        latest
            ? 'Đề xuất bảo trì gần nhất trong kết quả.'
            : 'Mình tìm thấy ${rows.length} đề xuất bảo trì${scope.isEmpty ? '' : ' phù hợp'}.',
        for (final proposal in rows.take(latest ? 1 : 5))
          '• ${proposal.asset.name} · ${proposal.status.label}',
        if (!latest && rows.length > 5)
          'Mở Đề xuất bảo trì để xem các mục còn lại.',
      ].join('\n'),
      topic: topic,
    );
  }
}
