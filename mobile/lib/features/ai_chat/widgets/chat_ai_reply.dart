import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_bubble.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';

class ChatAiReply extends StatefulWidget {
  const ChatAiReply({
    super.key,
    required this.text,
    required this.canCopy,
    required this.onReply,
    this.onSources,
    this.below,
    required this.child,
  });

  final String text;
  final bool canCopy;
  final VoidCallback onReply;
  final VoidCallback? onSources;
  final Widget? below;
  final Widget child;

  @override
  State<ChatAiReply> createState() => _ChatAiReplyState();
}

class _ChatAiReplyState extends State<ChatAiReply> {
  bool _open = false;
  bool _copied = false;
  Timer? _copyTimer;

  static final _pill = BoxDecoration(
    color: Colors.white,
    border: Border.all(color: const Color(0xFF8FC2BF)),
    borderRadius: BorderRadius.circular(100),
    boxShadow: const [
      BoxShadow(color: Color(0x2E006D6F), offset: Offset(0, 6), blurRadius: 18),
    ],
  );

  void _toggle() => setState(() => _open = !_open);

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(milliseconds: 1500), () {
      setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ChatBubble(
      below: widget.below,
      onTapOutside: _open ? (_) => setState(() => _open = false) : null,
      onTap: _toggle,
      footer: _open
          ? DecoratedBox(
              decoration: _pill,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 280),
                curve: Curves.easeOutBack,
                builder: (context, value, child) => Transform.translate(
                  offset: Offset(24 * (1 - value), 0),
                  child: Transform.scale(scale: .9 + .1 * value, child: child),
                ),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.canCopy)
                      _ReplyAction(
                        label: 'Sao chép câu trả lời',
                        caption: 'Sao chép',
                        icon: _copied
                            ? Icons.check_rounded
                            : Icons.copy_outlined,
                        onTap: _copy,
                      ),
                    _ReplyAction(
                      label: 'Hỏi tiếp câu này',
                      caption: 'Trả lời',
                      icon: Icons.reply_rounded,
                      onTap: widget.onReply,
                    ),
                    if (widget.onSources case final openSources?) ...[
                      const SizedBox(
                        width: 1,
                        height: 22,
                        child: ColoredBox(color: Color(0xFFCFE3E1)),
                      ),
                      _SourcePulse(
                        child: _ReplyAction(
                          label: 'Xem nguồn',
                          icon: Icons.link_rounded,
                          caption: 'Xem nguồn',
                          onTap: openSources,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : IconButton(
              tooltip: 'Thao tác câu trả lời',
              icon: SizedBox(
                width: 38,
                height: 26,
                child: DecoratedBox(
                  decoration: _pill,
                  child: const Icon(Icons.more_horiz_rounded, size: 20),
                ),
              ),
              color: ChatSurface.action,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              padding: EdgeInsets.zero,
              onPressed: _toggle,
            ),
      child: widget.child,
    );
  }
}

class _ReplyAction extends StatefulWidget {
  const _ReplyAction({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.caption,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final String caption;

  @override
  State<_ReplyAction> createState() => _ReplyActionState();
}

class _ReplyActionState extends State<_ReplyAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => _pressed = true),
    onPointerUp: (_) => setState(() => _pressed = false),
    onPointerCancel: (_) => setState(() => _pressed = false),
    child: AnimatedScale(
      scale: _pressed && !MediaQuery.disableAnimationsOf(context) ? .88 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: ChatSurface.action,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(44, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: Tooltip(
          message: widget.label,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Icon(widget.icon, size: 17),
              Text(widget.caption, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SourcePulse extends StatelessWidget {
  const _SourcePulse({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1900),
      child: child,
      builder: (context, progress, child) {
        final elapsed = progress * 1900 - 700;
        if (elapsed <= 0 || elapsed >= 1200) return child!;
        final wave = (elapsed % 600) / 600;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0A7A7D)
                    .withValues(alpha: .23 * (1 - wave)),
                spreadRadius: 12 * wave,
                blurRadius: 6,
              ),
            ],
          ),
          child: child,
        );
      },
    );
  }
}
