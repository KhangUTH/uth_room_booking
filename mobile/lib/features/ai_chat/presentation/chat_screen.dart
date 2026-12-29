import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_controller.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_header.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_history_sheet.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_incident_draft_dialog.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_input_bar.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_turn.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_welcome.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_photo_picker.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_details_sheet.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

enum ChatDestination { schedule, rooms, reports, notices, maintenance }

typedef _ChatDraft = ({Uint8List? image, ChatMessage? replyTo});

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.name,
    required this.controller,
    required this.isTechnician,
    this.live = false,
    this.incidentStore,
    this.onOpenJob,
    this.onProposeEquipment,
  });

  final String name;
  final ChatController controller;
  final bool isTechnician;
  final bool live;
  final IncidentReportStore? incidentStore;
  final Future<void> Function(TechnicianTask)? onOpenJob;
  final Future<void> Function()? onProposeEquipment;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  int _entranceSequence = 0;
  ChatReply? _newAvailabilityReply;
  (ChatMessage, Stopwatch)? _pendingTiming;
  final _scroll = ScrollController();
  _ChatDraft _draft = (image: null, replyTo: null);
  ChatController get _chat => widget.controller;

  bool _openingReport = false;

  Future<void> _openReport(int number) async {
    final store = widget.incidentStore;
    if (store == null || _openingReport) return;
    _openingReport = true;
    try {
      final saved = await store.reportByNumber(number);
      if (!mounted) return;
      if (saved == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không tìm thấy báo cáo trong tài khoản của bạn.'),
          ),
        );
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        builder: (_) => LiveIncidentReportDetails(store: store, initial: saved),
      );
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa mở được báo cáo. Bạn thử lại nhé.'),
          ),
        );
      }
    } finally {
      _openingReport = false;
    }
  }

  void _setPhoto(Uint8List? photo) =>
      setState(() => _draft = (image: photo, replyTo: _draft.replyTo));

  void _setReply(ChatMessage? message) =>
      setState(() => _draft = (image: _draft.image, replyTo: message));

  void _clearDraft() => setState(() => _draft = (image: null, replyTo: null));

  @override
  void dispose() {
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text, {bool attachImage = false, ChatRoom? room}) {
    final draft = _draft;
    final photo = attachImage ? draft.image : null;
    if (_chat.isLoading || (text.trim().isEmpty && photo == null)) return;
    final timer = kDebugMode ? (Stopwatch()..start()) : null;
    FocusManager.instance.primaryFocus?.unfocus();
    _chat.send(
      text,
      image: photo,
      room: room,
      replyTo: attachImage ? draft.replyTo : null,
      preferLocal: !attachImage,
    );
    if (timer != null && _chat.messages.isNotEmpty) {
      _pendingTiming = (_chat.messages.last, timer);
    }
    if (attachImage) {
      _input.clear();
      _clearDraft();
    }
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _pickPhoto() async {
    final photo = await _choosePhoto();
    if (mounted && photo != null) _setPhoto(photo);
  }

  Future<Uint8List?> _choosePhoto() async {
    try {
      return await pickIncidentPhoto(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không mở được ảnh. Vui lòng thử lại.')),
        );
      }
      return null;
    }
  }

  Future<void> _clear() async {
    if (await _confirmClear() && mounted) {
      _chat.clear();
      _resetDraft();
    }
  }

  Future<bool> _clearAllHistory() async {
    if (!await _confirmClear(all: true) || !mounted) return false;
    _chat.clearAllHistory();
    _resetDraft();
    return true;
  }

  Future<bool> _clearSelectedHistory(Set<String> ids) async {
    if (!await _confirmClear(selectedCount: ids.length) || !mounted) {
      return false;
    }
    final clearsCurrent = ids.contains(_chat.currentConversationId);
    _chat.clearConversations(ids);
    if (clearsCurrent) _resetDraft();
    return true;
  }

  Future<bool> _confirmClear({bool all = false, int? selectedCount}) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            title: Text(
              all
                  ? 'Xóa toàn bộ lịch sử?'
                  : selectedCount == null
                  ? 'Xóa hội thoại?'
                  : 'Xóa $selectedCount cuộc trò chuyện?',
            ),
            content: all
                ? const Text(
                    'Tất cả cuộc trò chuyện, kể cả cuộc đang mở, sẽ bị xóa khỏi tài khoản.',
                  )
                : null,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Giữ lại'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(all ? 'Xóa tất cả' : 'Xóa'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _openHistory() async {
    final selected = await showModalBottomSheet<ChatHistorySelection>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => ChatHistorySheet(
        loadHistory: _chat.loadHistory,
        loadCachedHistory: () => _chat.loadHistory(cachedOnly: true),
        currentTitle: _chat.currentTitle,
        currentId: _chat.currentConversationId,
        onClearAll: _clearAllHistory,
        onClearSelected: _clearSelectedHistory,
      ),
    );
    if (!mounted || selected == null) return;
    try {
      if (await _chat.openConversation(
        selected.item.id,
        title: selected.item.title,
        preferCache: selected.preferCache,
      )) {
        if (mounted) _resetDraft();
        return;
      }
    } catch (_) {
      // Keep the current conversation and draft when the history cannot load.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Chưa mở được cuộc trò chuyện.')),
    );
  }

  Future<void> _loadOlderTurns() async {
    if (await _chat.loadOlderTurns() || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Chưa tải được tin nhắn cũ hơn.')),
    );
  }

  void _startNewConversation() {
    _chat.startNewConversation();
    _entranceSequence++;
    _resetDraft();
  }

  void _resetDraft() {
    FocusManager.instance.primaryFocus?.unfocus();
    _input.clear();
    _clearDraft();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _editIncident(ChatMessage message) async {
    if (widget.live) {
      var photo = message.image;
      if (message.needsImage) {
        final replace = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Ảnh cũ không còn trong phiên này'),
            content: const Text(
              'Bạn có thể chọn lại ảnh trước khi mở bản nháp báo cáo.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Tiếp tục không ảnh'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Chọn lại ảnh'),
              ),
            ],
          ),
        );
        if (!mounted || replace == null) return;
        if (replace) {
          photo = await _choosePhoto();
          if (!mounted || photo == null) return;
        }
      }
      final IncidentReportDraft draft = (
        description: message.text,
        photo: photo,
      );
      Navigator.pop(context, draft);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => ChatIncidentDraftDialog(message: message),
    );
    if (mounted && confirmed == true) _chat.confirm(message);
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<ChatController, ChatState>(
    bloc: _chat,
    listenWhen: (previous, current) =>
        previous.conversationKey == current.conversationKey &&
        previous.isLoading &&
        !current.isLoading,
    listener: (_, conversation) {
      final last = conversation.messages.lastOrNull;
      final reply = last?.reply;
      final timing = _pendingTiming;
      _pendingTiming = null;
      if (timing != null && identical(last, timing.$1) && reply != null) {
        final ready = timing.$2.elapsedMilliseconds;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(_chat.state.messages.lastOrNull, last)) {
            debugPrint(
              'UTH AI timing readyMs=$ready frameMs=${timing.$2.elapsedMilliseconds}',
            );
          }
        });
      }
      _newAvailabilityReply = reply?.type == ChatReplyType.availability
          ? reply
          : null;
    },
    builder: (_, conversation) => _buildChat(conversation),
  );

  Widget _buildChat(ChatState conversation) {
    final draft = _draft;
    final messages = conversation.messages;
    return Scaffold(
      backgroundColor: ChatSurface.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFBFCFE), Color(0xFFF3F7FA)],
          ),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                children: [
                  ChatHeader(
                    isLoading: conversation.isLoading,
                    canClear: messages.isNotEmpty,
                    onNewConversation: _startNewConversation,
                    onOpenHistory: _openHistory,
                    onClear: _clear,
                  ),
                  Expanded(
                    child: messages.isEmpty && !conversation.hasOlderTurns
                        ? ChatWelcome(
                            name: widget.name,
                            onSend: _send,
                            isTechnician: widget.isTechnician,
                          )
                        : ListView.builder(
                            reverse: true,
                            controller: _scroll,
                            padding: const EdgeInsets.all(12),
                            itemCount:
                                messages.length +
                                (conversation.hasOlderTurns ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index == messages.length) {
                                return Center(
                                  child: conversation.loadingOlderTurns
                                      ? const LinearProgressIndicator()
                                      : TextButton(
                                          onPressed: _loadOlderTurns,
                                          child: const Text(
                                            'Xem tin nhắn cũ hơn',
                                          ),
                                        ),
                                );
                              }
                              final message =
                                  messages[messages.length - 1 - index];
                              final animateAvailability =
                                  _newAvailabilityReply != null &&
                                  identical(
                                    message.reply,
                                    _newAvailabilityReply,
                                  );
                              if (animateAvailability) {
                                _newAvailabilityReply = null;
                              }
                              return ChatTurn(
                                key: ObjectKey(message),
                                message: message,
                                latest: index == 0,
                                animateAvailability: animateAvailability,
                                isTechnician: widget.isTechnician,
                                live: widget.live,
                                controller: _chat,
                                onOpenJob: widget.onOpenJob,
                                onProposeEquipment: widget.onProposeEquipment,
                                onSend: _send,
                                onOpenSchedule: () => Navigator.pop(
                                  context,
                                  ChatDestination.schedule,
                                ),
                                onOpenAvailability: (choice) =>
                                    Navigator.pop(context, choice),
                                onOpenRooms: () => Navigator.pop(
                                  context,
                                  ChatDestination.rooms,
                                ),
                                onOpenReports: () => Navigator.pop(
                                  context,
                                  ChatDestination.reports,
                                ),
                                onOpenReport: widget.incidentStore == null
                                    ? null
                                    : _openReport,
                                onOpenActivity: (topic) => Navigator.pop(
                                  context,
                                  topic.isLabNotice
                                      ? ChatDestination.notices
                                      : ChatDestination.maintenance,
                                ),
                                onEditIncident: _editIncident,
                                onFollowUp: (message) {
                                  _setReply(message);
                                  _inputFocus.requestFocus();
                                },
                              );
                            },
                          ),
                  ),
                  ChatInputBar(
                    key: ValueKey(_entranceSequence),
                    input: _input,
                    focusNode: _inputFocus,
                    replyPreview: messages.contains(draft.replyTo)
                        ? draft.replyTo?.reply?.text
                        : null,
                    onClearReply: () => _setReply(null),
                    image: draft.image,
                    onPickPhoto: widget.isTechnician ? null : _pickPhoto,
                    onRemovePhoto: () => _setPhoto(null),
                    onSend: (text) => _send(text, attachImage: true),
                    onStop: conversation.isLoading ? _chat.stop : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
