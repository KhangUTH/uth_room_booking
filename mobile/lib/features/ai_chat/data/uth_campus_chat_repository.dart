import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';

class UthCampusChatRepository implements ChatRepository {
  const UthCampusChatRepository(this.local);

  final ChatRepository local;

  static const _campuses = [
    'Số 2 Võ Oanh, TP.HCM (trụ sở chính)',
    'Số 10 đường số 12, khu vực Trần Não, TP.HCM',
    'Số 70 đường Tô Ký, TP.HCM',
    'Số 17A đường 3 Tháng 2, khu vực Vũng Tàu',
    'Khu vực Long Đức, Long Thành, Đồng Nai',
  ];
  static const campusNames = [
    'Võ Oanh',
    'Trần Não',
    'Tô Ký',
    'Vũng Tàu',
    'Long Đức',
  ];

  static int? campusNumberIn(String question) {
    final text = ' ${normalizeBookingQuestion(question)} ';
    final candidates = {
      for (final match in RegExp(r'\b(?:co so|cs) ?([1-5])\b').allMatches(text))
        int.parse(match[1]!),
      for (final (i, name) in campusNames.indexed)
        if (text.contains(' ${normalizeBookingQuestion(name)} ')) i + 1,
    };
    return candidates.length == 1 ? candidates.single : null;
  }

  static final _numberedCampus = RegExp(r'\b(?:co so|cs)\s*(\d+)\b');
  static final _assetQuestion = RegExp(
    r'phong may|phong trong|con trong|thiet bi|dat phong|dang ky',
  );
  static final _itMajor = RegExp(r'\b(?:cong nghe thong tin|cntt)\b');
  static final _itProgramQuestion = RegExp(
    r'\b(?:chuong trinh|dao tao|chuyen nganh|hoc (?:gi|ve|mon)|mon (?:nao|gi|hoc))\b',
  );
  static final _specificCourseQuestion = RegExp(
    r'\b(?:co hoc|hoc ve|mon (?:hoc|nao|gi))\b',
  );
  static final _asksProgramDirections = RegExp(
    r'\b(?:huong (?:nao|gi|dao tao|chuyen sau)|chuyen nganh)\b',
  );
  static final _programYear = RegExp(r'\b(?:19|20)\d{2}\b');
  static const _itCatalogYear = '2026';
  static final ChatSource _programCatalogSource = (
    title: 'Danh mục đào tạo UTH',
    url: Uri.parse(
      'https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/',
    ),
  );
  static final ChatSource _campusSource = (
    title: 'Thông tin tuyển sinh UTH – địa chỉ các cơ sở',
    url: Uri.parse(
      'https://tuyensinh.ut.edu.vn/wp-content/uploads/2024/07/THONG-TIN-TUYEN-SINH_UTH.pdf',
    ),
  );

