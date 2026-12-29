import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_history_store.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_entry.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_history_privacy.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';

class _Conversation {
  _Conversation(this.id, this.turns, {this.older, this.savedTitle});

  final String id;
  final List<ChatHistoryTurn> turns;
  ChatHistoryCursor? older;
  final String? savedTitle;
  bool loadingOlder = false;
  String? get title {
    if (older != null && savedTitle != null) return savedTitle;
    final text = turns.firstOrNull?.message.text;
    return text == '' ? 'Cuộc trò chuyện có ảnh' : text;
  }
}

typedef ChatState = ({
  List<ChatMessage> messages,
  bool hasOlderTurns,
  bool loadingOlderTurns,
  bool isLoading,
  Object conversationKey,
});

class ChatController extends Cubit<ChatState> {
  ChatController(this._repository, {ChatHistoryStore? historyStore})
    : _store = historyStore,
      super((
        messages: const [],
        hasOlderTurns: false,
        loadingOlderTurns: false,
        isLoading: false,
        conversationKey: Object(),
      )) {
    _publish();
    if (historyStore != null) {
      _lifecycle = AppLifecycleListener(
        onResume: historyStore.resumeSync,
        onHide: historyStore.pauseSync,
        onDetach: historyStore.pauseSync,
      );
      historyStore.resumeSync();
    }
  }

  final ChatRepository _repository;
  final ChatHistoryStore? _store;
  AppLifecycleListener? _lifecycle;
  var _current = _Conversation(newChatHistoryId(), []);
  final _history = <String, _Conversation>{};

  List<ChatMessage> get _messages =>
      _current.turns.map((turn) => turn.message).toList();
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  Object get conversationKey => _current;
  bool get isLoading => _messages.any((message) => message.reply == null);
  bool get hasOlderTurns => _current.older != null;
  bool get loadingOlderTurns => _current.loadingOlder;
  String? get currentTitle => _current.title;
  String get currentConversationId => _current.id;

  void _publish() {
    final messages = this.messages;
    emit((
      messages: messages,
      hasOlderTurns: hasOlderTurns,
      loadingOlderTurns: loadingOlderTurns,
      isLoading: messages.any((message) => message.reply == null),
      conversationKey: conversationKey,
    ));
  }

  Future<ChatHistoryResult> loadHistory({
    ChatHistoryCursor? before,
    bool cachedOnly = false,
  }) async {
    final rows = <String, ChatHistorySummary>{};
    var syncFailed = false;
    ChatHistoryCursor? next;
    if (_store case final store?) {
      if (before == null && !cachedOnly) syncFailed = !await store.flush();
      try {
        final page = await store.history(
          before: before,
          excludeId: _current.id,
          cachedOnly: cachedOnly,
        );
        syncFailed = syncFailed || (!cachedOnly && store.historyOffline);
        next = page.next;
        for (final entry in page.items) {
          rows[entry.id] = entry;
        }
      } catch (_) {
        syncFailed = true;
      }
    }
    if (before == null && (_store == null || syncFailed || cachedOnly)) {
      for (final conversation in _history.values) {
        if (conversation.title case final title?) {
          rows[conversation.id] = (
            id: conversation.id,
            title: title,
            lastSentAt: conversation.turns.last.sentAt,
          );
        }
      }
    }
    rows.remove(_current.id);
    final items = rows.values.toList()
      ..sort((a, b) => b.lastSentAt.compareTo(a.lastSentAt));
    return (items: items, next: next, syncFailed: syncFailed);
  }

  void startNewConversation() {
    if (_current.turns.isEmpty) return;
    _archiveCurrent();
    _current = _Conversation(newChatHistoryId(), []);
    _publish();
  }

