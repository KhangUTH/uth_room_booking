import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

Future<void> _copyCode(BuildContext context, String code) async {
  String message;
  try {
    await Clipboard.setData(ClipboardData(text: code));
    message = 'Đã sao chép mã nhóm';
  } catch (_) {
    message = 'Không thể sao chép mã nhóm';
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class GroupInvitePreviewPanel extends StatelessWidget {
  const GroupInvitePreviewPanel({
    super.key,
    required this.code,
    required this.details,
    required this.remaining,
    required this.onConfirm,
  });

  final String code;
  final GroupInvitePreview details;
  final Duration remaining;
  final VoidCallback onConfirm;

  static const _label = TextStyle(
    color: AppColors.appBar,
    fontWeight: FontWeight.w700,
    fontSize: 12,
  );
  static const _title = TextStyle(
    color: AppColors.textDark,
    fontWeight: FontWeight.w700,
    fontSize: 15,
  );
  static const _body = TextStyle(
    color: Color(0xFF415B61),
    fontSize: 13,
    height: 1.35,
  );
  static const _days = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật',
  ];

  Widget _card(Widget child, {bool room = false}) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: room ? AppColors.chatBackground : const Color(0xFFF7F8FA),
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: room ? AppColors.chatTint : AppColors.border),
    ),
    child: child,
  );

  Widget _line(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Icon(icon, size: 16, color: AppColors.appBar),
      Flexible(child: Text(text, style: _body)),
    ],
  );

  Widget _identity(Widget avatar, String name, String subtitle) => Row(
    spacing: 12,
    children: [
      CircleAvatar(
        backgroundColor: AppColors.chatTint,
        foregroundColor: AppColors.appBar,
        child: avatar,
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            Text(name, style: _title),
            if (subtitle.isNotEmpty) Text(subtitle, style: _body),
          ],
        ),
      ),
    ],
  );

  Widget _memberIcons() {
    final visible = details.joined.clamp(0, 3);
    final extra = details.joined - visible;
    return ExcludeSemantics(
      child: SizedBox(
        height: 28,
        width: 28.0 + 20 * (visible - 1 + (extra > 0 ? 1 : 0)),
        child: Stack(
          children: [
            for (var i = 0; i < visible + (extra > 0 ? 1 : 0); i++)
              Positioned(
                left: i * 20.0,
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.white,
                  child: CircleAvatar(
                    radius: 12,
                    backgroundColor: i == 0
                        ? AppColors.primary
                        : AppColors.chatTint,
                    child: i == visible
                        ? FittedBox(
                            child: Text(
                              '+$extra',
                              style: _label.copyWith(fontSize: 11),
                            ),
                          )
                        : Icon(
                            Icons.person_rounded,
                            size: 17,
                            color: i == 0 ? Colors.white : AppColors.appBar,
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _roomCard() {
    final day = details.date;
    final date = day
        .toIso8601String()
        .split('T')
        .first
        .split('-')
        .reversed
        .join('/');
    final slot = details.slot;
    final hours = '${bookingStartTimes[slot]} – ${bookingEndTimes[slot]}';
    final count = '${details.joined}/${details.count}';
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _identity(
            const Icon(Icons.desktop_windows_outlined, size: 21),
            details.room,
            details.location,
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 10,
            children: [
              _line(
                Icons.calendar_today_outlined,
                '$date (${_days[day.weekday - 1]})',
              ),
              _line(Icons.schedule, 'Ca ${slot + 1} ($hours)'),
            ],
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: _line(
                  Icons.people_outline,
                  'Thành viên · Đang gom nhóm',
                ),
              ),
              SizedBox(
                width: 60,
                child: LinearProgressIndicator(
                  value: details.joined / details.count,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(8),
                  color: AppColors.primary,
                  backgroundColor: AppColors.border,
                  semanticsLabel: 'Thành viên',
                ),
              ),
              Text(count, style: _label),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            spacing: 10,
            children: [
              _memberIcons(),
              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.chatTint,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: const Text('Đăng ký Phòng máy', style: _label),
                ),
              ),
            ],
          ),
        ],
      ),
      room: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final seconds = ((remaining.inMilliseconds + 999) ~/ 1000).clamp(0, 900);
    final time =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    void close() => Navigator.pop(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.field,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    Icon(
                      Icons.group_outlined,
                      color: AppColors.appBar,
                      size: 16,
                    ),
                    Flexible(
                      child: Text('LỜI MỜI THAM GIA NHÓM', style: _label),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Đóng',
              onPressed: close,
              icon: const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.field,
                child: Icon(Icons.close, size: 18, color: AppColors.textMuted),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Lời mời vào nhóm', style: _title.copyWith(fontSize: 20)),
            TextButton.icon(
              onPressed: () => _copyCode(context, code),
              iconAlignment: IconAlignment.end,
              style: TextButton.styleFrom(
                backgroundColor: AppColors.feedbackBackground,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 32),
              ),
              icon: const Icon(Icons.copy_rounded, size: 14),
              label: Text('Mã nhóm: $code', style: _label),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _card(
          _identity(
            const Icon(Icons.person_rounded, size: 28),
            details.leader,
            'Trưởng nhóm · Đã gửi lời mời',
          ),
        ),
        const SizedBox(height: 12),
        _roomCard(),
        const SizedBox(height: 10),
        Text(
          'Mã mời còn hiệu lực $time',
          style: _label.copyWith(
            color: seconds <= 180
                ? Theme.of(context).colorScheme.error
                : AppColors.appBar,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Xác nhận để cùng tham gia nhóm học tập/thực hành tại ${details.room}.',
          style: _body.copyWith(color: AppColors.appBar),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: onConfirm,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            shape: shape,
          ),
          icon: const Icon(Icons.check_circle_outline, size: 19),
          label: const Text(
            'Xác nhận tham gia',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: close,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: Color(0xFFC8D8DD)),
            shape: shape,
          ),
          child: const Text(
            'Bỏ qua',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class GroupInviteUnavailablePanel extends StatelessWidget {
  const GroupInviteUnavailablePanel({
    super.key,
    required this.code,
    required this.message,
  });
  final String code;
  final String message;

  static const _red = Color(0xFFB52A26);
  static const _orange = Color(0xFFEF785C);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 42, vertical: 11),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F0),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 15, color: _red),
                    Flexible(
                      child: Text(
                        'LỖI TRUY CẬP',
                        style: TextStyle(
                          color: _red,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Đóng',
                icon: const Icon(
                  Icons.close,
                  size: 20,
                  color: AppColors.textDark,
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            const Text(
              'Lời mời nhóm',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 20,
                color: AppColors.textDark,
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                backgroundColor: AppColors.field,
                foregroundColor: AppColors.textDark,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () => _copyCode(context, code),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.copy_rounded, size: 14),
              label: Text('Mã: $code', style: const TextStyle(fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Center(
          child: ExcludeSemantics(
            child: SizedBox(
              width: 108,
              height: 84,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFFDDDE), Color(0xFFFFF7E9)],
                      ),
                    ),
                    child: SizedBox.square(dimension: 80),
                  ),
                  Positioned(
                    left: 27,
                    top: 18,
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 48,
                      color: _orange,
                    ),
                  ),
                  Positioned(
                    top: 13,
                    right: 26,
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: Color(0xFFFFE9DF),
                      child: Icon(
                        Icons.timer_outlined,
                        size: 22,
                        color: _orange,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 13,
                    right: 20,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Color(0xFFFFF0E5),
                      child: Icon(
                        Icons.group_rounded,
                        size: 27,
                        color: _orange,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 5,
                    child: Icon(
                      Icons.auto_awesome,
                      size: 17,
                      color: Color(0xFFFFCDC4),
                    ),
                  ),
                  Positioned(
                    bottom: 10,
                    left: 0,
                    child: Icon(
                      Icons.circle,
                      size: 8,
                      color: Color(0xFFFFDCCE),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Không thể tham gia nhóm',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textDark,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7EB),
            border: Border.all(color: const Color(0xFFF8DFCF)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 9,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFAC5A09),
                size: 18,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Text(
                      message,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Text(
                      'Vui lòng kiểm tra lại mã nhóm hoặc liên hệ trưởng nhóm để được hỗ trợ.',
                      style: TextStyle(
                        color: Color(0xFF415B61),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
