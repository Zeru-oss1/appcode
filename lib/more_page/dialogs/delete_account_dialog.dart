import 'package:flutter/material.dart';
import '../more_theme.dart';

// ***** Destructive Dialog - "DELETE" ተፅፎ ካልተረጋገጠ Button አይነቃም *****
Future<void> showDeleteAccountDialog(
  BuildContext context, {
  required bool isAmharic,
  required VoidCallback onConfirmed,
}) {
  final controller = TextEditingController();

  return showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final isMatch = controller.text.trim() == 'DELETE';
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(Icons.warning_rounded, color: MoreTheme.danger),
              const SizedBox(width: 8),
              Text(
                isAmharic ? 'አካውንት ማጥፋት' : 'Delete Account',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: MoreTheme.danger,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAmharic
                    ? 'ይህ እርምጃ ሊቀለበስ አይችልም። የንግድዎ መረጃ፣ ሰራተኞችዎ እና የክፍያ ታሪክዎ ሙሉ በሙሉ ይጠፋሉ።'
                    : 'This action cannot be undone. Your business data, employees, and payment history will be permanently deleted.',
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: MoreTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isAmharic ? '"DELETE" ብለው ይፃፉ' : 'Type "DELETE" to confirm',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'DELETE',
                  filled: true,
                  fillColor: const Color(0xFFF8F9FA),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                isAmharic ? 'ይቅር' : 'Cancel',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
            ElevatedButton(
              onPressed: isMatch
                  ? () {
                      Navigator.pop(context);
                      onConfirmed();
                    }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: MoreTheme.danger,
                disabledBackgroundColor: MoreTheme.danger.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(MoreTheme.buttonRadius),
                ),
              ),
              child: Text(
                isAmharic ? 'አረጋግጥ ማጥፋት' : 'Confirm Delete',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
