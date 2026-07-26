import 'package:flutter/material.dart';
import '../utils/app_colors.dart';

/// "ለጊዜው ዝለል" ሲጫኑ ገና ሰራተኛ ካልጨመሩ የሚታይ ማስጠንቀቂያ dialog።
Future<void> showSkipWarningDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String backLabel,
  required String continueLabel,
  required VoidCallback onContinue,
}) {
  return showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      content: Text(message, style: const TextStyle(fontSize: 13.5, height: 1.5)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(backLabel, style: TextStyle(color: Colors.grey.shade600)),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(context);
            onContinue();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(
            continueLabel,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
}
