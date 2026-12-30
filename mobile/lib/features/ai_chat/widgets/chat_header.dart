import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_avatar.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.isLoading,
    required this.canClear,
    required this.onNewConversation,
    required this.onOpenHistory,
    required this.onClear,
  });

  final bool isLoading;
  final bool canClear;
  final VoidCallback onNewConversation;
  final VoidCallback onOpenHistory;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final buttonStyle = IconButton.styleFrom(
      foregroundColor: AppColors.chatPrimary,
      backgroundColor: AppColors.chatBackground,
      minimumSize: const Size.square(44),
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Colors.white, Color(0xFFD8EDF4)],
          ),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
          border: Border.fromBorderSide(
            BorderSide(color: ChatSurface.aiBorder),
          ),
        ),
        child: SafeArea(
          left: false,
          right: false,
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 8,
              children: [
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  style: buttonStyle,
                ),
                const UthAiAvatar(size: 36),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'UTH AI',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                      Text(
                        isLoading ? 'Đang soạn câu trả lời…' : 'Trợ lý UTH Lab',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                MenuAnchor(
                  alignmentOffset: const Offset(-12, 6),
                  style: MenuStyle(
                    alignment: AlignmentDirectional.bottomEnd,
                    backgroundColor: const WidgetStatePropertyAll(
                      Color(0xFFFEFEFE),
                    ),
                    padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
                    shadowColor: const WidgetStatePropertyAll(
                      Color(0x40163D48),
                    ),
                    elevation: const WidgetStatePropertyAll(6),
                    surfaceTintColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: ChatSurface.aiBorder),
                      ),
                    ),
                  ),
                  menuChildren: [
                    MenuItemButton(
                      style: _menuItemStyle,
                      onPressed: canClear ? onNewConversation : null,
                      leadingIcon: const Icon(Icons.add_comment_outlined),
                      child: const Text('Cuộc trò chuyện mới'),
                    ),
                    MenuItemButton(
                      style: _menuItemStyle,
                      onPressed: onOpenHistory,
                      leadingIcon: const Icon(Icons.history_rounded),
                      child: const Text('Lịch sử trò chuyện'),
                    ),
                    MenuItemButton(
                      style: _menuItemStyle,
                      onPressed: canClear ? onClear : null,
                      leadingIcon: const Icon(Icons.delete_outline_rounded),
                      child: const Text('Xóa hội thoại'),
                    ),
                  ],
                  builder: (context, controller, child) => IconButton(
                    tooltip: 'Tùy chọn hội thoại',
                    onPressed: () {
                      if (controller.isOpen) {
                        controller.close();
                      } else {
                        controller.open();
                      }
                    },
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                    style: buttonStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static final _menuItemStyle = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? Colors.transparent
          : ChatSurface.background,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? const Color(0xFF748483)
          : ChatSurface.ink,
    ),
    iconColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? const Color(0xFF748483)
          : ChatSurface.action,
    ),
  );
}
