import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

// ***** የ PIN/Biometric ማረጋገጫ (mock) - Firebase ሲገናኝ በእውነተኛ Auth ይተካል *****
// Demo PIN: 1234
Future<bool> showPinVerifyDialog(
  BuildContext context, {
  required bool isAmharic,
}) async {
  final controller = TextEditingController();
  String? error;

  final result = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isAmharic ? 'እባክዎ ያረጋግጡ' : 'Please Verify',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isAmharic
                  ? 'ይህን ለማድረግ የ PIN ቁጥርዎን ያስገቡ'
                  : 'Enter your PIN to continue',
              style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: InputDecoration(
                hintText: 'PIN (Demo: 1234)',
                counterText: '',
                errorText: error,
                filled: true,
                fillColor: AppColors.greyBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(
                Icons.fingerprint_rounded,
                color: AppColors.blue,
              ),
              label: Text(
                isAmharic ? 'በጣት አሻራ ያረጋግጡ' : 'Use Biometric instead',
                style: const TextStyle(
                  color: AppColors.blue,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              isAmharic ? 'ይቅር' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text == '1234') {
                Navigator.pop(context, true);
              } else {
                setState(
                  () => error = isAmharic ? 'የተሳሳተ PIN' : 'Incorrect PIN',
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              isAmharic ? 'አረጋግጥ' : 'Verify',
              style: const TextStyle(color: AppColors.white),
            ),
          ),
        ],
      ),
    ),
  );

  return result ?? false;
}
