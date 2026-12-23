import 'package:flutter/material.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

abstract final class ChatSurface {
  static const background = Color(0xFFF2F8F7);
  static const ink = Color(0xFF10292A);
  static const action = Color(0xFF005B5D);
  static const aiBorder = Color(0xFFC7E0E5);
  static const primary = AppColors.primaryGradient;
  static const ai = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFFFEFEFE), Color(0xFFFEFEFE), Color(0xFFEEF7FB)],
    stops: [0, .35, 1],
  );
}
