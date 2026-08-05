import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// ከ2 በላይ ሰራተኛ ሲጨመር የሚታየው Premium dialog።
Future<void> showPremiumDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String laterLabel,
  required String subscribeLabel,
  required VoidCallback onSubscribe,
}) {
  return showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('⭐', style: TextStyle(fontSize: 34)),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
        ],
      ),
      content: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13.5, height: 1.5),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            laterLabel,
            style: const TextStyle(color: AppColors.greyDark),
          ),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(context);
            onSubscribe();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.blue,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(
            subscribeLabel,
            style: const TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}
