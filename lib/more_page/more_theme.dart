import 'package:flutter/material.dart';

// ***** የ "ተጨማሪ" ገፅ የጋራ ዲዛይን ቶከኖች (design tokens) *****
// UI Rule: Gradient የለም፣ Heavy Shadow የለም - Soft Elevation ብቻ
class MoreTheme {
  MoreTheme._();

  static const Color primary = Color(0xFF0052CC);
  static const Color premiumGold = Color(0xFFD4A017);
  static const Color pageBg = Color(0xFFF8F9FA);
  static const Color cardBg = Colors.white;
  static const Color danger = Color(0xFFDC2626);
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color divider = Color(0xFFE5E7EB);

  static const double cardRadius = 18;
  static const double buttonRadius = 16;
  static const double sectionSpacing = 24;
  static const double cardPadding = 16;

  static List<BoxShadow> softShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ];

  static BoxDecoration cardDecoration = BoxDecoration(
    color: cardBg,
    borderRadius: BorderRadius.circular(cardRadius),
    boxShadow: softShadow,
    border: Border.all(color: divider, width: 1),
  );
}
