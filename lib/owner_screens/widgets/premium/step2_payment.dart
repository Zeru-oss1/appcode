import 'dart:io';
import 'package:flutter/material.dart';
import 'premium_models.dart';
import 'bank_account_tile.dart';
import 'screenshot_upload_box.dart';

/// STEP 2: Payment
class Step2Payment extends StatelessWidget {
  final bool isAmharic;
  final List<BankAccount> accounts;
  final File? screenshot;
  final ValueChanged<File?> onScreenshotChanged;

  const Step2Payment({
    super.key,
    required this.isAmharic,
    required this.accounts,
    required this.screenshot,
    required this.onScreenshotChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAmharic ? 'ክፍያዎን ያጠናቅቁ' : 'Complete Your Payment',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: PremiumColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'ከሚከተሉት አካውንቶች ወደ አንዱ ይላኩ'
                : 'Send payment to one of the accounts below',
            style: const TextStyle(fontSize: 13, color: PremiumColors.textSecondary),
          ),
          const SizedBox(height: 16),
          ...accounts.map((a) => BankAccountTile(account: a, isAmharic: isAmharic)),
          const SizedBox(height: 10),
          Text(
            isAmharic ? 'የክፍያ ማረጋገጫ ስክሪንሾት' : 'Payment Screenshot',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: PremiumColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          ScreenshotUploadBox(
            isAmharic: isAmharic,
            image: screenshot,
            onImageChanged: onScreenshotChanged,
          ),
        ],
      ),
    );
  }
}
