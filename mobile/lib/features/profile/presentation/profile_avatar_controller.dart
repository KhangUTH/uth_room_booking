import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/profile/data/profile_avatar_storage.dart';

typedef ProfileAvatarState = ({ImageProvider? image, bool saving});

class ProfileAvatarController extends Cubit<ProfileAvatarState> {
  ProfileAvatarController(this.storage) : super((image: null, saving: false)) {
    load();
  }

  final ProfileAvatarStorage? storage;

  Future<void> load() async {
    final bytes = await storage?.load();
    if (isClosed || bytes == null || state.image != null) return;
    emit((image: MemoryImage(bytes), saving: state.saving));
  }

  Future<void> change(BuildContext context) async {
    final source = storage;
    if (source == null || state.saving) return;
    emit((image: state.image, saving: true));
    ImageProvider? selectedImage;
    try {
      final bytes = await source.pickAndSave();
      if (bytes != null) selectedImage = MemoryImage(bytes);
    } catch (_) {
      if (!isClosed && context.mounted) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Không thể lưu ảnh đại diện. Vui lòng thử lại.'),
            ),
          );
      }
    } finally {
      if (!isClosed) {
        emit((image: selectedImage ?? state.image, saving: false));
      }
    }
  }
}
