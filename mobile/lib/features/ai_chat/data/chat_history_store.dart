import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_entry.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_privacy.dart';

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
  final _cachedPages = <String, PostgrestList>{};
  int _cacheRevision = 0;
  bool historyOffline = false;
  String get _cacheKey => '$_outboxKey-cache';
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
    final payload = ChatHistoryEntry.encode(turn.message);
    final row = _pending[turn.id] = {
      ..._turnRow(conversationId, turn),
      'payload': payload,
    };
    _updateCache(() {
      final key = _pageKey(conversationId, null);
      _cacheRows(key, row, 'id', 'sent_at', _turnPageSize);
      final summaries = _cachedPages[_pageKey('', null)] ?? [];
      final previous = summaries
          .where((item) => item['conversation_id'] == conversationId)
          .firstOrNull;
      final sentAt = row['sent_at'] as String;
      final last = previous?['last_sent_at'] as String?;
      final text = payload['text'] as String;
      _cacheRows(
        _pageKey('', null),
        {
          'conversation_id': conversationId,
          'title':
              previous?['title'] ??
              (text.isEmpty ? 'Cuộc trò chuyện có ảnh' : text),
          'last_sent_at': last != null && last.compareTo(sentAt) > 0
              ? last
              : sentAt,
        },
        'conversation_id',
        'last_sent_at',
        _historyPageSize,
      );
    });
    unawaited(_persist());
    unawaited(flush());
  }

  void remove(String conversationId, Iterable<ChatHistoryTurn> turns) {
    final deletedAt = DateTime.now().toUtc().toIso8601String();
    final ids = <String>{};
    for (final turn in turns) {
      ids.add(turn.id);
      _pending[turn.id] = {
        ..._turnRow(conversationId, turn),
        'deleted_at': deletedAt,
        'payload': {'text': ''},
      };
    }
    _updateCache(() {
      for (final entry in _cachedPages.entries) {
        if (entry.key.startsWith('$conversationId|')) {
          entry.value.removeWhere((row) => ids.contains(row['id']));
        }
      }
      final remaining = _cachedPages[_pageKey(conversationId, null)];
      for (final entry in _cachedPages.entries) {
        if (!entry.key.startsWith('|')) continue;
        final summary = entry.value.indexWhere(
          (row) => row['conversation_id'] == conversationId,
        );
        if (summary < 0) continue;
        if (remaining == null || remaining.isEmpty) {
          entry.value.removeAt(summary);
        } else {
          final payload = remaining.last['payload'] as Map;
          final title = payload['text'] as String;
          entry.value[summary] = {
            'conversation_id': conversationId,
            'title': title.isEmpty ? 'Cuộc trò chuyện có ảnh' : title,
            'last_sent_at': remaining.first['sent_at'],
          };
        }
      }
    });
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
    _updateCache(() {
      _cachedPages.removeWhere((key, _) => key.startsWith('$conversationId|'));
    });
    remove(conversationId, turns);
  }

  void clearHistory() {
    _pending.remove(_clearHistoryKey);
    _pending[_clearHistoryKey] = {
      'clear_history_before': DateTime.now().toUtc().toIso8601String(),
    };
    _updateCache(_cachedPages.clear);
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
      final cached = await _secure.read(key: _cacheKey);
      if (cached != null) {
        final pages = jsonDecode(cached) as Map<String, dynamic>;
        for (final entry in pages.entries) {
          _cachedPages[entry.key] = List<PostgrestMap>.from(
            entry.value as List,
          );
        }
      }
    } catch (_) {
      _cachedPages.clear();
    }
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

  void _updateCache(void Function() update) {
    _cacheRevision++;
    _disk = _disk.then((_) async {
      await _restored;
      update();
      try {
        if (_cachedPages.isEmpty) {
          await _secure.delete(key: _cacheKey);
        } else {
          await _secure.write(key: _cacheKey, value: jsonEncode(_cachedPages));
        }
      } catch (_) {
        // Remote history is still available when device storage fails.
      }
    });
  }

  String _pageKey(String conversationId, ChatHistoryCursor? before) =>
      '$conversationId|${before?.time.toUtc().toIso8601String() ?? ''}|${before?.id ?? ''}';

  void _putPage(String key, PostgrestList rows) {
    _cachedPages.remove(key);
    _cachedPages[key] = rows;
    if (_cachedPages.length > 60) _cachedPages.remove(_cachedPages.keys.first);
  }

  void _cacheRows(
    String key,
    PostgrestMap row,
    String idColumn,
    String timeColumn,
    int size,
  ) {
    final rows =
        [
          row,
          for (final previous in _cachedPages[key] ?? <PostgrestMap>[])
            if (previous[idColumn] != row[idColumn]) previous,
        ]..sort((a, b) {
          final time = (b[timeColumn] as String).compareTo(
            a[timeColumn] as String,
          );
          return time == 0
              ? (b[idColumn] as String).compareTo(a[idColumn] as String)
              : time;
        });
    _putPage(key, rows.take(size + 1).toList());
  }

  bool _visible(PostgrestMap row, String conversationId, String timeColumn) {
    if (_pending.containsKey('clear:$conversationId')) return false;
    final cutoff = _pendingHistoryCutoff;
    return cutoff == null ||
        DateTime.parse(row[timeColumn] as String)
            .isAfter(DateTime.parse(cutoff));
  }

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
    bool cachedOnly = false,
  }) async {
    var query = _client
        .from('uth_chat_history')
        .select('conversation_id,title,last_sent_at')
        .eq('user_id', _userId);
    if (_pendingHistoryCutoff case final cutoff?) {
      query = query.gt('last_sent_at', cutoff);
    }
    final page = await _readPage(
      query,
      'last_sent_at',
      'conversation_id',
      _historyPageSize,
      before,
      conversationId: '',
      excludeId: excludeId,
      cachedOnly: cachedOnly,
    );
    return (
      items: [
        for (final row in page.items)
          if (_visible(row, row['conversation_id'] as String, 'last_sent_at'))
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
    bool cachedOnly = false,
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
    final page = await _readPage(
      query,
      'sent_at',
      'id',
      _turnPageSize,
      before,
      conversationId: conversationId,
      cachedOnly: cachedOnly,
    );
    final turns = <ChatHistoryTurn>[];
    for (final row in page.items.reversed) {
      final id = row['id'] as String;
      if (!_visible(row, conversationId, 'sent_at') ||
          _pending.containsKey(id) &&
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
    ChatHistoryCursor? before, {
    required String conversationId,
    String? excludeId,
    required bool cachedOnly,
  }) async {
    _checkAccount();
    if (before != null) {
      final timestamp = before.time.toUtc().toIso8601String();
      query = query.or(
        '$timeColumn.lt.$timestamp,and($timeColumn.eq.$timestamp,'
        '$idColumn.lt.${before.id})',
      );
    }
    final key = _pageKey(conversationId, before);
    final revision = _cacheRevision;
    PostgrestList rows;
    if (cachedOnly) {
      await _restored;
      await _disk;
      rows = _cachedPages[key] ?? [];
    } else {
      try {
        rows = await query
            .order(timeColumn, ascending: false)
            .order(idColumn, ascending: false)
            .limit(size + (conversationId.isEmpty ? 2 : 1))
            .timeout(_timeout);
        _checkAccount();
        if (revision == _cacheRevision) {
          _updateCache(
            () => _putPage(key, [
              for (final row in rows)
                {
                  ...row,
                  if (row['payload'] case final Map<String, dynamic> payload)
                    'payload': ChatHistoryPrivacy.scrub(payload),
                  if (row['title'] case final String title
                      when ChatHistoryPrivacy.containsSensitiveText(title))
                    'title': ChatHistoryPrivacy.hiddenText,
                },
            ]),
          );
          await _disk;
        }
        if (conversationId.isEmpty) historyOffline = false;
      } catch (_) {
        if (conversationId.isEmpty) historyOffline = true;
        await _restored;
        await _disk;
        _checkAccount();
        rows =
            _cachedPages[key] ?? (throw StateError('No cached chat history'));
      }
    }
    _checkAccount();
    if (excludeId != null) {
      rows = rows.where((row) => row[idColumn] != excludeId).toList();
    }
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
