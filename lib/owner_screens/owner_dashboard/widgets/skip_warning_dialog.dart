import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// "ለጊዜው ዝለል" ሲጫኑ ሰራተኛ ካልጨመሩ የሚታይ ማስጠንቀቂያ dialog።
Future<bool> showSkipWarningDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String backLabel,
  required String continueLabel,
}) async {
  return (await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      content: Text(
        message,
        style: const TextStyle(fontSize: 13.5, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(
            backLabel,
            style: const TextStyle(color: AppColors.greyDark),
          ),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.blue,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(
            continueLabel,
            style: const TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  )) ??
      false;
}