  Future<bool> openConversation(
    String id, {
    String? title,
    bool preferCache = false,
  }) async {
    if (id == _current.id) return true;
    final active = _current;
    var selected = _history[id];
    final store = _store;
    if (store != null && (!preferCache || selected == null)) {
      try {
        var page = preferCache ? await store.read(id, cachedOnly: true) : null;
        if (page == null || page.items.isEmpty) {
          if (await store.flush() || selected == null) {
            page = await store.read(id);
          }
        }
        final inMemory = {
          for (final turn in selected?.turns ?? const <ChatHistoryTurn>[])
            if (turn.message.image != null || turn.message.reply == null)
              turn.id: turn,
        };
        if (page != null) {
          if (page.items.isEmpty && page.next == null) return false;
          selected = _Conversation(
            id,
            [for (final turn in page.items) inMemory[turn.id] ?? turn],
            older: page.next,
            savedTitle: title,
          );
        }
      } catch (_) {
        if (selected == null) rethrow;
      }
    }
    if (selected == null || isClosed || _current != active) return false;
    _archiveCurrent();
    _history.remove(id);
    _current = selected;
    _publish();
    return true;
  }

  Future<bool> loadOlderTurns() async {
    final conversation = _current;
    final before = conversation.older;
    final store = _store;
    if (before == null || store == null || conversation.loadingOlder) {
      return true;
    }
    conversation.loadingOlder = true;
    _publish();
    try {
      final page = await store.read(conversation.id, before: before);
      if (isClosed || _current != conversation) return true;
      final loaded = conversation.turns.map((turn) => turn.id).toSet();
      conversation.turns.insertAll(
        0,
        page.items.where((turn) => !loaded.contains(turn.id)),
      );
      conversation.older = page.next;
      return true;
    } catch (_) {
      return false;
    } finally {
      conversation.loadingOlder = false;
      if (!isClosed && _current == conversation) _publish();
    }
  }

  void _archiveCurrent() {
    if (_current.turns.isNotEmpty) _history[_current.id] = _current;
  }

  void send(
    String text, {
    Uint8List? image,
    ChatRoom? room,
    ChatMessage? replyTo,
    bool preferLocal = false,
  }) {
    final message = text.trim();
    if (isLoading || (message.isEmpty && image == null)) return;
    final anchor = replyTo != null && _messages.contains(replyTo)
        ? replyTo
        : _messages.reversed.where((entry) => entry.reply != null).firstOrNull;
    final lastReply = anchor?.reply?.text;
    final teacherContext =
        anchor?.followUpTopic == ChatTopic.personLookup ||
        lastReply == ChatHistoryPrivacy.teacherReply.text;
    final privacyReply =
        ChatHistoryPrivacy.refusal(
          message,
          afterPersonLookup:
              teacherContext ||
              lastReply == ChatHistoryPrivacy.userReply.text ||
              lastReply == ChatHistoryPrivacy.otherAccountReply.text,
          teacherContext: teacherContext,
        ) ??
        (ChatHistoryPrivacy.containsSensitiveText(message)
            ? ChatHistoryPrivacy.reply
            : null);
    // Refusing a lookup does not make the question itself confidential.
    final blocked = privacyReply != null;
    final recent = blocked
        ? const <ChatReply>[]
        : _messages.reversed
              .skipWhile((turn) => turn != anchor)
              .take(4)
              .map((turn) => turn.reply)
              .whereType<ChatReply>()
              .toList();
    final searches = recent.map((reply) => reply.roomSearch).nonNulls;
    final active = searches.firstOrNull;
    final entry = ChatMessage(
      message,
      recentSearch: active,
      previousPeople: searches
          .skip(1)
          .takeWhile(
            (s) =>
                !s.isEquipment &&
                s.courseCode == active?.courseCode &&
                s.date == active?.date &&
                s.computerRoomsOnly == active?.computerRoomsOnly,
          )
          .map((s) => s.people)
          .nonNulls
          .where((n) => n != active?.people)
          .firstOrNull,
      memoryKinds: [
        for (final reply in recent)
          if (reply.roomSearch case final search?)
            search.isEquipment ? 'equipment' : 'room'
          else if (reply.type == ChatReplyType.schedule)
            'schedule'
          else if (reply.jobs.isNotEmpty)
            'jobs'
          else if (reply.reportNumbers.isNotEmpty)
            'reports',
      ],
      history: blocked
          ? const []
          : ChatHistoryPrivacy.publicHistory(
              _messages.reversed.skipWhile((turn) => turn != anchor).take(2),
            ),
      image: blocked ? null : image,
      room: room,
      preferLocal: preferLocal,
      previousAssets: blocked
          ? const []
          : anchor?.reply?.availableAssets ?? const [],
      previousRoomSearch: blocked ? null : anchor?.followUpRoomSearch,
      previousTopic: blocked ? null : anchor?.followUpTopic,
      previousSchedule: blocked ? null : anchor?.followUpSchedule,
      previousReportNumbers: blocked
          ? const []
          : anchor?.followUpReportNumbers ?? const [],
      previousCampusNumber: blocked ? null : anchor?.followUpCampusNumber,
      previousCatalogYear: blocked ? null : anchor?.followUpCatalogYear,
    )..reply = privacyReply;
    final turn = (
      id: newChatHistoryId(),
      sentAt: DateTime.now(),
      message: entry,
    );
    _current.turns.add(turn);
    _store?.save(_current.id, turn);
    if (blocked) {
      _publish();
      return;
    }
    unawaited(_load(_current, turn));
  }

