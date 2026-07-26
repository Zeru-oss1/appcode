import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ============================================================
  // BRAND COLORS
  // ============================================================

  /// Primary brand color.
  /// Use for:
  /// - Primary buttons
  /// - Selected icons
  /// - Selected BottomNavigation items
  /// - Active tabs
  /// - Focused text fields
  /// - Links
  /// - Switches and checkboxes when selected
  /// - Progress indicators
  /// all Icons (phone, person, lock, etc.) must always use AppColors.blue.
  ///  Promotional banners
  ///   - Special AppBars
  ///    premium
  /// When a TextField is focused:
  /// - Cursor color = AppColors.blue
  /// - Keyboard accent/selection color = AppColors.blue
  /// - Text selection handles = AppColors.blue
  /// - Focused border = AppColors.blue
  ///
  /// Do not use any other color for these UI elements.
  /// Do NOT replace this color or create another primary blue.
  static const Color blue = Color(0xFF1565C0);

  /// Main background/card color.
  static const Color white = Color(0xFFFFFFFF);

  /// Primary text color.
  static const Color black = Color(0xFF111827);

  // ============================================================
  // NEUTRAL COLORS
  // ============================================================

  /// App background.
  static const Color greyBackground = Color(0xFFF5F6F8);

  /// Borders and dividers.
  static const Color greyLight = Color(0xFFE5E7EB);

  /// Secondary text, hints and disabled icons.
  static const Color greyMedium = Color(0xFF9CA3AF);

  /// Phone numbers, timestamps and less important text some one add(write)
  static const Color greyDark = Color(0xFF6B7280);

  // ============================================================
  // STATUS COLORS
  // ============================================================

  /// Success messages and completed status.
  static const Color success = Color(0xFF16A34A);

  /// Error messages and destructive actions.
  static const Color error = Color(0xFFDC2626);

  /// Pending or waiting status.
  static const Color pending = Color(0xFFD97706);
}
