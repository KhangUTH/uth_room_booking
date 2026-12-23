import 'package:flutter/material.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get light => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 0,
      backgroundColor: AppColors.feedbackBackground,
      contentTextStyle: const TextStyle(color: AppColors.primary),
      actionTextColor: AppColors.primary,
      closeIconColor: AppColors.primary,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ).copyWith(backgroundBuilder: primaryButtonBackground),
    ),
    filledButtonTheme: const FilledButtonThemeData(
      style: ButtonStyle(backgroundBuilder: primaryButtonBackground),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.primary),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.primary : null,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.field,
      hintStyle: const TextStyle(fontSize: 13, color: AppColors.hint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
      ),
    ),
  );

  static Widget primaryButtonBackground(
    BuildContext context,
    Set<WidgetState> states,
    Widget? child,
  ) {
    if (states.contains(WidgetState.disabled)) return child!;
    return Builder(
      builder: (context) {
        final shape =
            context.findAncestorWidgetOfExactType<Material>()?.shape ??
            const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(14)),
            );
        return Ink(
          decoration: ShapeDecoration(
            gradient: AppColors.primaryGradient,
            shape: shape is OutlinedBorder
                ? shape.copyWith(side: BorderSide.none)
                : shape,
          ),
          child: child,
        );
      },
    );
  }
}