  @override
  Future<ChatReply> replyTo(ChatMessage message) async {
    if (message.image == null && message.room == null) {
      final text = normalizeBookingQuestion(message.text);
      final campus = int.tryParse(
        _numberedCampus.firstMatch(text)?.group(1) ?? '',
      );
      final aboutApp = text.contains('uth lab');
      final mentionsUth = RegExp(r'\buth\b|dai hoc (?:giao thong van tai|gtvt)')
          .hasMatch(text);
      if (!aboutApp &&
          (mentionsUth || message.previousTopic == ChatTopic.university) &&
          text.contains('hieu truong') &&
          !text.contains('pho hieu truong')) {
        return ChatReply(
          ChatReplyType.text,
          'Theo tin UTH đăng ngày 19/11/2026, Hiệu trưởng Trường Đại học '
          'Giao thông vận tải TP.HCM là PGS.TS. Nguyễn Xuân Phương.',
          topic: ChatTopic.university,
          sources: [
            (
              title: 'Tin UTH ngày 19/11/2026',
              url: Uri.parse(
                'https://tuyensinh.ut.edu.vn/uth-dat-ten-giang-duong-vinh-danh-pgs-ts-dong-van-huong/',
              ),
            ),
          ],
        );
      }
      if (!aboutApp &&
          _itMajor.hasMatch(text) &&
          _itProgramQuestion.hasMatch(text)) {
        final otherYears = _programYear
            .allMatches(text)
            .map((match) => match.group(0)!)
            .where((year) => year != _itCatalogYear)
            .toSet();
        if (otherYears.isNotEmpty) {
          return ChatReply(
            ChatReplyType.text,
            'Mình chưa có thông tin đã xác minh về chương trình CNTT khóa '
            '${otherYears.join(', ')}. Bạn có thể tra đúng khóa trong danh mục của Phòng Đào tạo.',
            topic: ChatTopic.university,
            sources: [_programCatalogSource],
          );
        }
        if (_specificCourseQuestion.hasMatch(text) &&
            !_asksProgramDirections.hasMatch(text)) {
          return ChatReply(
            ChatReplyType.text,
            'Mình chưa xác minh được thông tin môn học này. Bạn có thể xem '
            'danh mục của Phòng Đào tạo theo đúng khóa và chương trình CNTT.',
            topic: ChatTopic.university,
            sources: [_programCatalogSource],
          );
        }
        return ChatReply(
          ChatReplyType.text,
          'Trong tuyển sinh đại học chính quy năm $_itCatalogYear, UTH công bố ngành '
          'Công nghệ thông tin có chương trình tiên tiến và chương trình '
          'hoàn toàn bằng tiếng Anh. Các hướng trong chương trình tiên tiến '
          'gồm Công nghệ thông tin, Khoa học dữ liệu và AI, Smart Logistics, '
          'Công nghệ ô tô số, Truyền thông số và Đổi mới sáng tạo.\n\n'
          'Nếu bạn muốn xem các môn học cụ thể, danh mục của Phòng Đào tạo '
          'chia theo khóa và chương trình.',
          topic: ChatTopic.university,
          sources: [_programCatalogSource],
        );
      }
      if (!aboutApp &&
          RegExp(r'lien he|phong dao tao|hotline').hasMatch(text) &&
          RegExp(r'truong|\buth\b|tuyen sinh|phong dao tao').hasMatch(text)) {
        return ChatReply(
          ChatReplyType.text,
          'Theo trang liên hệ của UTH, bạn có thể gọi Tuyển sinh qua '
          '028 3512 8986 hoặc Phòng Đào tạo qua 028 3899 2862.',
          topic: ChatTopic.university,
          sources: [
            (
              title: 'Trang liên hệ UTH',
              url: Uri.parse('https://erp.ut.edu.vn/contactus'),
            ),
          ],
        );
      }
      final askingCount =
          text.contains('co so') &&
          !text.contains('co so du lieu') &&
          (text.contains('bao nhieu') || text.contains('may co so'));

      if ((campus != null && campus != 3 && _assetQuestion.hasMatch(text)) ||
          (aboutApp && askingCount)) {
        return const ChatReply(
          ChatReplyType.text,
          'UTH Lab hiện hỗ trợ đăng ký sử dụng phòng máy và thiết bị tại cơ sở 3.',
          topic: ChatTopic.labHelp,
        );
      }
      if (campus != null &&
          (text.contains('o dau') ||
              text.contains('dia chi') ||
              RegExp(r'\b(?:tren |o |nam o |nam tren )?duong (?:gi|nao)\b')
                  .hasMatch(text))) {
        final known = campus >= 1 && campus <= _campuses.length;
        return ChatReply(
          ChatReplyType.text,
          known
              ? 'Cơ sở $campus ở ${_campuses[campus - 1]}.'
              : 'Mình chưa có địa chỉ đã xác minh cho cơ sở $campus.',
          topic: ChatTopic.university,
          campusNumber: known ? campus : null,
          sources: [if (known) _campusSource],
        );
      }
      if (askingCount ||
          text.contains('cac co so cua truong') ||
          text.contains('cac co so cua uth')) {
        return ChatReply(
          ChatReplyType.text,
          [
            'UTH có ${_campuses.length} cơ sở:',
            for (var i = 0; i < _campuses.length; i++)
              '${i + 1}. ${_campuses[i]}',
          ].join('\n'),
          topic: ChatTopic.university,
          sources: [_campusSource],
        );
      }
      if (mentionsUth &&
          !aboutApp &&
          RegExp(r'gioi thieu|tong quan|la truong gi|la gi').hasMatch(text)) {
        return ChatReply(
          ChatReplyType.text,
          'UTH là Trường Đại học Giao thông vận tải Thành phố Hồ Chí Minh. '
          'Trường đào tạo đa ngành, với các lĩnh vực thế mạnh như giao thông, '
          'logistics và hạ tầng. Trụ sở chính ở số 2 Võ Oanh, TP.HCM.',
          topic: ChatTopic.university,
          sources: [
            (
              title: 'Giới thiệu về UTH',
              url: Uri.parse(
                'https://tuyensinh.ut.edu.vn/hoc-sinh-cac-truong-thpt-tham-quan-trai-nghiem-moi-truong-dai-hoc-tai-uth/',
              ),
            ),
          ],
        );
      }
    }
    return local.replyTo(message);
  }
}
