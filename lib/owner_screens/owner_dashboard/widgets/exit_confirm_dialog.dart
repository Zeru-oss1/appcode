import 'package:flutter/material.dart';

/// ተጠቃሚው ወደኋላ ሲሄድ "መውጣት ይፈልጋሉ?" ብሎ የሚያረጋግጥ dialog።
Future<bool> showExitConfirmDialog({
  required BuildContext context,
  required String title,
  required String yesLabel,
  required String noLabel,
}) async {
  return (await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(noLabel, style: const TextStyle(color: Colors.grey, fontSize: 16)),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                yesLabel,
                style: const TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
      )) ??
      false;
}
