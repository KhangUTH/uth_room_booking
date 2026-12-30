import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_ai_reply.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_bubble.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_reply_cards.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_report_status_card.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_welcome.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_history_card.dart';
import 'package:uth_room_booking/features/technician/widgets/task_details.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

part 'chat_job_card.dart';

enum _MessageAction { copy, delete }

class _ChatAction extends StatefulWidget {
  const _ChatAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.compact = false,
  });
  final bool compact;
  final String label;
  final IconData icon;
  final Future<void> Function() onTap;

  @override
  State<_ChatAction> createState() => _ChatActionState();
}

class _ChatActionState extends State<_ChatAction> {
  bool busy = false;

  Future<void> _tap() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(widget.compact ? 12 : 16),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: const BoxDecoration(gradient: ChatSurface.primary),
      child: InkWell(
        onTap: busy ? null : _tap,
        child: Padding(
          padding: widget.compact
              ? const EdgeInsets.symmetric(horizontal: 14, vertical: 11)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            mainAxisSize: widget.compact ? MainAxisSize.min : MainAxisSize.max,
            spacing: widget.compact ? 7 : 10,
            children: [
              Icon(
                widget.icon,
                size: widget.compact ? 17 : 19,
                color: Colors.white,
              ),
              Flexible(
                fit: widget.compact ? FlexFit.loose : FlexFit.tight,
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: widget.compact ? 13 : null,
                    height: widget.compact ? 1.5 : null,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!widget.compact)
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: Colors.white,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ChatTurn extends StatelessWidget {
  const ChatTurn({
    super.key,
    required this.message,
    required this.latest,
    this.animateAvailability = false,
    required this.isTechnician,
    required this.live,
    required this.controller,
    required this.onSend,
    required this.onOpenSchedule,
    required this.onOpenAvailability,
    required this.onOpenRooms,
    required this.onOpenReports,
    this.onOpenReport,
    this.onOpenActivity,
    this.onOpenJob,
    this.onProposeEquipment,
    required this.onEditIncident,
    required this.onFollowUp,
  });

  final ChatMessage message;
  final bool latest;
  final bool animateAvailability;
  final bool isTechnician;
  final bool live;
  final ChatController controller;
  final void Function(String, {ChatRoom? room}) onSend;
  final VoidCallback onOpenSchedule;
  final ValueChanged<ChatAvailabilitySlot> onOpenAvailability;
  final VoidCallback onOpenRooms;
  final VoidCallback onOpenReports;
  final ValueChanged<int>? onOpenReport;
  final ValueChanged<ChatTopic>? onOpenActivity;
  final Future<void> Function(TechnicianTask)? onOpenJob;
  final Future<void> Function()? onProposeEquipment;
  final ValueChanged<ChatMessage> onEditIncident;
  final ValueChanged<ChatMessage> onFollowUp;

  @override
  Widget build(BuildContext context) {
    final reply = message.reply;
    final activityLabel = switch (reply?.topic) {
      final topic? when topic.isLabNotice => 'Mở thông báo',
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ChatBubble(
            user: true,
            onLongPressStart: (details) =>
                _showMessageMenu(context, details.globalPosition),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                if (message.text.isNotEmpty) Text(message.text),
                if (message.image case final photo?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(photo, height: 100, fit: BoxFit.cover),
                  )
                else if (message.hadImage)
                  const Text('Ảnh đính kèm chỉ có trong phiên trước.'),
              ],
            ),
          ),
          if (reply == null)
            const ChatTypingIndicator()
          else ...[
            if (reply.type == ChatReplyType.error)
              ChatBubble(child: Text(reply.text))
            else
              ChatAiReply(
                text: reply.text,
                canCopy: latest,
                onReply: () => onFollowUp(message),
                onSources: reply.sources.isEmpty
                    ? null
                    : () => _showSources(context, reply.sources),
                below:
                    latest &&
                        reply.type == ChatReplyType.unknown &&
                        reply.roomSearch == null
                    ? Padding(
                        padding: EdgeInsetsDirectional.only(end: 24),
                        child: _suggestions(context),
                      )
                    : null,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    if (reply.type == ChatReplyType.rooms && !live)
                      const Chip(
                        avatar: Icon(Icons.event_available_outlined, size: 16),
                        label: Text('Lịch phòng mẫu'),
                        backgroundColor: AppColors.chatTint,
                        side: BorderSide.none,
                        visualDensity: VisualDensity.compact,
                      ),
                    ChatReplyText(
                      reply.jobs.isEmpty || onOpenJob == null
                          ? reply.text
                          : reply.text.split('\n').first,
                      featureGuide: reply.topic == ChatTopic.labHelp,
                    ),
                    if (isTechnician &&
                        reply.topic == ChatTopic.equipmentProposal &&
                        onProposeEquipment != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 7, bottom: 4),
                        child: _ChatAction(
                          compact: true,
                          label: 'Đề xuất thiết bị',
                          icon: Icons.add_circle_outline,
                          onTap: onProposeEquipment!,
                        ),
                      ),
                  ],
                ),
              ),
            if (reply.type != ChatReplyType.schedule &&
                reply.scheduleDay != null &&
                reply.roomSearch != null)
              for (final booking in reply.bookings)
                BookingHistoryCard(booking: booking),
            if (reply.reportStatus case final report?)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 32),
                child: ChatReportStatusCard(
                  report: report,
                  onOpen: onOpenReport == null
                      ? null
                      : () => onOpenReport!(report.number),
                ),
              ),
            if (reply.type != ChatReplyType.text &&
                reply.type != ChatReplyType.unknown)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  start:
                      reply.type == ChatReplyType.incident ||
                          reply.type == ChatReplyType.availability &&
                              reply.availableAssets.isNotEmpty &&
                              reply.availableAssets.every(
                                (entry) => entry.asset.capacity > 0,
                              )
                      ? 0
                      : 32,
                ),
                child: ChatReplyCards(
                  message: message,
                  animateAvailability: animateAvailability,
                  controller: controller,
                  onSend: onSend,
                  onOpenSchedule: onOpenSchedule,
                  onOpenAvailability: onOpenAvailability,
                  onOpenRooms: onOpenRooms,
                  live: live,
                  onOpenReports: onOpenReports,
                  onEditIncident: () => onEditIncident(message),
                ),
              ),
            if (latest)
              for (final course in reply.courses)
                Padding(
                  padding: const EdgeInsets.only(left: 32),
                  child: _ChatAction(
                    label: '${course.code} · ${course.name}',
                    icon: Icons.school_outlined,
                    onTap: () async => onSend('Chọn lớp ${course.code}'),
                  ),
                ),
            if (isTechnician && onOpenJob != null && reply.jobs.isNotEmpty) ...[
              for (final job in reply.jobs)
                _JobCard(job: job, open: onOpenJob!),
              if (reply.text.contains('Mở tab Công việc'))
                const Text('Mở tab Công việc để xem tất cả.'),
            ],
            if (reply.topic == ChatTopic.labMaintenance &&
                onOpenActivity != null)
              Padding(
                padding: const EdgeInsets.only(left: 32),
                child: _ChatAction(
                  label: 'Mở đề xuất bảo trì',
                  icon: Icons.build_outlined,
                  onTap: () async => onOpenActivity!(ChatTopic.labMaintenance),
                ),
              ),
            if (activityLabel != null && onOpenActivity != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 32),
                  child: TextButton(
                    onPressed: () => onOpenActivity!(reply.topic!),
                    child: Text(activityLabel),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _suggestions(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text(
        'Bạn có thể hỏi',
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: ChatSurface.action),
      ),
      for (final (icon, question) in chatSuggestions(
        isTechnician: isTechnician,
      ).take(3))
        Material(
          type: MaterialType.transparency,
          child: Ink(
            decoration: const ShapeDecoration(
              gradient: ChatSurface.ai,
              shape: StadiumBorder(
                side: BorderSide(color: ChatSurface.aiBorder),
              ),
            ),
            child: TextButton.icon(
              onPressed: () => onSend(question),
              style: TextButton.styleFrom(
                foregroundColor: ChatSurface.ink,
                alignment: AlignmentDirectional.centerStart,
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const StadiumBorder(),
              ),
              icon: Icon(icon, size: 16, color: ChatSurface.action),
              label: Text(question, style: const TextStyle(fontSize: 12)),
            ),
          ),
        ),
    ],
  );

  Future<void> _showMessageMenu(BuildContext context, Offset position) async {
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final anchor = overlay.globalToLocal(position);
    final action = await showMenu<_MessageAction>(
      context: context,
      position: RelativeRect.fromSize(anchor & Size.zero, overlay.size),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.chatBorder),
      ),
      items: [
        if (message.text.isNotEmpty)
          _messageMenuItem(
            _MessageAction.copy,
            Icons.copy_outlined,
            'Sao chép',
            AppColors.chatPrimary,
          ),
        _messageMenuItem(
          _MessageAction.delete,
          Icons.delete_outline_rounded,
          'Xóa tin nhắn',
          Theme.of(context).colorScheme.error,
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case _MessageAction.copy:
        await Clipboard.setData(ClipboardData(text: message.text));
      case _MessageAction.delete:
        controller.removeMessage(message);
      case null:
        break;
    }
  }

  PopupMenuItem<_MessageAction> _messageMenuItem(
    _MessageAction action,
    IconData icon,
    String label,
    Color color,
  ) => PopupMenuItem(
    value: action,
    child: Row(
      spacing: 10,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 17, color: color),
        ),
        Text(label, style: TextStyle(color: color)),
      ],
    ),
  );

  Future<void> _showSources(
    BuildContext context,
    List<ChatSource> sources,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            Text('Nguồn UTH', style: Theme.of(context).textTheme.titleMedium),
            for (final source in sources) ...[
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(source.title),
                subtitle: Text(
                  source.url.toString(),
                  style: const TextStyle(color: AppColors.chatPrimary),
                ),
                trailing: const Icon(
                  Icons.open_in_new_rounded,
                  color: AppColors.chatPrimary,
                ),
                onTap: () => _openSource(context, source.url),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openSource(BuildContext context, Uri url) async {
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } on PlatformException {
      // The device may not have a browser available for this link.
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: const Text('Không thể mở liên kết nguồn.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }
}
