import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/notifications/data/notice_store.dart';
import 'package:uth_room_booking/features/profile/data/profile_contact_store.dart';

typedef _Contact = ({String email, String phone, bool loaded, bool loading});
typedef _Push = ({bool enabled, bool saving, bool pending});
typedef ProfileState = ({_Contact contact, _Push push});

class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({required this.contactStore, required this.noticeStore})
    : super((
        contact: (email: '', phone: '', loaded: false, loading: false),
        push: (enabled: false, saving: true, pending: false),
      )) {
    final store = noticeStore;
    if (store != null) {
      _syncPush(store.state);
      _pushSubscription = store.stream.listen(_syncPush);
    }
  }

  final ProfileContactStore? contactStore;
  final NoticeStore? noticeStore;
  StreamSubscription<NoticeInboxState>? _pushSubscription;

  void _syncPush(NoticeInboxState snapshot) {
    if (!isClosed) {
      emit((
        contact: state.contact,
        push: (
          enabled: snapshot.pushEnabled,
          saving: snapshot.pushSaving,
          pending: snapshot.pushPending,
        ),
      ));
    }
  }

  Future<void> loadPushPreference() async {
    final store = noticeStore;
    if (store == null) return;
    await store.syncPushPreference();
    _syncPush(store.state);
  }

  Future<String?> setPushPreference(bool enabled) async {
    final store = noticeStore;
    if (store == null || state.push.saving || enabled == state.push.enabled) {
      return null;
    }
    try {
      final applied = await store.setPushEnabled(enabled);
      if (!applied && store.state.pushPending) {
        return 'Đang chờ đăng ký thông báo. Ứng dụng sẽ tự thử lại.';
      }
      return applied ? null : 'Hãy cấp quyền thông báo trong cài đặt thiết bị.';
    } catch (_) {
      return 'Chưa đồng bộ được tùy chọn thông báo. Vui lòng thử lại.';
    } finally {
      _syncPush(store.state);
    }
  }

  @override
  Future<void> close() async {
    await _pushSubscription?.cancel();
    return super.close();
  }

  void _contact(_Contact contact) {
    if (!isClosed) emit((contact: contact, push: state.push));
  }

  Future<bool> loadPhone() async {
    final store = contactStore;
    if (store == null) return true;
    final previous = state.contact;
    _contact((
      email: previous.email,
      phone: previous.phone,
      loaded: previous.loaded,
      loading: true,
    ));
    try {
      final phone = await store.loadPhone();
      if (isClosed) return false;
      _contact((
        email: state.contact.email,
        phone: phone,
        loaded: true,
        loading: false,
      ));
      return true;
    } catch (_) {
      _contact(previous);
      return false;
    }
  }

  void updateContact(String email, String phone) => _contact((
    email: email,
    phone: phone,
    loaded: state.contact.loaded,
    loading: false,
  ));
}
