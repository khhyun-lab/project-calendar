import 'package:flutter/material.dart';

/// iOS light-mode system colors. Keep new UI on these instead of ad-hoc hex values.
abstract final class AppColors {
  static const accent = Color(0xFF007AFF);
  static const destructive = Color(0xFFFF3B30);
  static const label = Color(0xFF1C1C1E);
  static const secondaryLabel = Color(0xFF6C6C70);
  static const tertiaryLabel = Color(0xFFA1A1A6);
  static const separator = Color(0xFFE5E5EA);
  static const fill = Color(0xFFEFEFF4);
  static const groupedBackground = Color(0xFFF2F2F7);
  static const surface = Colors.white;
}

/// Three radii only: controls, grouped rows, sheets.
abstract final class AppRadius {
  static const small = 8.0;
  static const card = 12.0;
  static const sheet = 16.0;
}
