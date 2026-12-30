import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Coalesces invalidations and polls only while the private channel is down.
class ForegroundRealtimeRefresh with WidgetsBindingObserver {
  ForegroundRealtimeRefresh(
    this._client,
    this._topic, {
    required this._refresh,
    required this._fallbackInterval,
    this.event = 'changed',
    this._pollWhen,
  });

  final SupabaseClient _client;
  final String _topic;
  final String event;
  final Future<void> Function() _refresh;
  final Duration _fallbackInterval;
  final bool Function()? _pollWhen;
  RealtimeChannel? _channel;
  Timer? _fallback;
  Timer? _debounce;
  bool _connected = false;
  bool _disposed = false;
  bool _refreshing = false;
  bool _pending = false;

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool get _canRefresh => !_disposed && _foreground;

  void start() {
    WidgetsBinding.instance.addObserver(this);
    if (_client.auth.currentSession != null) {
      _channel = _client
          .channel(_topic, opts: const RealtimeChannelConfig(private: true))
          .onBroadcast(event: event, callback: (_) => _invalidate())
          .subscribe((status, _) {
            if (_disposed) return;
            _connected = status == RealtimeSubscribeStatus.subscribed;
            _updateFallback();
            if (_connected) _invalidate();
          });
    }
    _updateFallback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _fallback?.cancel();
    _fallback = null;
    if (state == AppLifecycleState.resumed) _invalidate();
  }

  void _updateFallback() {
    if (_connected || !_foreground) {
      _fallback?.cancel();
      _fallback = null;
    } else {
      _fallback ??= Timer.periodic(_fallbackInterval, (_) {
        if (_canRefresh && (_pollWhen?.call() ?? true)) unawaited(_flush());
      });
    }
  }

  void _invalidate() {
    if (!_canRefresh) return;
    _debounce ??= Timer(const Duration(milliseconds: 180), () {
      _debounce = null;
      unawaited(_flush());
    });
  }

  Future<void> _flush() async {
    if (!_canRefresh) return;
    if (_refreshing) {
      _pending = true;
      return;
    }
    _refreshing = true;
    try {
      do {
        _pending = false;
        await _refresh();
      } while (_pending && _canRefresh);
    } finally {
      _refreshing = false;
      if (!_disposed) _updateFallback();
    }
  }

  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _fallback?.cancel();
    _debounce?.cancel();
    if (_channel case final channel?) unawaited(_client.removeChannel(channel));
  }
}
