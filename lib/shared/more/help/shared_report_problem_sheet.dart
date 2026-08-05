import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

/// ችግር ካለ ያሳውቁን / Report a Problem
/// ─────────────────────────────────────────────
/// Owner እና Employee ዋና ገጽ ላይ ያለው FAB ሲነካ
/// ሁለቱም ይህን shared sheet ይጠቀማሉ።

void showReportProblemSheet(BuildContext context, {required bool isAmharic}) {
  final controller = TextEditingController();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ReportSheet(
      isAmharic: isAmharic,
      controller: controller,
      rootContext: context,
    ),
  );
}

class _ReportSheet extends StatelessWidget {
  final bool isAmharic;
  final TextEditingController controller;
  final BuildContext rootContext;

  const _ReportSheet({
    required this.isAmharic,
    required this.controller,
    required this.rootContext,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.greyLight,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Title row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.blue.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.flag_outlined,
                  color: AppColors.blue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAmharic ? 'ችግር ካለ ያሳውቁን' : 'Report a Problem',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Description label
          Text(
            isAmharic ? 'ችግሩን ይግለጹ' : 'Describe the Problem',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.greyDark,
            ),
          ),
          const SizedBox(height: 8),

          // Text field
          TextField(
            controller: controller,
            maxLines: 5,
            decoration: InputDecoration(
              hintText: isAmharic
                  ? 'ምን ችግር አጋጠምዎ? ዝርዝሩን ይፃፉ...'
                  : 'What happened? Describe in detail...',
              hintStyle: const TextStyle(
                color: AppColors.greyMedium,
                fontSize: 13,
              ),
              filled: true,
              fillColor: AppColors.greyBackground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.blue, width: 1.5),
              ),
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
          const SizedBox(height: 20),

          // Send button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              icon: const Icon(Icons.send_outlined, size: 18),
              label: Text(
                isAmharic ? 'ላክ' : 'Send',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () {
                if (controller.text.trim().isEmpty) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(rootContext).showSnackBar(
                  SnackBar(
                    content: Text(
                      isAmharic
                          ? '✅ ሪፖርቱ ተልኳል። አመሰግናለሁ!'
                          : '✅ Report sent. Thank you!',
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
