import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'premium_models.dart';

/// አንድ የክፍያ አካውንት ካርድ (Logo + Account Number + Copy Button)
class BankAccountTile extends StatelessWidget {
  final BankAccount account;
  final bool isAmharic;

  const BankAccountTile({
    super.key,
    required this.account,
    required this.isAmharic,
  });

  void _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: account.accountNumber));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isAmharic ? 'ተቀድቷል' : 'Copied'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
        backgroundColor: PremiumColors.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PremiumColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PremiumColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: account.brandColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                account.initials,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: account.brandColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.bankName,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: PremiumColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  account.accountNumber,
                  style: const TextStyle(
                    fontSize: 13,
                    color: PremiumColors.textSecondary,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy_rounded, size: 19, color: PremiumColors.primary),
            style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
          ),
        ],
      ),
    );
  }
}
