import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import 'chat_avatar.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.child,
    this.user = false,
    this.onLongPressStart,
  });

  final Widget child;
  final bool user;
  final GestureLongPressStartCallback? onLongPressStart;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: user
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: user ? .8 : .9,
        alignment: user
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: user
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          spacing: 6,
          children: [
            if (!user) const UthAiAvatar(size: 26),
            Flexible(
              child: GestureDetector(
                onLongPressStart: onLongPressStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: user ? AppColors.chatPrimary : Colors.white,
                    border: user
                        ? null
                        : Border.all(
                            color: AppColors.chatPrimary.withValues(alpha: .24),
                          ),
                    borderRadius: BorderRadiusDirectional.only(
                      topStart: const Radius.circular(16),
                      topEnd: const Radius.circular(16),
                      bottomStart: Radius.circular(user ? 16 : 4),
                      bottomEnd: Radius.circular(user ? 4 : 16),
                    ),
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: 14,
                      color: user ? colors.onPrimary : colors.onSurface,
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatReplyText extends StatelessWidget {
  const ChatReplyText(this.text, {super.key});

  final String text;
  static final _numberedLine = RegExp(r'^(\d+)\.\s+(.+)$');
  static const _inlineLimit = 5;

  @override
  Widget build(BuildContext context) {
    final lines = text.trim().split('\n').map((line) => line.trim()).toList();
    if (lines.length < 2 || _numberedLine.hasMatch(lines.first)) {
      return Text(text);
    }

    final items = <String>[];
    String? note;
    for (final (index, line) in lines.indexed.skip(1)) {
      if (line.isEmpty) continue;
      final match = _numberedLine.firstMatch(line);
      if (match == null && items.isNotEmpty && lines[index - 1].isEmpty) {
        note = lines.skip(index).join('\n');
        break;
      }
      if (match == null || match.group(1) != '${items.length + 1}') {
        return Text(text);
      }
      items.add(match.group(2)!);
    }
    if (items.isEmpty) return Text(text);

    final heading = lines.first;
    if (items.length <= _inlineLimit) return _list(heading, items, note);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _list(heading, items.take(_inlineLimit), null),
        TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (context) => FractionallySizedBox(
              heightFactor: .78,
              child: SafeArea(
                top: false,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  children: [_list(heading, items, note)],
                ),
              ),
            ),
          ),
          child: Text('Xem đủ ${items.length} mục'),
        ),
      ],
    );
  }

  Widget _list(String heading, Iterable<String> items, String? note) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(heading, style: const TextStyle(fontWeight: FontWeight.w600)),
        for (final (index, item) in items.indexed)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 24),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.chatTint,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${index + 1}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.chatPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(child: Text(item, style: const TextStyle(height: 1.45))),
            ],
          ),
        if (note != null) Text(note, style: const TextStyle(height: 1.45)),
      ],
    );
  }
}

class ChatTypingIndicator extends StatefulWidget {
  const ChatTypingIndicator({super.key});

  @override
  State<ChatTypingIndicator> createState() => _ChatTypingIndicatorState();
}

class _ChatTypingIndicatorState extends State<ChatTypingIndicator>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _animation.stop();
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Đang soạn câu trả lời',
    child: ChatBubble(
      child: SizedBox(
        height: 14,
        child: AnimatedBuilder(
          animation: _animation,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [for (var i = 0; i < 3; i++) _dot(i)],
          ),
        ),
      ),
    ),
  );

  Widget _dot(int index) {
    final phase = (_animation.value - index * .15) % 1;
    final lift = !_reduceMotion && phase < .55
        ? math.sin(math.pi * phase / .55)
        : 0.0;
    return Transform.translate(
      offset: Offset(0, -3.5 * lift),
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: AppColors.chatPrimary.withValues(alpha: .55 + .45 * lift),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
