import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class ChatAvailableAssetCard extends StatelessWidget {
  const ChatAvailableAssetCard({
    super.key,
    required this.asset,
    required this.slot,
    required this.onOpen,
  });

  final BookingAsset asset;
  final BookingSlot slot;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.chatBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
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
                      asset.capacity == 0
                          ? Icons.devices_other_outlined
                          : Icons.desktop_windows_outlined,
                      size: 20,
                      color: AppColors.chatPrimary,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asset.name, style: theme.titleSmall),
                        Text(
                          asset.detail,
                          style: theme.bodySmall?.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 1, color: AppColors.chatBorder),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    'Ca ${slot.index + 1} · ${bookingStartTimes[slot.index]} – ${bookingEndTimes[slot.index]}',
                    style: theme.bodySmall?.copyWith(
                      color: AppColors.chatPrimary,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    label: const Text('Mở ca trong Lịch'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatRoomCard extends StatelessWidget {
  const ChatRoomCard({
    super.key,
    required this.room,
    required this.featured,
    required this.onBook,
  });

  final ChatRoom room;
  final bool featured;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final fraction = room.capacity > 0
        ? (room.available / room.capacity).clamp(0.0, 1.0)
        : 0.0;
    final label = '${room.available}/${room.capacity} máy trống';
    final textTheme = Theme.of(context).textTheme;
    const badgeColor = AppColors.chatTint;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.chatBorder),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 9,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(
                    Icons.desktop_windows_outlined,
                    size: 19,
                    color: AppColors.chatPrimary,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(room.name, style: textTheme.titleSmall),
                    Text(
                      '${room.shift} · ${room.time}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Chip(
                label: Text('${(fraction * 100).round()}%'),
                labelStyle: const TextStyle(color: AppColors.chatPrimary),
                backgroundColor: badgeColor,
                side: BorderSide.none,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          LinearProgressIndicator(
            value: fraction.toDouble(),
            color: AppColors.chatPrimary,
            backgroundColor: badgeColor,
            borderRadius: BorderRadius.circular(8),
            minHeight: 6,
            semanticsLabel: label,
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ),
              if (featured)
                FilledButton(onPressed: onBook, child: const Text('Đặt ngay'))
              else
                OutlinedButton(
                  onPressed: onBook,
                  child: const Text('Đặt ngay'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
