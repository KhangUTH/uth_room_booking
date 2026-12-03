import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../models/chat_message.dart';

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
    final textTheme = Theme.of(context).textTheme;
    final sent = message.confirmed;
    final description = message.text.trim();
    final photo = message.image;
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.chatBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 10,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.chatTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    sent ? Icons.check_rounded : Icons.assignment_outlined,
                    size: 20,
                    color: AppColors.chatPrimary,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sent ? 'Đã gửi báo cáo mẫu' : 'Bản nháp báo cáo sự cố',
                        style: textTheme.titleSmall,
                      ),
                      if (!sent)
                        Text(
                          'Chưa gửi',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (!sent)
                  IconButton(
                    tooltip: 'Mở trang Báo cáo',
                    onPressed: onOpenReports,
                    color: AppColors.chatPrimary,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  ),
              ],
            ),
            if (!sent && (description.isNotEmpty || photo != null))
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.feedbackBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    if (photo != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          photo,
                          width: 48,
                          height: 48,
                          cacheWidth: 144,
                          fit: BoxFit.cover,
                          semanticLabel: 'Ảnh minh chứng đính kèm',
                        ),
                      ),
                    Expanded(
                      child: Text(
                        description.isEmpty ? 'Ảnh minh chứng' : description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            FilledButton.icon(
              onPressed: sent ? onOpenReports : onReview,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.chatPrimary,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(
                sent ? Icons.assignment_outlined : Icons.arrow_forward_rounded,
                size: 18,
              ),
              label: Text(sent ? 'Mở trang Báo cáo' : 'Kiểm tra báo cáo'),
            ),
          ],
        ),
      ),
    );
  }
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
