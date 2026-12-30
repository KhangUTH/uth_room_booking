import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/auth/widgets/password_field.dart';
import 'package:uth_room_booking/features/auth/widgets/login_password_options.dart';
import 'package:uth_room_booking/shared/widgets/animated_status_label.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class AcademicLoginForm extends StatelessWidget {
  const AcademicLoginForm({
    super.key,
    required this.formKey,
    required this.idController,
    required this.passwordController,
    required this.isStudent,
    required this.onLogin,
    required this.keepSignedIn,
    required this.onKeepSignedInChanged,
    this.submitting = false,
    this.credentialsError,
    this.onCredentialsChanged,
    this.onForgotPassword,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController idController;
  final TextEditingController passwordController;
  final bool isStudent;
  final VoidCallback? onLogin;
  final bool keepSignedIn;
  final ValueChanged<bool> onKeepSignedInChanged;
  final bool submitting;
  final String? credentialsError;
  final VoidCallback? onCredentialsChanged;
  final VoidCallback? onForgotPassword;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Đăng nhập dành cho',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            isStudent ? 'Sinh viên' : 'Giảng viên',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isStudent
                ? 'Tài khoản học tập và quản lý học vụ'
                : 'Tài khoản giảng dạy và quản lý lớp học',
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 18),
          _label(isStudent ? 'Mã sinh viên / Email' : 'Mã giảng viên / Email'),
          TextFormField(
            controller: idController,
            onChanged: (_) => onCredentialsChanged?.call(),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: isStudent
                  ? 'Nhập mã sinh viên / Email'
                  : 'Nhập mã giảng viên / Email',
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? (isStudent
                      ? 'Vui lòng nhập mã sinh viên'
                      : 'Vui lòng nhập mã giảng viên')
                : null,
          ),
          const SizedBox(height: 14),
          _label('Mật khẩu'),
          PasswordField(
            key: ValueKey(isStudent),
            controller: passwordController,
            onChanged: onCredentialsChanged,
            onSubmitted: onLogin,
          ),
          if (credentialsError case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          LoginPasswordOptions(
            onForgotPassword: onForgotPassword,
            keepSignedIn: keepSignedIn,
            onKeepSignedInChanged: submitting ? null : onKeepSignedInChanged,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: onLogin,
              style: ElevatedButton.styleFrom(
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: submitting
                  ? const AnimatedStatusLabel('Đang đăng nhập')
                  : const Text('Đăng nhập'),
            ),
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              'Đăng nhập bằng tài khoản do trường cấp',
              style: TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.textDark,
      ),
    ),
  );
}
