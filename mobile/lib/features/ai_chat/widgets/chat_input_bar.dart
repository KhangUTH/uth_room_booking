import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_voice_input.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_entrance.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_voice_sheet.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

const _composerTextMuted = Color(0xFF4A6B6B);
const _composerIcon = Color(0xFF006D6F);
const _composerGradient = LinearGradient(
  begin: Alignment.bottomLeft,
  end: Alignment.topRight,
  colors: [Color(0xFFFEFEFE), Color(0xFFEEF7FB)],
);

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
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      clipBehavior: Clip.antiAlias,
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
      borderRadius: BorderRadius.circular(100),
      borderSide: BorderSide.none,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final composer = DecoratedBox(
      decoration: BoxDecoration(
        gradient: _composerGradient,
        border: Border.all(color: ChatSurface.aiBorder),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A163D48),
            offset: Offset(0, 8),
            blurRadius: 24,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (replyPreview case final preview?)
              TweenAnimationBuilder<double>(
                key: ValueKey(preview),
                tween: Tween(begin: 0, end: 1),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - value)),
                    child: child,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        14,
                        10,
                        0,
                        10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              spacing: 2,
                              children: [
                                const Text(
                                  'Trả lời UTH AI',
                                  style: TextStyle(
                                    color: _composerIcon,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  preview,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _composerTextMuted,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Bỏ câu đang trả lời',
                            onPressed: onClearReply,
                            constraints: const BoxConstraints.tightFor(
                              width: 44,
                              height: 44,
                            ),
                            style: IconButton.styleFrom(
                              fixedSize: const Size.square(44),
                              minimumSize: const Size.square(44),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.standard,
                            icon: const CircleAvatar(
                              radius: 12,
                              backgroundColor: Color(0xFFE0F1EF),
                              foregroundColor: Color(0xFF163D48),
                              child: Icon(Icons.close_rounded, size: 16),
                            ),
                          ),
                        ],
                      ),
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
                    style: const TextStyle(color: ChatSurface.ink),
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 500,
                    decoration: InputDecoration(
                      hintText: replyPreview == null
                          ? 'Hỏi UTH AI…'
                          : 'Hỏi tiếp về câu này…',
                      hintStyle: const TextStyle(
                        color: _composerTextMuted,
                        fontSize: 14,
                      ),
                      hintMaxLines: 1,
                      counterText: '',
                      filled: true,
                      fillColor: const Color(0xFFE8F4F4),
                      constraints: const BoxConstraints(minHeight: 48),
                      prefixIconConstraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      suffixIconConstraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      contentPadding: EdgeInsetsDirectional.fromSTEB(
                        onPickPhoto == null ? 16 : 0,
                        10,
                        0,
                        10,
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
                              color: _composerIcon,
                            ),
                      suffixIcon: IconButton(
                        tooltip: 'Nhập bằng giọng nói',
                        color: _composerIcon,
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
                  builder: (context, value, _) => DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: ChatSurface.primary,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 48,
                      child: IconButton(
                        tooltip: onStop == null
                            ? 'Gửi câu hỏi'
                            : 'Dừng trả lời',
                        color: Colors.white,
                        disabledColor: Colors.white,
                        padding: EdgeInsets.zero,
                        onPressed:
                            onStop ??
                            (value.text.trim().isEmpty && image == null
                                ? null
                                : () => onSend(value.text)),
                        icon: AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 160),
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
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ChatEntrance(
            child: ListenableBuilder(
              listenable: focusNode ?? input,
              child: composer,
              builder: (context, child) => TweenAnimationBuilder<double>(
                tween: Tween(
                  end: !reduceMotion && focusNode?.hasFocus == true ? -4 : 0,
                ),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: child,
                builder: (context, offset, child) => Transform.translate(
                  offset: Offset(0, offset),
                  child: child,
                ),
              ),
            ),
          ),
          const Text(
            'UTH AI có thể sai. Hãy kiểm tra thông tin quan trọng.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: _composerTextMuted),
          ),
        ],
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
