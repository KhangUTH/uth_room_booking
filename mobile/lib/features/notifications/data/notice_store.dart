import 'dart:async';

import 'package:uth_room_booking/core/network/paged_rows.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/platform/app_permissions.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/notifications/models/app_notice.dart';

typedef NoticeInboxState = ({
  List<AppNotice> notices,
  Set<int> read,
  Set<int> saved,
  bool loading,
  bool loadFailed,
  bool pushEnabled,
  bool pushSaving,
  bool pushPending,
});

class NoticeStore extends Cubit<NoticeInboxState> {
  NoticeStore(this._client, {this.pushPreferenceKey, this.preferences})
    : _owner = _client.auth.currentUser?.id,
      super((
        notices: const [],
        read: const {},
        saved: const {},
        loading: true,
        loadFailed: false,
        pushEnabled: false,
        pushSaving: false,
        pushPending: false,
      ));

  void _publish() => emit((
    notices: List.unmodifiable(notices),
    read: Set.unmodifiable(read),
    saved: Set.unmodifiable(saved),
    loading: loading,
    loadFailed: loadFailed,
    pushEnabled: _pushEnabled,
    pushSaving: _pushSaving,
    pushPending:
        !_pushSaving &&
        (_pushEnabled ? _pushRegistered != true : _pushRegistered == true),
  ));

  final SupabaseClient _client;
  final String? _owner;
  String? _registeredToken;
  bool _tokenDirty = false;
  bool _signingOut = false;
  bool get _sessionActive =>
      !isClosed && !_signingOut && _owner == _client.auth.currentUser?.id;

  Future<void> tokenChanged() async {
    if (!_sessionActive) return;
    if (_pushSaving) {
      _tokenDirty = true;
      return;
    }
    await syncPushPreference();
  }

  void _finishPushSync() {
    _pushSaving = false;
    if (!isClosed) _publish();
    if (_tokenDirty && _sessionActive) {
      _tokenDirty = false;
      Timer.run(() => unawaited(syncPushPreference()));
    }
  }

  final String? pushPreferenceKey;
  final SharedPreferencesAsync? preferences;
  Future<void>? _restoringPush;
  AppLifecycleListener? _pushLifecycle;
  static const groupExpiryReminderTitle = 'Mã mời nhóm sắp hết hạn';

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
  bool _pushSaving = false;
  bool? _pushRegistered;
  int? _latestNoticeId;
  List<Map<String, dynamic>>? _lastRows;

