import 'package:flutter/material.dart';
import '../bank_permission_tile.dart';

class BankChipsSection extends StatelessWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> banks;
  final bool showAll;
  final VoidCallback onToggleShowAll;
  final void Function(int index, bool value) onBankToggle;

  const BankChipsSection({
    super.key,
    required this.isAmharic,
    required this.banks,
    required this.showAll,
    required this.onToggleShowAll,
    required this.onBankToggle,
  });

  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);
  static const Color goldColor = Color(0xFFCA8A04);

  Widget _chip(Map<String, dynamic> bank) {
    bool enabled = bank['enabled'] == true;
    bool isFree = bank['isFree'] == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: enabled ? successColor.withValues(alpha: 0.08) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: enabled ? successColor.withValues(alpha: 0.4) : Colors.grey.shade300,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            bank['name'],
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: enabled ? successColor : Colors.grey.shade600,
            ),
          ),
          if (!isFree) ...[
            const SizedBox(width: 5),
            Icon(Icons.lock, size: 12, color: goldColor),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🏦 ${isAmharic ? 'የተገናኙ ባንኮች' : 'Connected Banks'}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'የእነዚህ ባንኮች የክፍያ መልዕክት ለሰራተኛው ይተላለፋል'
                : "These banks' payment messages will be forwarded to your employee",
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: onToggleShowAll,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: banks.map(_chip).toList(),
            ),
          ),
          if (showAll) ...[
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 4),
            ...List.generate(banks.length, (i) {
              final bank = banks[i];
              return BankPermissionTile(
                bankName: bank['name'],
                isFree: bank['isFree'],
                isEnabled: bank['enabled'],
                isAmharic: isAmharic,
                onChanged: (value) => onBankToggle(i, value),
              );
            }),
          ],
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              onPressed: onToggleShowAll,
              child: Text(
                showAll
                    ? (isAmharic ? 'ትንሽ አሳይ' : 'Show Less')
                    : (isAmharic ? 'ዝርዝር አሳይ' : 'Show Details'),
                style: const TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
