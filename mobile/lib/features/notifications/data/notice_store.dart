import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/platform/app_permissions.dart';
import '../../../core/realtime/foreground_realtime_refresh.dart';
import '../models/app_notice.dart';

typedef NoticeInboxState = ({
  List<AppNotice> notices,
  Set<int> read,
  Set<int> saved,
  bool loading,
  bool loadFailed,
});

class NoticeStore extends Cubit<NoticeInboxState> {
  NoticeStore(this._client, {this.pushPreferenceKey})
    : super((
        notices: const [],
        read: const {},
        saved: const {},
        loading: true,
        loadFailed: false,
      ));

  void _publish() => emit((
    notices: List.unmodifiable(notices),
    read: Set.unmodifiable(read),
    saved: Set.unmodifiable(saved),
    loading: loading,
    loadFailed: loadFailed,
  ));

  final SupabaseClient _client;
  final String? pushPreferenceKey;
  Future<void>? _restoringPush;
  static bool get supportsPush =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static String pushKey(String role, String account) =>
      'push_notifications.$role.$account';
  final read = <int>{};
  final saved = <int>{};
  final _bookingIds = <int, String>{};
  final _incidentReportIds = <int, String>{};
  final _proposalIds = <int, String>{};
  List<AppNotice> notices = [];
  ForegroundRealtimeRefresh? _realtime;
  Future<void>? _refreshing;
  bool loading = true;
  bool loadFailed = false;
  int _revision = 0;
  bool _pushEnabled = false;
  int? _latestNoticeId;
  List<Map<String, dynamic>>? _lastRows;

  void start() {
    _restoringPush = _restorePush();
    unawaited(refresh());
    _realtime ??= ForegroundRealtimeRefresh(
      _client,
      'uth-mobile-notices:${_client.auth.currentUser?.id}',
      fallbackInterval: const Duration(seconds: 15),
      refresh: () async {
        await _refreshing;
        if (!isClosed) await refresh();
      },
    )..start();
  }

  Future<void> _restorePush() async {
    final key = pushPreferenceKey;
    if (!supportsPush || key == null) return;
    try {
      if (await SharedPreferencesAsync().getBool(key) == true && !isClosed) {
        await _registerPush();
      }
    } catch (_) {
      // The inbox remains available when Android or FCM is unavailable.
    }
  }

  Future<bool> _registerPush() async {
    final permissions = await AppPermissions.readStatuses();
    if (permissions['notifications'] != 'granted') return false;
    final token = await AppPermissions.androidPushToken().timeout(
      const Duration(seconds: 10),
    );
    if (isClosed || token == null || token.isEmpty) return false;
    await _client
        .rpc<void>(
          'set_mobile_notification_token',
          params: {'device_token': token},
        )
        .timeout(const Duration(seconds: 10));
    if (!isClosed) _pushEnabled = true;
    return true;
  }

  Future<bool> setPushEnabled(bool enabled) async {
    await _restoringPush;
    if (!supportsPush || isClosed) return false;
    if (enabled) return _registerPush();
    await unregisterPush();
    return true;
  }

  Future<void> unregisterPush() async {
    if (!supportsPush) return;
    await _restoringPush;
    _pushEnabled = false;
    final session = _client.auth.currentSession;
    if (session == null) return;
    await _client
        .rpc<void>(
          'set_mobile_notification_token',
          params: {'device_token': null},
        )
        .timeout(const Duration(seconds: 5));
  }

  String? bookingId(int noticeId) => _bookingIds[noticeId];

  String? incidentReportId(int noticeId) => _incidentReportIds[noticeId];

  String? proposalId(int noticeId) => _proposalIds[noticeId];

  Future<void> refresh() => _refreshing ??= _load().whenComplete(() {
    _refreshing = null;
  });

