import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_history_entry.dart';
import '../models/chat_history_privacy.dart';

class ChatHistoryStore {
  ChatHistoryStore(this._client, this._userId)
    : _outboxKey = 'uth-chat-outbox-${_client.rest.url}-$_userId';

  final SupabaseClient _client;
  final String _userId;
  final String _outboxKey;
  final _secure = const FlutterSecureStorage();
  static const _turns = 'uth_chat_turns';
  static const _timeout = Duration(seconds: 10);
  static const _historyPageSize = 20;
  static const _turnPageSize = 30;
  static const _clearHistoryKey = 'clear-history';
  final _pending = <String, Map<String, dynamic>?>{};
  late final Future<void> _restored = _restore();
  Future<void> _disk = Future.value();
  Future<bool>? _writing;
  Timer? _retry;
  var _retryDelay = const Duration(seconds: 2);
  bool _isForeground = false;

  void resumeSync() {
    _isForeground = true;
    unawaited(flush());
  }

  void pauseSync() {
    _isForeground = false;
    _retry?.cancel();
    _retry = null;
  }

  void _checkAccount() {
    if (_client.auth.currentUser?.id != _userId) {
      throw StateError('Chat history account changed');
    }
  }

  void save(String conversationId, ChatHistoryTurn turn) {
    _pending[turn.id] = {
      ..._turnRow(conversationId, turn),
      'payload': ChatHistoryEntry.encode(turn.message),
    };
    unawaited(_persist());
    unawaited(flush());
  }

  void remove(String conversationId, Iterable<ChatHistoryTurn> turns) {
    final deletedAt = DateTime.now().toUtc().toIso8601String();
    for (final turn in turns) {
      _pending[turn.id] = {
        ..._turnRow(conversationId, turn),
        'deleted_at': deletedAt,
        'payload': {'text': ''},
      };
    }
    unawaited(_persist());
    unawaited(flush());
  }

  void clearConversation(
    String conversationId,
    Iterable<ChatHistoryTurn> turns,
  ) {
    _pending['clear:$conversationId'] = {
      'clear_conversation_id': conversationId,
    };
    remove(conversationId, turns);
  }

  void clearHistory() {
    _pending.remove(_clearHistoryKey);
    _pending[_clearHistoryKey] = {
      'clear_history_before': DateTime.now().toUtc().toIso8601String(),
    };
    unawaited(_persist());
    unawaited(flush());
  }

  String? get _pendingHistoryCutoff =>
      _pending[_clearHistoryKey]?['clear_history_before'] as String?;

  Map<String, dynamic> _turnRow(String conversationId, ChatHistoryTurn turn) =>
      {
        'id': turn.id,
        'user_id': _userId,
        'conversation_id': conversationId,
        'sent_at': turn.sentAt.toUtc().toIso8601String(),
      };

  Future<void> _restore() async {
    try {
      final raw = await _secure.read(key: _outboxKey);
      if (raw == null) return;
      final stored = jsonDecode(raw) as Map<String, dynamic>;
      final restored = <String, Map<String, dynamic>?>{};
      for (final entry in stored.entries) {
        if (!_pending.containsKey(entry.key)) {
          final row = entry.value as Map<String, dynamic>?;
          if (row?['payload'] case final Map<String, dynamic> payload) {
            row!['payload'] = ChatHistoryPrivacy.scrub(payload);
          }
          restored[entry.key] = row;
        }
      }
      if (restored.isNotEmpty) {
        final live = Map.of(_pending);
        _pending
          ..clear()
          ..addAll(restored)
          ..addAll(live);
      }
      // Rewrite legacy pending input before sending it or letting a retry wait.
      if (_pending.isNotEmpty) {
        await _secure.write(key: _outboxKey, value: jsonEncode(_pending));
      }
    } catch (_) {
      // Remote sync remains available if local secure storage cannot be read.
    }
  }

  Future<void> _persist() => _disk = _disk.then((_) async {
    await _restored;
    try {
      if (_pending.isEmpty) {
        await _secure.delete(key: _outboxKey);
      } else {
        await _secure.write(key: _outboxKey, value: jsonEncode(_pending));
      }
    } catch (_) {
      // Keep pending changes in memory if secure storage is unavailable.
    }
  });

  Future<bool> flush() {
    _retry?.cancel();
    _retry = null;
    return _writing ??= _flush().then((synced) {
      _writing = null;
      if (synced) {
        _retryDelay = const Duration(seconds: 2);
      } else if (_isForeground && _client.auth.currentUser?.id == _userId) {
        _retry = Timer(_retryDelay, () => unawaited(flush()));
        _retryDelay = _retryDelay < const Duration(seconds: 16)
            ? _retryDelay * 2
            : const Duration(seconds: 30);
      }
      return synced;
    });
  }

