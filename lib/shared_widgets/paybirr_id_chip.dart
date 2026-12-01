import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core/app_colors.dart';

/// Compact copyable chip showing a short PayBirr ID (`PB-...` or `PBS-...`).
class PaybirrIdChip extends StatelessWidget {
  final String label;
  final String id;
  final String copiedMessage;

  const PaybirrIdChip({
    super.key,
    required this.label,
    required this.id,
    required this.copiedMessage,
  });

  Future<void> _copy(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: id));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('$copiedMessage: $id'),
            duration: const Duration(seconds: 2),
          ),
        );
    } catch (e) {
      debugPrint('[PaybirrIdChip] copy failed: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.blue.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _copy(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$label: ',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.greyDark,
                ),
              ),
              Text(
                id,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.blue,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.copy_rounded,
                size: 12,
                color: AppColors.blue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
