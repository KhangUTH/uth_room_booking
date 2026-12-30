import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_entry.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

typedef ChatHistorySelection = ({ChatHistorySummary item, bool preferCache});

class ChatHistorySheet extends StatefulWidget {
  const ChatHistorySheet({
    super.key,
    required this.loadHistory,
    required this.loadCachedHistory,
    required this.onClearAll,
    required this.onClearSelected,
    required this.currentId,
    this.currentTitle,
  });

  final Future<ChatHistoryResult> Function({ChatHistoryCursor? before})
  loadHistory;
  final Future<ChatHistoryResult> Function() loadCachedHistory;
  final Future<bool> Function() onClearAll;
  final Future<bool> Function(Set<String>) onClearSelected;
  final String currentId;
  final String? currentTitle;

  @override
  State<ChatHistorySheet> createState() => _ChatHistorySheetState();
}

class _ChatHistorySheetState extends State<ChatHistorySheet> {
  final _items = <String, ChatHistorySummary>{};
  ChatHistoryCursor? _next;
  ChatHistoryCursor? _failedBefore;
  bool _loading = true;
  bool _failed = false;
  bool _allSelected = false;
  final _selected = <String>{};
  bool _confirming = false;
  bool get _selecting => _allSelected || _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitial());
  }

  Future<void> _loadInitial() async {
    final cached = await widget.loadCachedHistory();
    if (!mounted) return;
    setState(() {
      _items.addEntries(cached.items.map((item) => MapEntry(item.id, item)));
    });
    await _load();
  }

  Future<void> _deleteSelection() async {
    setState(() => _confirming = true);
    final confirmed = _allSelected
        ? await widget.onClearAll()
        : await widget.onClearSelected(Set.of(_selected));
    if (!mounted) return;
    if (confirmed) {
      Navigator.pop(context);
    } else {
      setState(() => _confirming = false);
    }
  }

  void _toggleSelection(String id) {
    if (_confirming) return;
    setState(() {
      if (_allSelected) {
        _allSelected = false;
        _selected.addAll(_items.keys);
        if (widget.currentTitle != null) _selected.add(widget.currentId);
      }
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  Widget? _selectionMark(String id) => _selecting
      ? Icon(
          _allSelected || _selected.contains(id)
              ? Icons.check_circle
              : Icons.radio_button_unchecked,
          color: AppColors.chatPrimary,
        )
      : null;

  Future<void> _load({ChatHistoryCursor? before}) async {
    setState(() => _loading = true);
    try {
      final result = await widget.loadHistory(before: before);
      if (!mounted) return;
      setState(() {
        if (before == null) _items.clear();
        for (final item in result.items) {
          _items[item.id] = item;
        }
        _selected.removeWhere(
          (id) => id != widget.currentId && !_items.containsKey(id),
        );
        if (!result.syncFailed ||
            result.items.isNotEmpty ||
            result.next != null ||
            before == null) {
          _next = result.next;
        }
        _failed = result.syncFailed;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) {
        setState(() {
          _failedBefore = _failed ? before : null;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Lịch sử trò chuyện',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (_items.isNotEmpty || widget.currentTitle != null || _failed)
              IconButton(
                tooltip: _allSelected ? 'Bỏ chọn tất cả' : 'Chọn tất cả',
                isSelected: _allSelected,
                icon: const _SelectAllIcon(),
                selectedIcon: const Icon(Icons.deselect_rounded),
                color: AppColors.chatPrimary,
                onPressed: _confirming
                    ? null
                    : () => setState(() {
                        _allSelected = !_allSelected;
                        _selected.clear();
                      }),
              ),
            if (_selecting)
              IconButton(
                tooltip: _allSelected ? 'Xóa tất cả' : 'Xóa mục đã chọn',
                color: Theme.of(context).colorScheme.error,
                icon: const Icon(Icons.delete_outline),
                onPressed: _confirming ? null : _deleteSelection,
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.currentTitle case final title?)
          ListTile(
            selected: _allSelected || _selected.contains(widget.currentId),
            leading: const Icon(Icons.chat_bubble_outline),
            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: const Text('Đang mở'),
            iconColor: AppColors.chatPrimary,
            trailing: _selectionMark(widget.currentId),
            onLongPress: () => _toggleSelection(widget.currentId),
            onTap: _selecting ? () => _toggleSelection(widget.currentId) : null,
          ),
        for (final item in _items.values)
          ListTile(
            selected: _allSelected || _selected.contains(item.id),
            leading: const Icon(Icons.history_rounded),
            title: Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing:
                _selectionMark(item.id) ??
                const Icon(Icons.chevron_right_rounded),
            iconColor: AppColors.chatPrimary,
            onLongPress: () => _toggleSelection(item.id),
            onTap: _selecting
                ? () => _toggleSelection(item.id)
                : () => Navigator.pop<ChatHistorySelection>(context, (
                    item: item,
                    preferCache: _loading || _failed,
                  )),
          ),
        if (_loading)
          const LinearProgressIndicator()
        else if (_failed)
          ListTile(
            title: const Text('Chưa đồng bộ được lịch sử.'),
            trailing: TextButton(
              onPressed: () => _load(before: _failedBefore),
              child: const Text('Thử lại'),
            ),
          ),
        if (!_loading && _next != _failedBefore && _next != null)
          TextButton(
            onPressed: () => _load(before: _next),
            child: const Text('Xem cuộc trò chuyện cũ hơn'),
          )
        else if (!_loading &&
            !_failed &&
            _items.isEmpty &&
            widget.currentTitle == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Bạn chưa có cuộc trò chuyện nào.'),
          ),
      ],
    ),
  );
}

class _SelectAllIcon extends StatelessWidget {
  const _SelectAllIcon();

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(IconTheme.of(context).size ?? 24),
    painter: _SelectAllIconPainter(
      IconTheme.of(context).color ?? AppColors.chatPrimary,
    ),
  );
}

class _SelectAllIconPainter extends CustomPainter {
  const _SelectAllIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final fill = Paint()..color = color;
    for (final offset in const [Offset(10, 2), Offset(6, 6)]) {
      final path = Path()
        ..moveTo(offset.dx, offset.dy)
        ..relativeLineTo(12, 0)
        ..relativeLineTo(0, 12)
        ..relativeLineTo(-2.5, 0)
        ..relativeLineTo(0, -9.5)
        ..relativeLineTo(-9.5, 0)
        ..close();
      canvas.drawPath(path, fill);
    }
    canvas.drawRect(const Rect.fromLTWH(2, 10, 12, 12), fill);
    final check = Path()
      ..moveTo(4.8, 16.1)
      ..lineTo(7, 18.5)
      ..lineTo(11.2, 13.8);
    canvas.drawPath(
      check,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.45
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SelectAllIconPainter oldDelegate) =>
      color != oldDelegate.color;
}
