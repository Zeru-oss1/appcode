import 'package:flutter/material.dart';

class MessagesStatsStrip extends StatelessWidget {
  final bool isAmharic;
  final double totalIncome;
  final int forwardedCount;
  final int pendingCount;
  final bool isAmountHidden;
  final VoidCallback onToggleHidden;

  const MessagesStatsStrip({
    super.key,
    required this.isAmharic,
    required this.totalIncome,
    required this.forwardedCount,
    required this.pendingCount,
    required this.isAmountHidden,
    required this.onToggleHidden,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAmharic ? 'የዛሬ ጠቅላላ ገቢ' : "Today's Total",
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isAmountHidden
                            ? '••••••'
                            : '${totalIncome.toStringAsFixed(0)} ${isAmharic ? 'ብር' : 'ETB'}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onToggleHidden,
                  icon: Icon(
                    isAmountHidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                    color: const Color(0xFF9CA3AF),
                  ),
                  constraints: const BoxConstraints(),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          Container(width: 1, height: 32, color: const Color(0xFFE5E7EB)),
          Expanded(
            child: _statItem(
              label: isAmharic ? 'የተላለፉ' : 'Forwarded',
              value: '$forwardedCount',
              color: const Color(0xFF2E7D32),
            ),
          ),
          Container(width: 1, height: 32, color: const Color(0xFFE5E7EB)),
          Expanded(
            child: _statItem(
              label: isAmharic ? 'በመጠባበቅ ላይ' : 'Pending',
              value: '$pendingCount',
              color: const Color(0xFFF9A825),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statItem({
    required String label,
    required String value,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