  void start() {
    if (supportsPush && pushPreferenceKey != null) {
      _pushLifecycle ??= AppLifecycleListener(
        onResume: () => unawaited(tokenChanged()),
      );
      unawaited(syncPushPreference());
    }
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

  Future<void> syncPushPreference() {
    if (!supportsPush || pushPreferenceKey == null || !_sessionActive) {
      return Future.value();
    }
    if (_pushSaving) return _restoringPush ?? Future.value();
    return _restoringPush ??= _restorePush().whenComplete(
      () => _restoringPush = null,
    );
  }

  Future<void> _restorePush() async {
    _pushSaving = true;
    _publish();
    try {
      final storage = preferences ?? SharedPreferencesAsync();
      final key = pushPreferenceKey!;
      final preference = await storage.getBool(key);
      final permissions = await AppPermissions.readStatuses();
      if (isClosed) return;
      final granted = permissions['notifications'] == 'granted';
      _pushEnabled = granted && preference != false;
      _publish();
      if (_pushEnabled) {
        // A granted permission opts in by default unless the user chose Off.
        if (preference == null) await storage.setBool(key, true);
        await _registerPushToken();
      } else if (_pushRegistered != false) {
        await _unregisterPushToken();
      }
    } catch (_) {
      if (_pushEnabled) _pushRegistered = null;
      // The selected preference is reflected locally; retry token registration
      // when the app resumes or the inbox reconnects.
    } finally {
      _finishPushSync();
    }
  }

  Future<bool> _registerPushToken() async {
    if (!_sessionActive) return false;
    final token = await AppPermissions.androidPushToken().timeout(
      const Duration(seconds: 10),
    );
    if (!_sessionActive || !_pushEnabled) return false;
    if (token != null &&
        token.isNotEmpty &&
        token == _registeredToken &&
        _pushRegistered == true) {
      return true;
    }
    _pushRegistered = null;
    if (token == null || token.isEmpty) return false;
    await _client
        .rpc<void>(
          'set_mobile_notification_token',
          params: {'device_token': token},
        )
        .timeout(const Duration(seconds: 10));
    if (!_sessionActive) return false;
    _registeredToken = token;
    _pushRegistered = true;
    return true;
  }

  Future<bool> setPushEnabled(bool enabled) async {
    await _restoringPush;
    if (!supportsPush || !_sessionActive || _pushSaving) return false;
    final previous = _pushEnabled;
    _pushSaving = true;
    _publish();
    var applied = false;
    try {
      if (enabled) {
        final permissions = await AppPermissions.readStatuses();
        if (permissions['notifications'] != 'granted' || isClosed) return false;
      }
      if (pushPreferenceKey case final key?) {
        await (preferences ?? SharedPreferencesAsync()).setBool(key, enabled);
      }
      applied = true;
      _pushEnabled = enabled;
      if (!isClosed) _publish();
      if (enabled) {
        return await _registerPushToken();
      } else {
        await _unregisterPushToken();
      }
      return true;
    } finally {
      _pushEnabled = applied ? enabled : previous;
      _finishPushSync();
    }
  }

  Future<void> _unregisterPushToken() async {
    if (_client.auth.currentSession != null &&
        _client.auth.currentUser?.id == _owner) {
      await _client
          .rpc<void>(
            'set_mobile_notification_token',
            params: {'device_token': null},
          )
          .timeout(const Duration(seconds: 5));
    }
    _registeredToken = null;
    _pushRegistered = false;
  }

  Future<void> unregisterPush() async {
    if (!supportsPush) return;
    _signingOut = true;
    await _restoringPush;
    _pushEnabled = false;
    if (!isClosed) _publish();
    await _unregisterPushToken();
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
    final obsolete = <int>{};
    try {
      final rows = await readPagedRows((cursor, size) {
        var query = _client
            .from('app_notifications')
            .select(
              'id,booking_id,incident_report_id,maintenance_proposal_id,title,message,created_at,is_read,is_saved,bookings(status)',
            );
        if (cursor != null) query = query.lt('id', cursor['id'] as int);
        return query.order('id', ascending: false).limit(size);
      });
      if (isClosed || revision != _revision) return;
      // Strip the nested relation before comparing inbox snapshots.
      for (final row in rows) {
        final booking = row.remove('bookings');
        // A full group moves to pending and may already be approved on refresh.
        if (row['title'] == groupExpiryReminderTitle &&
            booking is Map &&
            booking['status'] is String &&
            booking['status'] != 'collecting_members') {
          obsolete.add(row['id'] as int);
        }
      }
      rows.removeWhere((row) => obsolete.contains(row['id']));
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
            icon: row['title'] == groupExpiryReminderTitle
                ? Icons.timer_outlined
                : Icons.event_note_outlined,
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
          unawaited(_showForegroundNotice(notice));
        }
      }
    } catch (_) {
      if (isClosed || revision != _revision) return;
      loadFailed = true;
    } finally {
      if (!isClosed) {
        loading = false;
        if (changed || wasLoading || loadFailed != hadFailed) _publish();
        if (!loadFailed && _pushRegistered != _pushEnabled && !_pushSaving) {
          unawaited(syncPushPreference());
        }
        if (obsolete.isNotEmpty && !loadFailed) {
          try {
            await _deleteFromInbox(obsolete);
          } catch (_) {
            // The next refresh retries any reminders still on the server.
          }
        }
      }
    }
  }

  Future<void> _showForegroundNotice(AppNotice notice) async {
    if (notice.title == groupExpiryReminderTitle) {
      final id = bookingId(notice.id);
      if (id == null) return;
      try {
        final booking = await BookingStore(
          _client,
          studentGroups: true,
        ).bookingById(id);
        if (booking?.status != BookingStatus.collectingMembers) return;
      } catch (_) {
        // A stale reminder must not be presented as a current deadline.
        return;
      }
    }
    if (isClosed ||
        !_pushEnabled ||
        read.contains(notice.id) ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    await AppPermissions.showForegroundNotification(
      id: notice.id,
      title: notice.title,
      body: notice.message,
    );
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

  Future<void> _deleteFromInbox(Set<int> ids) => _client
      .rpc<void>(
        'delete_my_app_notifications',
        params: {'notice_ids': ids.toList()},
      )
      .timeout(const Duration(seconds: 10));

  Future<void> deleteNotices(Set<int> ids) async {
    if (ids.isEmpty) return;
    await _deleteFromInbox(ids);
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
    _pushLifecycle?.dispose();
    _realtime?.dispose();
    return super.close();
  }
}
