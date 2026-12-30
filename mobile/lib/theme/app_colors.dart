import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const primary = Color(0xFF00767B); // teal chủ đạo
  static const _primaryGradientColors = [Color(0xFF0A7A7D), Color(0xFF1A6680)];
  static const primaryGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: _primaryGradientColors,
  );
  static const appBarGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: _primaryGradientColors,
  );
  static const feedbackBackground = Color(0xFFEAF6F5);
  static const appBar = Color(0xFF046469);
  static const appBarAccent = Color(0x1FFFFFFF);
  static const background = Color(0xFFF1F7F7);
  static const field = Color(0xFFF4F6F6);
  static const border = Color(0xFFE2E8E7);
  static const textDark = Color(0xFF1B2B2A);
  static const textMuted = Color(0xFF6B7B7A);
  static const hint = Color(0xFF9AA8A7);
  static const chatPrimary = Color(0xFF00706F);
  static const chatBackground = Color(0xFFF4F9F8);
  static const chatBorder = Color(0xFFDDEBE8);
  static const chatTint = Color(0xFFD6EDEA);
}