  void retry(ChatMessage message, {Uint8List? image}) {
    if (!isLoading &&
        _messages.contains(message) &&
        (!message.needsImage || image != null) &&
        message.reply?.type == ChatReplyType.error) {
      if (image != null && message.needsImage) message.image = image;
      final turn = _current.turns.firstWhere((turn) => turn.message == message);
      unawaited(_load(_current, turn));
    }
  }

  void stop() {
    final pending = _messages
        .where((message) => message.reply == null)
        .firstOrNull;
    if (pending != null) removeMessage(pending);
  }

  Future<void> _load(_Conversation conversation, ChatHistoryTurn turn) async {
    final message = turn.message;
    message.reply = null;
    _publish();
    ChatReply reply;
    try {
      reply = await _repository.replyTo(message);
    } catch (_) {
      reply = const ChatReply(
        ChatReplyType.error,
        'Mình chưa tải được câu trả lời.',
      );
    }
    if (isClosed || message.isCancelled || !conversation.turns.contains(turn)) {
      return;
    }
    message.reply = reply;
    _store?.save(conversation.id, turn);
    _publish();
  }

  void clear() {
    _cancelPending(_messages);
    _store?.clearConversation(_current.id, _current.turns);
    _current.turns.clear();
    _current = _Conversation(newChatHistoryId(), []);
    _publish();
  }

  void clearAllHistory() {
    for (final conversation in _history.values) {
      _cancelPending(conversation.turns.map((turn) => turn.message));
      conversation.turns.clear();
    }
    _history.clear();
    _cancelPending(_messages);
    _current.turns.clear();
    _current = _Conversation(newChatHistoryId(), []);
    _store?.clearHistory();
    _publish();
  }

  void clearConversations(Set<String> ids) {
    for (final id in ids) {
      if (id == _current.id) {
        clear();
        continue;
      }
      final conversation = _history.remove(id);
      final turns = conversation?.turns ?? const <ChatHistoryTurn>[];
      _cancelPending(turns.map((turn) => turn.message));
      _store?.clearConversation(id, turns);
      conversation?.turns.clear();
    }
  }

  void removeMessage(ChatMessage message) {
    if (isClosed) return;
    final index = _current.turns.indexWhere((turn) => turn.message == message);
    if (index < 0) return;
    final turn = _current.turns.removeAt(index);
    if (message.reply == null) message.cancel();
    _store?.remove(_current.id, [turn]);
    _publish();
  }

  void _cancelPending(Iterable<ChatMessage> messages) {
    for (final message in messages) {
      if (message.reply == null) message.cancel();
    }
  }

  void confirm(ChatMessage message) {
    message.confirmed = true;
    _publish();
  }

  void changeRoom(ChatMessage message, ChatRoom room) {
    final reply = message.reply;
    if (reply?.type != ChatReplyType.booking || message.confirmed) return;
    message.reply = ChatReply(
      ChatReplyType.booking,
      reply!.text,
      room: room,
      rooms: reply.rooms,
    );
    _publish();
  }

  @override
  Future<void> close() {
    _lifecycle?.dispose();
    _store?.pauseSync();
    _cancelPending(_messages);
    for (final conversation in _history.values) {
      _cancelPending(conversation.turns.map((turn) => turn.message));
    }
    return super.close();
  }
}