  Future<void> _load() async {
    final revision = _revision;
    final wasLoading = loading;
    final hadFailed = loadFailed;
    var changed = false;
    try {
      final rows = await _client
          .from('app_notifications')
          .select(
            'id,booking_id,incident_report_id,maintenance_proposal_id,title,message,created_at,is_read,is_saved',
          )
          .order('id', ascending: false)
          .timeout(const Duration(seconds: 10));
      if (isClosed || revision != _revision) return;
      loadFailed = false;
      final previousRows = _lastRows;
      if (previousRows != null &&
          previousRows.length == rows.length &&
          Iterable<int>.generate(rows.length)
              .every((index) => mapEquals(previousRows[index], rows[index]))) {
        return;
      }
      changed = true;
      notices = [
        for (final row in rows)
          (
            id: row['id'] as int,
            icon: Icons.event_note_outlined,
            title: row['title'] as String,
            message: row['message'] as String,
            metadata: _formatDate(row['created_at'] as String),
            age: '',
          ),
      ];
      _bookingIds.clear();
      _incidentReportIds.clear();
      _proposalIds.clear();
      read.clear();
      saved.clear();
      for (final row in rows) {
        final id = row['id'] as int;
        if (row['maintenance_proposal_id'] case final String proposalId) {
          _proposalIds[id] = proposalId;
        }
        if (row['incident_report_id'] case final String reportId) {
          _incidentReportIds[id] = reportId;
        }
        if (row['booking_id'] case final String bookingId) {
          _bookingIds[id] = bookingId;
        }
        if (row['is_read'] == true) read.add(id);
        if (row['is_saved'] == true) saved.add(id);
      }
      _lastRows = rows;
      final previousId = _latestNoticeId;
      final newestId = notices.firstOrNull?.id ?? 0;
      if (previousId == null || newestId > previousId) {
        _latestNoticeId = newestId;
      }
      if (_pushEnabled &&
          previousId != null &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        for (final notice in notices.reversed) {
          if (notice.id <= previousId || read.contains(notice.id)) continue;
          unawaited(
            AppPermissions.showForegroundNotification(
              id: notice.id,
              title: notice.title,
              body: notice.message,
            ),
          );
        }
      }
    } catch (_) {
      if (isClosed || revision != _revision) return;
      loadFailed = true;
    } finally {
      if (!isClosed) {
        loading = false;
        if (changed || wasLoading || loadFailed != hadFailed) _publish();
      }
    }
  }

  String _formatDate(String timestamp) {
    final time = DateTime.parse(timestamp)
        .toUtc()
        .add(const Duration(hours: 7));
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${pad(time.hour)}:${pad(time.minute)} · ${pad(time.day)}/${pad(time.month)}/${time.year}';
  }

  Future<void> markRead(int id) async {
    if (read.contains(id)) return;
    await _update(id, 'is_read', true, read);
  }

  Future<void> setSaved(int id, bool value) =>
      _update(id, 'is_saved', value, saved);

  Future<void> deleteNotices(Set<int> ids) async {
    if (ids.isEmpty) return;
    await _client
        .rpc<void>(
          'delete_my_app_notifications',
          params: {'notice_ids': ids.toList()},
        )
        .timeout(const Duration(seconds: 10));
    if (isClosed) return;
    _revision++;
    _lastRows = null;
    notices = notices.where((notice) => !ids.contains(notice.id)).toList();
    read.removeAll(ids);
    saved.removeAll(ids);
    _bookingIds.removeWhere((id, _) => ids.contains(id));
    _incidentReportIds.removeWhere((id, _) => ids.contains(id));
    _proposalIds.removeWhere((id, _) => ids.contains(id));
    _publish();
  }

  Future<void> _update(int id, String field, bool value, Set<int> flags) async {
    await _client
        .from('app_notifications')
        .update({field: value})
        .eq('id', id)
        .select('id')
        .single()
        .timeout(const Duration(seconds: 10));
    if (isClosed) return;
    _revision++;
    _lastRows = null;
    if (value) {
      flags.add(id);
    } else {
      flags.remove(id);
    }
    _publish();
  }

  @override
  Future<void> close() {
    _realtime?.dispose();
    return super.close();
  }
}
