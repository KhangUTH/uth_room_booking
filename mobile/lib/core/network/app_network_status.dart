import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppNetworkStatus {
  static const _methods = MethodChannel('uth_room_booking/network_status');
  static final _androidChanges = const EventChannel(
    'uth_room_booking/network_status/changes',
  ).receiveBroadcastStream().cast<bool>();

  final _connectivity = Connectivity();
  bool _useValidatedAndroid =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool?> isOnline() async {
    try {
      if (_useValidatedAndroid) {
        try {
          final online = await _methods.invokeMethod<bool>('isOnline');
          if (online != null) return online;
        } on MissingPluginException {
          // Older Android hosts can use the platform plugin.
        }
        _useValidatedAndroid = false;
      }
      return _hasConnection(await _connectivity.checkConnectivity());
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Stream<bool> get changes => _useValidatedAndroid
      ? _androidChanges
      : _connectivity.onConnectivityChanged.map(_hasConnection);

  bool _hasConnection(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);
}
