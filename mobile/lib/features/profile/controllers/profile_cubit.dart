import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../notifications/data/notice_store.dart';
import '../data/profile_contact_store.dart';

typedef _Contact = ({String email, String phone, bool loaded, bool loading});
typedef _Push = ({bool enabled, bool saving});
typedef ProfileState = ({_Contact contact, _Push push});

class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({
    required this.contactStore,
    required this.noticeStore,
    required this.preferenceKey,
  }) : super((
         contact: (email: '', phone: '', loaded: false, loading: false),
         push: (enabled: false, saving: true),
       ));

  final ProfileContactStore? contactStore;
  final NoticeStore? noticeStore;
  final String preferenceKey;

  void _push(bool enabled, {required bool saving}) {
    if (!isClosed) {
      emit((contact: state.contact, push: (enabled: enabled, saving: saving)));
    }
  }

  Future<void> loadPushPreference() async {
    if (noticeStore == null) return;
    var enabled = false;
    try {
      enabled = await SharedPreferencesAsync().getBool(preferenceKey) ?? false;
    } catch (_) {
      // Keep the default when the stored preference is unreadable.
    }
    _push(enabled, saving: false);
  }

  Future<String?> setPushPreference(bool enabled) async {
    final store = noticeStore;
    final previous = state.push.enabled;
    if (store == null || state.push.saving || enabled == previous) return null;
    _push(enabled, saving: true);
    var applied = false;
    try {
      applied = await store.setPushEnabled(enabled);
      if (!applied) return 'Hãy cấp quyền thông báo trong cài đặt thiết bị.';
      await SharedPreferencesAsync().setBool(preferenceKey, enabled);
      return null;
    } catch (_) {
      return 'Không lưu được tùy chọn thông báo.';
    } finally {
      _push(applied ? enabled : previous, saving: false);
    }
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
