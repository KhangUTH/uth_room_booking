import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

const _teal = Color(0xFF0A7A7D);
const _ink = Color(0xFF163D48);
const _muted = Color(0xFF4A6B6B);
const _tint = Color(0xFFE0F1EF);

class ChatRoomSuggestions extends StatefulWidget {
  const ChatRoomSuggestions({
    super.key,
    required this.assets,
    required this.onOpen,
    required this.animate,
  });

  final List<({BookingSlot slot, BookingAsset asset})> assets;
  final void Function(BookingSlot slot, BookingAsset asset) onOpen;
  final bool animate;

  @override
  State<ChatRoomSuggestions> createState() => _ChatRoomSuggestionsState();
}

class _ChatRoomSuggestionsState extends State<ChatRoomSuggestions>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  static const _limit = 5;
  static const _motionDuration = 500;
  late final AnimationController _entrance;
  bool _expanded = false;

  Map<String, List<({BookingSlot slot, BookingAsset asset})>> get _rooms {
    final rooms = <String, List<({BookingSlot slot, BookingAsset asset})>>{};
    for (final entry in widget.assets) {
      rooms.putIfAbsent(entry.asset.bookingKey, () => []).add(entry);
    }
    return rooms;
  }

  @override
  bool get wantKeepAlive => _expanded;

  @override
  void initState() {
    super.initState();
    final count = math.min(_rooms.length, _limit);
    _entrance = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: 450 + (count - 1) * 180 + _motionDuration,
      ),
      value: widget.animate ? 0 : 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (!_entrance.isAnimating && _entrance.value == 0) {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  Widget _appear(Widget child, int delay) {
    final duration = _entrance.duration!.inMilliseconds;
    final curve = Interval(
      delay / duration,
      (delay + _motionDuration) / duration,
      curve: Curves.easeOutCubic,
    );
    return AnimatedBuilder(
      animation: _entrance,
      child: child,
      builder: (context, child) {
        final progress = curve.transform(_entrance.value);
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - progress)),
            child: Transform.scale(scale: .97 + .03 * progress, child: child),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final catalog = context.select<ShellCatalogController?, AssetCatalog?>(
      (controller) => controller?.state.catalog,
    );
    final equipment = widget.assets.firstOrNull?.asset.capacity == 0;
    final rooms = _rooms.values.where(
      (entries) =>
          entries.first.asset.capacity == 0 ||
          catalog?.roomUnavailable(entries.first.asset.bookingKey) != true,
    );
    final count = rooms.length;
    if (count == 0) {
      return Text(
        equipment
            ? 'Các thiết bị đã gợi ý hiện không khả dụng. Bạn hãy tìm lại nhé.'
            : 'Các phòng đã gợi ý hiện không khả dụng. Bạn hãy tìm lại nhé.',
      );
    }
    final visible = _expanded ? count : math.min(count, _limit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        _appear(
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
            child: Row(
              children: [
                const Icon(Icons.grid_view_rounded, size: 14, color: _teal),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    equipment ? 'THIẾT BỊ ĐỀ XUẤT' : 'PHÒNG MÁY ĐỀ XUẤT',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: .7,
                      color: _muted,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  height: 24,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _tint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${count.toString().padLeft(2, '0')} ${equipment ? 'THIẾT BỊ' : 'PHÒNG'}',
                    style: const TextStyle(
                      color: ChatSurface.action,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          250,
        ),
        for (final (index, entries) in rooms.take(visible).indexed)
          if (index < _limit)
            _appear(
              _SuggestedRoomCard(
                asset: entries.first.asset,
                slots: entries.map((entry) => entry.slot).toList(),
                onOpen: (slot) => widget.onOpen(slot, entries.first.asset),
              ),
              450 + index * 180,
            )
          else
            _SuggestedRoomCard(
              asset: entries.first.asset,
              slots: entries.map((entry) => entry.slot).toList(),
              onOpen: (slot) => widget.onOpen(slot, entries.first.asset),
            ),
        if (!_expanded && count > _limit)
          TextButton.icon(
            onPressed: () {
              setState(() => _expanded = true);
              updateKeepAlive();
            },
            icon: const Icon(Icons.expand_more, size: 18, color: _teal),
            label: const Text(
              'Xem thêm',
              style: TextStyle(color: ChatSurface.action),
            ),
          ),
      ],
    );
  }
}

class _SuggestedRoomCard extends StatelessWidget {
  const _SuggestedRoomCard({
    required this.asset,
    required this.slots,
    required this.onOpen,
  });

  final BookingAsset asset;
  final List<BookingSlot> slots;
  final ValueChanged<BookingSlot> onOpen;

  @override
  Widget build(BuildContext context) {
    final room = asset.name.replaceFirst(
      RegExp(r'^Phòng(?: máy)?\s+', caseSensitive: false),
      '',
    );
    final location = asset.detail
        .split('·')
        .map((part) => part.trim())
        .where(
          (part) =>
              part.isNotEmpty &&
              !RegExp(r'^\d+\s*máy$', caseSensitive: false).hasMatch(part),
        )
        .join(' · ')
        .replaceAll(RegExp(r',\s*'), ' · ');
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ChatSurface.aiBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(gradient: ChatSurface.ai),
        child: InkWell(
          onTap: slots.length == 1 ? () => onOpen(slots.single) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (asset.capacity == 0)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  horizontalTitleGap: 10,
                  leading: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: _tint,
                      borderRadius: BorderRadius.all(Radius.circular(10)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(9),
                      child: Icon(
                        Icons.devices_other_outlined,
                        size: 18,
                        color: _teal,
                      ),
                    ),
                  ),
                  title: Text(
                    asset.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: _ink,
                    ),
                  ),
                  subtitle: asset.detail.isEmpty
                      ? null
                      : Text(
                          asset.detail,
                          style: const TextStyle(fontSize: 12, color: _muted),
                        ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                SizedBox(
                                  width: 8,
                                  height: 2,
                                  child: ColoredBox(color: _teal),
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'PHÒNG MÁY',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: _teal,
                                    letterSpacing: .7,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              room,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: _ink,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            _RoomMeta(
                              location: location,
                              capacity: asset.capacity,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SvgPicture.asset(
                        'assets/images/ai_chat/room_available.svg',
                        width: 84,
                        height: 55,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ),
                ),
              for (final slot in slots) ...[
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFE3EFEE),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircleAvatar(
                            radius: 14,
                            backgroundColor: _tint,
                            child: Icon(
                              Icons.access_time_rounded,
                              size: 15,
                              color: _teal,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CA ${slot.index + 1}',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: .5,
                                  color: _muted,
                                ),
                              ),
                              Text(
                                '${bookingStartTimes[slot.index]} – ${bookingEndTimes[slot.index]}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: _ink,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      _OpenSlotButton(onOpen: () => onOpen(slot)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomMeta extends StatelessWidget {
  const _RoomMeta({required this.location, required this.capacity});

  final String location;
  final int capacity;

  @override
  Widget build(BuildContext context) => DefaultTextStyle(
    style: const TextStyle(fontSize: 11, color: _muted),
    child: Row(
      children: [
        if (location.isNotEmpty) ...[
          const Icon(Icons.location_on_outlined, color: _muted, size: 11),
          const SizedBox(width: 3),
          Flexible(
            child: Text(location, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          const SizedBox(
            width: 1,
            height: 10,
            child: ColoredBox(color: ChatSurface.aiBorder),
          ),
          const SizedBox(width: 6),
        ],
        const Icon(Icons.desktop_windows_outlined, color: _muted, size: 11),
        const SizedBox(width: 3),
        Text('$capacity máy'),
      ],
    ),
  );
}

class _OpenSlotButton extends StatelessWidget {
  const _OpenSlotButton({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Container(
          constraints: const BoxConstraints(minWidth: 136, minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: ChatSurface.primary,
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Mở ca trong Lịch',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 6),
              Icon(Icons.north_east_rounded, size: 12, color: Colors.white),
            ],
          ),
        ),
      ),
    ),
  );
}
