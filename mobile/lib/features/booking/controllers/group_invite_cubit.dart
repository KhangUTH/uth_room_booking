import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

String? groupCodeFromQr(String? value) {
  final uri = value == null ? null : Uri.tryParse(value);
  if (uri == null || uri.scheme != 'uthlab' || uri.host != 'join') return null;
  if (uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.path.isNotEmpty ||
      uri.hasFragment ||
      !RegExp(r'^code=[A-Z0-9]{6}(&info=[a-zA-Z0-9_-]{1,1024})?$')
          .hasMatch(uri.query)) {
    return null;
  }
  // Old links may carry sender-provided info. Never use it as booking data.
  return uri.queryParameters['code'];
}

class GroupInviteCubit extends Cubit<String?> {
  GroupInviteCubit(Stream<Uri> links) : super(null) {
    _subscription = links.listen(
      (uri) {
        final invite = groupCodeFromQr(uri.toString());
        if (invite == null) return;
        _expiry?.cancel();
        _expiry = Timer(const Duration(minutes: 15), consume);
        emit(invite);
      },
      onError: (Object _) {
        // The manual code and QR flows remain available.
      },
    );
  }

  late final StreamSubscription<Uri> _subscription;

  Timer? _expiry;

  void consume() {
    _expiry?.cancel();
    emit(null);
  }

  @override
  Future<void> close() async {
    _expiry?.cancel();
    await _subscription.cancel();
    return super.close();
  }
}
