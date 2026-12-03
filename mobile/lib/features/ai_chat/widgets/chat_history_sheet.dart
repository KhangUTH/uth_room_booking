import 'dart:async';

import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../models/chat_history_entry.dart';

class ChatHistorySheet extends StatefulWidget {
  const ChatHistorySheet({
    super.key,
    required this.loadHistory,
    required this.onClearAll,
    this.currentTitle,
  });

  final Future<ChatHistoryResult> Function({ChatHistoryCursor? before})
  loadHistory;
  final Future<bool> Function() onClearAll;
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
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _clearAll() async {
    setState(() => _confirming = true);
    final confirmed = await widget.onClearAll();
    if (!mounted) return;
    if (confirmed) {
      Navigator.pop(context);
    } else {
      setState(() => _confirming = false);
    }
  }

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
        if (!result.syncFailed || result.next != null || before == null) {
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
        Text(
          'Lịch sử trò chuyện',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (_items.isNotEmpty || widget.currentTitle != null || _failed) ...[
          CheckboxListTile(
            value: _allSelected,
            onChanged: _confirming
                ? null
                : (selected) =>
                      setState(() => _allSelected = selected ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Chọn tất cả'),
          ),
          if (_allSelected)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: _confirming ? null : _clearAll,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Xóa tất cả'),
              ),
            ),
        ],
        if (widget.currentTitle case final title?)
          ListTile(
            selected: _allSelected,
            leading: const Icon(Icons.chat_bubble_outline),
            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: const Text('Đang mở'),
            iconColor: AppColors.chatPrimary,
          ),
        for (final item in _items.values)
          ListTile(
            selected: _allSelected,
            leading: const Icon(Icons.history_rounded),
            title: Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            iconColor: AppColors.chatPrimary,
            onTap: _allSelected ? null : () => Navigator.pop(context, item),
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
          )
        else if (_next case final next?)
          TextButton(
            onPressed: () => _load(before: next),
            child: const Text('Xem cuộc trò chuyện cũ hơn'),
          )
        else if (_items.isEmpty && widget.currentTitle == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Bạn chưa có cuộc trò chuyện nào.'),
          ),
      ],
    ),
  );
}
