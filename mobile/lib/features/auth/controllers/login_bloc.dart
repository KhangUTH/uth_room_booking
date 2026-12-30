import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/router/app_route.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';

typedef LoginState = ({
  UserRole role,
  bool submitting,
  String? error,
  HomeRouteArgs? profile,
});

sealed class LoginEvent {
  const LoginEvent();
}

final class LoginRoleChanged extends LoginEvent {
  const LoginRoleChanged(this.role);
  final UserRole role;
}

final class LoginCredentialsEdited extends LoginEvent {
  const LoginCredentialsEdited();
}

final class LoginSubmitted extends LoginEvent {
  const LoginSubmitted(this.id, this.password, this.keepSignedIn);
  final String id;
  final String password;
  final bool keepSignedIn;
}

class LoginBloc extends Bloc<LoginEvent, LoginState> {
  LoginBloc(this._authenticate, {UserRole initialRole = UserRole.student})
    : super((
        role: initialRole,
        submitting: false,
        error: null,
        profile: null,
      )) {
    on<LoginEvent>(_onEvent);
  }

  final Future<HomeRouteArgs> Function(String, String, UserRole, bool)
  _authenticate;

  Future<void> _onEvent(LoginEvent event, Emitter<LoginState> emit) async {
    if (state.submitting || state.profile != null) return;
    switch (event) {
      case LoginRoleChanged(:final role):
        emit((role: role, submitting: false, error: null, profile: null));
      case LoginCredentialsEdited():
        emit((role: state.role, submitting: false, error: null, profile: null));
      case LoginSubmitted(:final id, :final password, :final keepSignedIn):
        final role = state.role;
        emit((role: role, submitting: true, error: null, profile: null));
        HomeRouteArgs? profile;
        String? error;
        try {
          profile = await _authenticate(id, password, role, keepSignedIn);
        } on AuthException catch (failure) {
          error = failure.code == 'invalid_credentials'
              ? 'Thông tin đăng nhập hoặc mật khẩu không đúng.'
              : failure.message;
        } catch (_) {
          error = 'Không thể đăng nhập. Vui lòng thử lại.';
        }
        if (!emit.isDone) {
          emit((role: role, submitting: false, error: error, profile: profile));
        }
    }
  }
}