  Future<bool> _flush() async {
    await _restored;
    await _disk;
    while (_pending.isNotEmpty) {
      final entry = _pending.entries.first;
      try {
        _checkAccount();
        final conversationId = entry.value?['clear_conversation_id'];
        final cutoff = entry.value?['clear_history_before'];
        if (conversationId is String || cutoff is String) {
          var query = _client
              .from(_turns)
              .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
              .eq('user_id', _userId)
              .isFilter('deleted_at', null);
          if (conversationId is String) {
            query = query.eq('conversation_id', conversationId);
          }
          if (cutoff is String) query = query.lte('sent_at', cutoff);
          await query.timeout(_timeout);
        } else if (entry.value case final row?) {
          await _client.from(_turns).upsert(row).timeout(_timeout);
        } else {
          await _client
              .from(_turns)
              .delete()
              .eq('user_id', _userId)
              .eq('id', entry.key)
              .timeout(_timeout);
        }
      } catch (_) {
        return false;
      }
      if (identical(_pending[entry.key], entry.value)) {
        _pending.remove(entry.key);
        await _persist();
      }
    }
    return true;
  }

  Future<ChatHistoryPage<ChatHistorySummary>> history({
    ChatHistoryCursor? before,
    String? excludeId,
  }) async {
    var query = _client
        .from('uth_chat_history')
        .select('conversation_id,title,last_sent_at')
        .eq('user_id', _userId);
    if (excludeId != null) query = query.neq('conversation_id', excludeId);
    if (_pendingHistoryCutoff case final cutoff?) {
      query = query.gt('last_sent_at', cutoff);
    }
    final page = await _readPage(
      query,
      'last_sent_at',
      'conversation_id',
      _historyPageSize,
      before,
    );
    return (
      items: [
        for (final row in page.items)
          if (!_pending.containsKey('clear:${row['conversation_id']}'))
            (
              id: row['conversation_id'] as String,
              title:
                  ChatHistoryPrivacy.containsSensitiveText(
                    row['title'] as String,
                  )
                  ? ChatHistoryPrivacy.hiddenText
                  : row['title'] as String,
              lastSentAt: DateTime.parse(row['last_sent_at'] as String),
            ),
      ],
      next: page.next,
    );
  }

  Future<ChatHistoryPage<ChatHistoryTurn>> read(
    String conversationId, {
    ChatHistoryCursor? before,
  }) async {
    var query = _client
        .from(_turns)
        .select('id,sent_at,payload')
        .eq('user_id', _userId)
        .eq('conversation_id', conversationId)
        .isFilter('deleted_at', null);
    if (_pendingHistoryCutoff case final cutoff?) {
      query = query.gt('sent_at', cutoff);
    }
    final page = await _readPage(query, 'sent_at', 'id', _turnPageSize, before);
    final turns = <ChatHistoryTurn>[];
    for (final row in page.items.reversed) {
      final id = row['id'] as String;
      if (_pending.containsKey(id) &&
          (_pending[id]?['deleted_at'] != null || _pending[id] == null)) {
        continue;
      }
      turns.add((
        id: id,
        sentAt: DateTime.parse(row['sent_at'] as String),
        message: ChatHistoryEntry.decode(
          row['payload'] as Map<String, dynamic>,
          previousTurn: turns.lastOrNull?.message,
        ),
      ));
    }
    return (items: turns, next: page.next);
  }

  Future<ChatHistoryPage<PostgrestMap>> _readPage(
    PostgrestFilterBuilder<PostgrestList> query,
    String timeColumn,
    String idColumn,
    int size,
    ChatHistoryCursor? before,
  ) async {
    _checkAccount();
    if (before != null) {
      final timestamp = before.time.toUtc().toIso8601String();
      query = query.or(
        '$timeColumn.lt.$timestamp,and($timeColumn.eq.$timestamp,'
        '$idColumn.lt.${before.id})',
      );
    }
    final rows = await query
        .order(timeColumn, ascending: false)
        .order(idColumn, ascending: false)
        .limit(size + 1)
        .timeout(_timeout);
    _checkAccount();
    final items = rows.take(size).toList();
    final last = items.lastOrNull;
    return (
      items: items,
      next: rows.length <= size || last == null
          ? null
          : (
              time: DateTime.parse(last[timeColumn] as String),
              id: last[idColumn] as String,
            ),
    );
  }
}
