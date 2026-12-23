import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_incident_draft_dialog.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_room_card.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_room_suggestions.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_history_card.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_photo_picker.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class ChatReplyCards extends StatelessWidget {
  const ChatReplyCards({
    super.key,
    required this.message,
    this.animateAvailability = false,
    required this.controller,
    required this.onSend,
    required this.onOpenSchedule,
    required this.onOpenAvailability,
    required this.onOpenRooms,
    required this.onOpenReports,
    required this.onEditIncident,
    required this.live,
  });

  final ChatMessage message;
  final bool animateAvailability;
  final ChatController controller;
  final void Function(String, {ChatRoom? room}) onSend;
  final VoidCallback onOpenSchedule;
  final ValueChanged<ChatAvailabilitySlot> onOpenAvailability;
  final VoidCallback onOpenRooms;
  final VoidCallback onOpenReports;
  final VoidCallback onEditIncident;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final reply = message.reply!;
    final colors = Theme.of(context).colorScheme;
    return switch (reply.type) {
      ChatReplyType.availability
          when reply.availableAssets.isNotEmpty &&
              reply.availableAssets.every(
                (entry) => entry.asset.capacity > 0,
              ) =>
        ChatRoomSuggestions(
          key: ObjectKey(reply),
          assets: reply.availableAssets,
          animate: animateAvailability,
          onOpen: (slot, asset) => onOpenAvailability((
            slot: slot,
            isEquipment: false,
            studentCount: reply.roomSearch?.people,
            courseCode: reply.roomSearch?.courseCode,
          )),
        ),
      ChatReplyType.availability => Column(
        spacing: 8,
        children: [
          for (final (:slot, :asset) in reply.availableAssets)
            ChatAvailableAssetCard(
              asset: asset,
              slot: slot,
              onOpen: () => onOpenAvailability((
                slot: slot,
                isEquipment: asset.capacity == 0,
                courseCode: reply.roomSearch?.courseCode,
                studentCount: asset.capacity == 0
                    ? null
                    : reply.roomSearch?.people,
              )),
            ),
        ],
      ),
      ChatReplyType.rooms || ChatReplyType.booking when live => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: onOpenRooms,
          child: const Text('Mở lịch phòng máy'),
        ),
      ),
      ChatReplyType.rooms => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          for (final (index, room) in reply.rooms.indexed)
            ChatRoomCard(
              room: room,
              featured: index == 0,
              onBook: () => _bookRoom(room),
            ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (reply.rooms.firstOrNull case final room?)
                ActionChip(
                  label: Text('Đặt ${room.name.replaceFirst('Phòng ', '')}'),
                  onPressed: () => _bookRoom(room),
                ),
              ActionChip(
                label: const Text('Xem lịch ngày mai'),
                onPressed: () => onSend('Ngày mai mình có lịch gì?'),
              ),
              if (reply.rooms.length == 2)
                ActionChip(
                  label: const Text('So sánh 2 phòng'),
                  onPressed: () => onSend('So sánh 2 phòng'),
                ),
            ],
          ),
        ],
      ),
      ChatReplyType.booking => _card(
        context,
        color: AppColors.feedbackBackground,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message.confirmed ? 'Đã đặt mẫu' : 'Xác nhận đặt phòng',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text('Phòng · ${reply.room!.name}'),
            Text('Thời gian · ${reply.room!.shift}, hôm nay'),
            if (message.confirmed)
              TextButton(
                onPressed: onOpenSchedule,
                child: const Text('Xem lịch'),
              )
            else
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => controller.confirm(message),
                      child: const Text('Xác nhận'),
                    ),
                  ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _editRoom(context, reply.rooms),
                      child: const Text('Sửa'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
      ChatReplyType.report => _card(
        context,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.assignment_turned_in_outlined,
            color: colors.primary,
          ),
          title: Text(live ? 'Mở Báo cáo' : 'Hư lỗ cắm'),
          subtitle: live
              ? null
              : const Text('Kỹ thuật viên đã hoàn tất công việc'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onOpenReports,
        ),
      ),
      ChatReplyType.incident => ChatIncidentDraftCard(
        message: message,
        onReview: onEditIncident,
        onOpenReports: onOpenReports,
      ),
      ChatReplyType.schedule => Column(
        spacing: 8,
        children: [
          for (final booking in reply.bookings)
            BookingHistoryCard(booking: booking),
        ],
      ),
      ChatReplyType.error => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: () => _retry(context),
          child: Text(
            message.needsImage ? 'Chọn lại ảnh để thử lại' : 'Thử lại',
          ),
        ),
      ),
      ChatReplyType.unknown || ChatReplyType.text => const SizedBox.shrink(),
    };
  }

  Future<void> _retry(BuildContext context) async {
    if (!message.needsImage) {
      controller.retry(message);
      return;
    }
    try {
      final image = await pickIncidentPhoto(context);
      if (context.mounted && image != null) {
        controller.retry(message, image: image);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không mở được ảnh. Vui lòng thử lại.')),
        );
      }
    }
  }

  void _bookRoom(ChatRoom room) => onSend(
    'Đặt phòng ${room.name.replaceFirst('Phòng ', '')} ${room.shift}',
    room: room,
  );

  Future<void> _editRoom(BuildContext context, List<ChatRoom> rooms) async {
    final selected = await showModalBottomSheet<ChatRoom>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final room in rooms)
              ListTile(
                title: Text(room.name),
                subtitle: Text('${room.shift} · ${room.time}'),
                onTap: () => Navigator.pop(context, room),
              ),
          ],
        ),
      ),
    );
    if (context.mounted && selected != null) {
      controller.changeRoom(message, selected);
    }
  }

  Widget _card(BuildContext context, {required Widget child, Color? color}) {
    final colors = Theme.of(context).colorScheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: color ?? colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );
  }
}
