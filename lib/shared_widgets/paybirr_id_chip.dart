import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core/app_colors.dart';

/// Shared owner/employee ID badges row (eliminates duplicated markup/labels).
class PaybirrIdBadges extends StatelessWidget {
  final String userPaybirrId;
  final String shopPaybirrId;
  final bool isAmharic;

  const PaybirrIdBadges({
    super.key,
    required this.userPaybirrId,
    required this.shopPaybirrId,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    if (userPaybirrId.isEmpty && shopPaybirrId.isEmpty) {
      return const SizedBox.shrink();
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (userPaybirrId.isNotEmpty)
          PaybirrIdChip(
            label: isAmharic ? 'መለያ' : 'ID',
            id: userPaybirrId,
            copiedMessage: isAmharic ? 'የተጠቃሚ ID ተቀድቷል' : 'User ID copied',
          ),
        if (shopPaybirrId.isNotEmpty)
          PaybirrIdChip(
            label: isAmharic ? 'ሱቅ' : 'Shop',
            id: shopPaybirrId,
            copiedMessage: isAmharic ? 'የሱቅ ID ተቀድቷል' : 'Shop ID copied',
          ),
      ],
    );
  }
}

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
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              Text(
                '$label:',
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
