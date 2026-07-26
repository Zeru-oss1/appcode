import 'package:flutter/material.dart';

class BankChip extends StatelessWidget {
  final String name;
  final bool isPremium;
  final bool isEnabled;
  final VoidCallback onTap;

  const BankChip({
    super.key,
    required this.name,
    required this.isPremium,
    required this.isEnabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isEnabled
              ? const Color(0xFF0052CC).withValues(alpha: 0.08)
              : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isEnabled ? const Color(0xFF0052CC) : Colors.grey.shade300,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isEnabled)
              const Icon(Icons.check_circle, size: 14, color: Color(0xFF0052CC))
            else if (isPremium)
              const Icon(Icons.lock, size: 13, color: Color(0xFFED8F03)),
            if (isEnabled || isPremium) const SizedBox(width: 5),
            Text(
              name,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isEnabled
                    ? const Color(0xFF0052CC)
                    : (isPremium
                          ? const Color(0xFFED8F03)
                          : Colors.grey.shade600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
