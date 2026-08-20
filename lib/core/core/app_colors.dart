import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ============================================================
  // BRAND COLORS
  // ============================================================

  /// Primary brand color — use for buttons, icons, borders, progress indicators.
  /// Do NOT replace or create another primary blue.
  static const Color blue = Color(0xFF1565C0);

  /// Main background/card color.
  static const Color white = Color(0xFFFFFFFF);

  /// Primary text color.
  static const Color black = Color(0xFF111827);

  // ============================================================
  // NEUTRAL COLORS
  // ============================================================

  /// App background - Soft off-white for eye comfort.
  static const Color greyBackground = Color(0xFFF7F9FC);

  /// Borders and dividers.
  static const Color greyLight = Color(0xFFE5E7EB);

  /// Secondary text, hints and disabled icons.
  static const Color greyMedium = Color(0xFF9CA3AF);

  /// Timestamps and less important text.
  static const Color greyDark = Color(0xFF6B7280);

  // ============================================================
  // STATUS COLORS
  // ============================================================

  /// Success messages and completed status.
  static const Color success = Color(0xFF059669); // Green

  /// Error messages and destructive actions.
  static const Color error = Color(0xFFDC2626);

  /// Pending or waiting status.
  static const Color pending = Color(0xFFD97706);

  /// Premium badge color - Balanced vibrant gold for premium features.
  /// Used across: home tiles, badges, buttons, upgrade prompts.
  static const Color premium = Color(0xFFF59E0B); // Balanced vibrant gold

  /// Premium light background - soft gold tint.
  static const Color premiumLight = Color(0xFFFEF3C7); // Soft gold tint
}
