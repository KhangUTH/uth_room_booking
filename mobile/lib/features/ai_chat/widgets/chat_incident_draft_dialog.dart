import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class ChatIncidentDraftCard extends StatelessWidget {
  const ChatIncidentDraftCard({
    super.key,
    required this.message,
    required this.onReview,
    required this.onOpenReports,
  });

  final ChatMessage message;
  final VoidCallback onReview;
  final VoidCallback onOpenReports;

  @override
  Widget build(BuildContext context) {
    final sent = message.confirmed;
    final description = message.text.trim();
    final photo = message.image;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: ChatSurface.ai,
        border: Border.all(color: ChatSurface.aiBorder),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (!sent && photo != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 110,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.memory(
                        photo,
                        fit: BoxFit.cover,
                        semanticLabel: 'Ảnh minh chứng đính kèm',
                      ),
                      const Positioned(top: 8, left: 8, child: _DraftStatus()),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: IconButton.filled(
                          tooltip: 'Xem ảnh minh chứng',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: ChatSurface.action,
                          ),
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (context) => Dialog(
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  InteractiveViewer(child: Image.memory(photo)),
                                  IconButton.filled(
                                    tooltip: 'Đóng ảnh',
                                    onPressed: () => Navigator.pop(context),
                                    icon: const Icon(Icons.close),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.open_in_full_rounded,
                            size: 17,
                          ),
                        ),
                      ),
                      const Positioned(
                        bottom: 8,
                        right: 8,
                        child: _DraftBadge(
                          icon: Icons.camera_alt_outlined,
                          label: '1/1 ảnh',
                          background: Colors.black54,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (!sent)
              const Align(
                alignment: Alignment.centerLeft,
                child: _DraftStatus(),
              ),
            Text(
              sent ? 'Đã gửi báo cáo mẫu' : 'Bản nháp báo cáo sự cố',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: ChatSurface.ink,
              ),
            ),
            if (!sent) ...[
              const Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _DraftBadge(
                    icon: Icons.desktop_windows_outlined,
                    label: 'Phòng máy',
                    background: AppColors.chatTint,
                    color: ChatSurface.action,
                  ),
                  _DraftBadge(
                    icon: Icons.warning_amber_rounded,
                    label: 'Chưa chọn phòng máy',
                    background: Color(0xFFFFF0C6),
                    color: Color(0xFF985D10),
                  ),
                ],
              ),
              if (message.needsImage)
                const Text(
                  'Ảnh minh chứng cần chọn lại.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              const _DraftField(
                label: 'Tiêu đề',
                value: 'Chưa nhập tiêu đề',
                missing: true,
              ),
              _DraftField(
                label: 'Mô tả chi tiết',
                value: description.isEmpty ? 'Chưa nhập mô tả' : description,
                missing: description.isEmpty,
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final edit = TextButton.icon(
                    onPressed: onReview,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Chỉnh sửa'),
                    style: TextButton.styleFrom(
                      foregroundColor: ChatSurface.action,
                      padding: const EdgeInsets.only(left: 10, right: 15),
                    ),
                  );
                  final review = _DraftReviewButton(
                    label: 'Kiểm tra báo cáo',
                    onPressed: onReview,
                  );
                  return constraints.maxWidth < 260
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [edit, review],
                        )
                      : Row(
                          children: [
                            edit,
                            const Spacer(),
                            Flexible(flex: 3, child: review),
                          ],
                        );
                },
              ),
            ] else
              _DraftReviewButton(
                label: 'Mở trang Báo cáo',
                onPressed: onOpenReports,
              ),
          ],
        ),
      ),
    );
  }
}

class _DraftStatus extends StatelessWidget {
  const _DraftStatus();

  @override
  Widget build(BuildContext context) => const _DraftBadge(
    icon: Icons.circle,
    label: 'Chưa gửi',
    background: Color(0xFFFFF0C6),
    color: Color(0xFF985D10),
    iconSize: 8,
  );
}

class _DraftBadge extends StatelessWidget {
  const _DraftBadge({
    required this.icon,
    required this.label,
    required this.background,
    required this.color,
    this.iconSize = 16,
  });
  final IconData icon;
  final String label;
  final Color background;
  final Color color;
  final double iconSize;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Icon(icon, size: iconSize, color: color),
          Flexible(
            child: Text(label, style: TextStyle(fontSize: 12, color: color)),
          ),
        ],
      ),
    ),
  );
}

class _DraftField extends StatelessWidget {
  const _DraftField({
    required this.label,
    required this.value,
    required this.missing,
  });
  final String label;
  final String value;
  final bool missing;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          width: 3,
          color: missing ? ChatSurface.aiBorder : ChatSurface.action,
        ),
      ),
    ),
    padding: const EdgeInsets.only(left: 9),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: missing ? FontWeight.normal : FontWeight.w600,
            color: missing ? AppColors.textMuted : ChatSurface.action,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            color: missing ? AppColors.textMuted : ChatSurface.ink,
          ),
        ),
      ],
    ),
  );
}

class _DraftReviewButton extends StatelessWidget {
  const _DraftReviewButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: ChatSurface.primary,
      borderRadius: BorderRadius.circular(10),
    ),
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const Icon(Icons.arrow_forward_rounded, size: 17),
        ],
      ),
    ),
  );
}

class ChatIncidentDraftDialog extends StatefulWidget {
  const ChatIncidentDraftDialog({super.key, required this.message});

  final ChatMessage message;

  @override
  State<ChatIncidentDraftDialog> createState() =>
      _ChatIncidentDraftDialogState();
}

class _ChatIncidentDraftDialogState extends State<ChatIncidentDraftDialog> {
  final _form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Theme.of(context).colorScheme.surface,
    surfaceTintColor: Colors.transparent,
    title: const Text('Kiểm tra báo cáo mẫu'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          TextFormField(
            decoration: const InputDecoration(labelText: 'Phòng hoặc thiết bị'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Nhập phòng hoặc thiết bị'
                : null,
          ),
          TextFormField(
            initialValue: widget.message.text,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Mô tả'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Nhập mô tả sự cố'
                : null,
          ),
          if (widget.message.image case final image?)
            Image.memory(image, height: 90),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState?.validate() == true) {
            Navigator.pop(context, true);
          }
        },
        child: const Text('Gửi báo cáo mẫu'),
      ),
    ],
  );
}
