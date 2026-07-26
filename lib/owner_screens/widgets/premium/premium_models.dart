import 'package:flutter/material.dart';

/// Design tokens ለ Premium feature ብቻ (Stripe / Revolut / Wise ስታይል Fintech SaaS)
/// Primary ቀለም ሆን ተብሎ ከመላው አፕ ጋር ተመሳሳይ #0052CC ሆኖ ቀርቷል (consistency ለመጠበቅ)።
class PremiumColors {
  PremiumColors._();

  static const Color primary = Color(0xFF0052CC);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFDC2626);

  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF6B7280);

  static const Color background = Color(0xFFF8F9FA);
  static const Color card = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE5E7EB);

  // ተመርጦ (selected) ላለ plan card ለስላሳ ሰማያዊ background
  static const Color primarySoft = Color(0xFFEAF1FE);
}

class PremiumPlan {
  final String id;
  final String name;
  final String priceLabel;
  final String periodLabel;
  final bool isRecommended;
  final String? savingsLabel;

  const PremiumPlan({
    required this.id,
    required this.name,
    required this.priceLabel,
    required this.periodLabel,
    this.isRecommended = false,
    this.savingsLabel,
  });
}

class BankAccount {
  final String bankName;
  final String accountNumber;
  final String accountHolder;
  final Color brandColor;
  final String initials;

  const BankAccount({
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
    required this.brandColor,
    required this.initials,
  });
}

/// Dummy plans - Firebase ገና ስላልተገናኘ mock data ብቻ ነው።
/// ዋጋዎቹን በኋላ ላይ ካስፈለገ በቀላሉ እዚህ ብቻ መቀየር ይቻላል።
List<PremiumPlan> dummyPremiumPlans(bool isAmharic) {
  return [
    PremiumPlan(
      id: 'monthly',
      name: isAmharic ? 'ወርሃዊ' : 'Monthly',
      priceLabel: '299',
      periodLabel: isAmharic ? '/ ወር' : '/ month',
    ),
    PremiumPlan(
      id: 'quarterly',
      name: isAmharic ? '3 ወር' : 'Quarterly',
      priceLabel: '799',
      periodLabel: isAmharic ? '/ 3 ወር' : '/ 3 months',
    ),
    PremiumPlan(
      id: 'yearly',
      name: isAmharic ? 'ዓመታዊ' : 'Yearly',
      priceLabel: '2,499',
      periodLabel: isAmharic ? '/ ዓመት' : '/ year',
      isRecommended: true,
      savingsLabel: isAmharic ? '30% ይቆጥቡ' : 'Save 30%',
    ),
  ];
}

/// Dummy bank accounts - Firebase ገና ስላልተገናኘ mock data ብቻ ነው።
List<BankAccount> dummyBankAccounts() {
  return const [
    BankAccount(
      bankName: 'ቴሌብር (Telebirr)',
      accountNumber: '0912 345 678',
      accountHolder: 'PayBirr PLC',
      brandColor: Color(0xFF8BC53F),
      initials: 'TB',
    ),
    BankAccount(
      bankName: 'CBE',
      accountNumber: '1000 2345 6789',
      accountHolder: 'PayBirr PLC',
      brandColor: Color(0xFF5B2A86),
      initials: 'CBE',
    ),
    BankAccount(
      bankName: 'አዋሽ (Awash)',
      accountNumber: '0130 4455 6677',
      accountHolder: 'PayBirr PLC',
      brandColor: Color(0xFFE65100),
      initials: 'AW',
    ),
    BankAccount(
      bankName: 'ዳሸን (Dashen)',
      accountNumber: '0055 8899 0011',
      accountHolder: 'PayBirr PLC',
      brandColor: Color(0xFF1565C0),
      initials: 'DB',
    ),
  ];
}
