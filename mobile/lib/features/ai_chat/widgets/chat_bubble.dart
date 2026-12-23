import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_avatar.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.child,
    this.user = false,
    this.onLongPressStart,
    this.onTap,
    this.footer,
    this.below,
    this.onTapOutside,
  });

  final Widget child;
  final bool user;
  final GestureLongPressStartCallback? onLongPressStart;
  final VoidCallback? onTap;
  final Widget? footer;
  final Widget? below;
  final TapRegionCallback? onTapOutside;

  @override
  Widget build(BuildContext context) {
    final surface = TapRegion(
      onTapOutside: onTapOutside,
      child: Stack(
        fit: below == null ? StackFit.loose : StackFit.passthrough,
        alignment: AlignmentDirectional.bottomEnd,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: footer == null ? 0 : 26),
            child: GestureDetector(
              onTap: onTap,
              onLongPressStart: onLongPressStart,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: user ? 14 : 16,
                  vertical: user ? 10 : 14,
                ),
                decoration: BoxDecoration(
                  gradient: user ? ChatSurface.primary : ChatSurface.ai,
                  border: Border.all(
                    color: user
                        ? const Color(0xFF0A6F72)
                        : ChatSurface.aiBorder,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: 14,
                    color: user ? Colors.white : ChatSurface.ink,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
          if (footer != null)
            Align(
              alignment: AlignmentDirectional.bottomEnd,
              widthFactor: 1,
              heightFactor: 1,
              child: footer,
            ),
        ],
      ),
    );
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
              child: below == null
                  ? surface
                  : IntrinsicWidth(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 2,
                        children: [
                          surface,
                          // The bubble defines the width. Suggestions wrap within it.
                          SizedBox(width: 0, child: below),
                        ],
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
  const ChatReplyText(this.text, {super.key, this.featureGuide = false});

  final String text;
  final bool featureGuide;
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
    if (featureGuide && items.every((item) => item.contains(' — '))) {
      final guide = _featureGuide(heading, items, note);
      if (MediaQuery.disableAnimationsOf(context)) return guide;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        child: guide,
        builder: (context, progress, child) => Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, 6 * (1 - progress)),
            child: child,
          ),
        ),
      );
    }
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

  Widget _featureGuide(String heading, List<String> items, String? note) {
    const icons = {
      'Đặt phòng & thiết bị': Icons.devices_outlined,
      'Lịch của tôi & lịch sử': Icons.calendar_month_outlined,
      'Báo cáo sự cố': Icons.report_problem_outlined,
      'Công việc': Icons.checklist_rounded,
      'Phòng & thiết bị phụ trách': Icons.inventory_2_outlined,
      'Đề xuất bảo trì': Icons.build_outlined,
      'Thông báo': Icons.notifications_outlined,
      'Cá nhân': Icons.person_outline,
      'UTH AI': Icons.auto_awesome_outlined,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        const Text(
          'UTH Lab là gì?',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.chatPrimary,
          ),
        ),
        Text(
          heading,
          style: const TextStyle(height: 1.4, color: AppColors.textMuted),
        ),
        Column(
          children: items.indexed.map((entry) {
            final (index, item) = entry;
            final last = index == items.length - 1;
            final separator = item.indexOf(' — ');
            final title = item.substring(0, separator);
            return Stack(
              children: [
                PositionedDirectional(
                  start: 9.5,
                  top: index == 0 ? 10 : 0,
                  bottom: last ? null : 0,
                  height: last ? 10 : null,
                  width: 1,
                  child: const ColoredBox(color: AppColors.chatTint),
                ),
                Padding(
                  padding: EdgeInsets.only(bottom: last ? 0 : 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(
                          color: AppColors.chatPrimary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icons[title] ?? Icons.arrow_forward_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              item.substring(separator + 3),
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: AppColors.textMuted,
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
          }).toList(),
        ),
        if (note != null) Text(note, style: const TextStyle(height: 1.45)),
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
