import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../controllers/chat_voice_input.dart';
import 'chat_voice_sheet.dart';

class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.input,
    this.focusNode,
    this.replyPreview,
    this.onClearReply,
    required this.image,
    this.onPickPhoto,
    required this.onRemovePhoto,
    required this.onSend,
    this.onStop,
  });

  final TextEditingController input;
  final FocusNode? focusNode;
  final String? replyPreview;
  final VoidCallback? onClearReply;
  final Uint8List? image;
  final VoidCallback? onPickPhoto;
  final VoidCallback onRemovePhoto;
  final ValueChanged<String> onSend;
  final VoidCallback? onStop;

  Future<void> _showVoice(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showModalBottomSheet<ChatVoiceResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      constraints: const BoxConstraints(maxWidth: double.infinity),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (_) => const ChatVoiceSheet(),
    );
    if (!context.mounted || result == null) return;
    final draft = input.text.trim();
    final text = draft.isEmpty ? result.text : '$draft ${result.text}';
    final message = String.fromCharCodes(text.runes.take(500));
    if (result.shouldSend) {
      onSend(message);
      return;
    }
    input.value = TextEditingValue(
      text: message,
      selection: TextSelection.collapsed(offset: message.length),
    );
    focusNode?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide.none,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.chatBorder)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (replyPreview case final preview?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: AppColors.chatTint,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    child: Row(
                      spacing: 8,
                      children: [
                        const Icon(
                          Icons.reply_rounded,
                          size: 18,
                          color: AppColors.chatPrimary,
                        ),
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bỏ câu đang trả lời',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: onClearReply,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (image case final photo?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ChatPhotoPreview(photo: photo, onRemove: onRemovePhoto),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 500,
                    decoration: InputDecoration(
                      hintText: 'Hỏi UTH AI…',
                      hintStyle: const TextStyle(color: AppColors.textMuted),
                      counterText: '',
                      filled: true,
                      fillColor: AppColors.feedbackBackground,
                      contentPadding: EdgeInsetsDirectional.fromSTEB(
                        onPickPhoto == null ? 16 : 0,
                        11,
                        0,
                        11,
                      ),
                      border: border,
                      enabledBorder: border,
                      focusedBorder: border.copyWith(
                        borderSide: BorderSide(color: colors.primary),
                      ),
                      prefixIcon: onPickPhoto == null
                          ? null
                          : IconButton(
                              tooltip: 'Thêm ảnh',
                              onPressed: onPickPhoto,
                              icon: const Icon(Icons.add_rounded, size: 19),
                              color: AppColors.chatPrimary,
                            ),
                      suffixIcon: IconButton(
                        tooltip: 'Nhập bằng giọng nói',
                        color: AppColors.chatPrimary,
                        onPressed: onStop == null
                            ? () => _showVoice(context)
                            : null,
                        icon: const Icon(Icons.mic_none_rounded, size: 20),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder(
                  valueListenable: input,
                  builder: (context, value, _) => IconButton.filled(
                    tooltip: onStop == null ? 'Gửi câu hỏi' : 'Dừng trả lời',
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(44),
                      shape: const CircleBorder(),
                      backgroundColor: AppColors.chatPrimary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.chatPrimary,
                      disabledForegroundColor: Colors.white,
                    ),
                    onPressed:
                        onStop ??
                        (value.text.trim().isEmpty && image == null
                            ? null
                            : () => onSend(value.text)),
                    icon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: Icon(
                        onStop == null
                            ? Icons.arrow_upward_rounded
                            : Icons.stop_rounded,
                        key: ValueKey(onStop != null),
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Center(
              child: Text(
                'UTH AI có thể sai. Hãy kiểm tra thông tin quan trọng.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatPhotoPreview extends StatelessWidget {
  const _ChatPhotoPreview({required this.photo, required this.onRemove});

  final Uint8List photo;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 248),
    child: Material(
      color: AppColors.feedbackBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.chatBorder),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 4, 6),
        child: Row(
          spacing: 10,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(
                photo,
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stackTrace) => const ColoredBox(
                  color: AppColors.chatTint,
                  child: SizedBox.square(
                    dimension: 52,
                    child: Icon(
                      Icons.image_outlined,
                      color: AppColors.chatPrimary,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text(
                'Ảnh đính kèm',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppColors.chatPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Gỡ ảnh đính kèm',
              color: AppColors.chatPrimary,
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    ),
  );
}
