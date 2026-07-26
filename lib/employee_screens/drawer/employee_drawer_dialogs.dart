import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';

void showShopOwnerInfoDialog(
  BuildContext context, {
  required String shopName,
  required String ownerName,
  required String ownerPhone,
}) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text(
        'የንግድ መረጃ',
        style: TextStyle(
          color: AppColors.black,
          fontWeight: FontWeight.bold,
          fontSize: 17,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoRow(label: 'የንግድ ስም፦', value: shopName),
          const SizedBox(height: 10),
          _InfoRow(label: 'ባለቤት፦', value: ownerName),
          const SizedBox(height: 10),
          _InfoRow(label: 'ስልክ፦', value: ownerPhone),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'ዝጋ',
            style: TextStyle(
              color: AppColors.blue,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.black,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.greyDark,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}
