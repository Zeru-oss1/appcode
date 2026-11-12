import 'package:flutter/material.dart';
import 'messages/message_card.dart' show formatAmountEtb;

class RecentMessageTile extends StatelessWidget {
  final String bank;
  final String customerName;
  final double amount;
  final String forwardedToEmployee;
  final String time;
  final bool isForwarded;
  final bool isAmharic;

  const RecentMessageTile({
    super.key,
    required this.bank,
    required this.customerName,
    required this.amount,
    required this.forwardedToEmployee,
    required this.time,
    required this.isForwarded,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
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
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xFF0052CC).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.arrow_downward_rounded,
              color: Color(0xFF0052CC),
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        customerName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '+${formatAmountEtb(amount)} ${isAmharic ? 'ብር' : 'ETB'}',
                      style: const TextStyle(
                        color: Color(0xFF16A34A),
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      '$bank • $time',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (isForwarded
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFF59E0B))
                                .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isForwarded
                            ? (isAmharic ? 'ተላልፏል' : 'Forwarded')
                            : (isAmharic ? 'በመጠባበቅ' : 'Waiting'),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: isForwarded
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFF59E0B),
                        ),
                      ),
                    ),
                  ],
                ),
                if (isForwarded) ...[
                  const SizedBox(height: 2),
                  Text(
                    isAmharic
                        ? 'ለ$forwardedToEmployee ተልኳል'
                        : 'To $forwardedToEmployee',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
