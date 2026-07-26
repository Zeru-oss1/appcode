import 'package:flutter/material.dart';

// ***** ይህ Widget የአንድ ባንክ ስም + ፍቃድ መስጫ ማብሪያ/ማጥፊያ (Switch) ያሳያል *****
class BankPermissionTile extends StatelessWidget {
  final String bankName;
  final bool isFree; // ነጻ ባንክ ከሆነ true (ቴሌብር/CBE)
  final bool isEnabled;
  final ValueChanged<bool> onChanged;
  final bool isAmharic;

  const BankPermissionTile({
    super.key,
    required this.bankName,
    required this.isFree,
    required this.isEnabled,
    required this.onChanged,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    bankName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (!isFree) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB75E).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isAmharic ? 'ፕሪሚየም' : 'Premium',
                      style: const TextStyle(
                        color: Color(0xFFED8F03),
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Switch(
            value: isEnabled,
            activeThumbColor: const Color(0xFF0052CC),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
