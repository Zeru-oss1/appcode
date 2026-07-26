import 'package:flutter/material.dart';

// ***** ይህ ትንሽ Widget የአንድ ክፍያ (transaction) መረጃ በካርድ መልክ ያሳያል *****
// በ "Today's Payments" እና "All Transactions" ገፆች ላይ ሁለቱም ጋር ስለሚያገለግል
// ለብቻው ፋይል ውስጥ አድርገነዋል

class TransactionTile extends StatelessWidget {
  final String customerName;
  final double amount;
  final String time;
  final bool isAmharic;

  const TransactionTile({
    super.key,
    required this.customerName,
    required this.amount,
    required this.time,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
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
          CircleAvatar(
            radius: 22,
            backgroundColor: const Color(0xFF0052CC).withValues(alpha: 0.1),
            child: const Icon(
              Icons.arrow_downward_rounded,
              color: Color(0xFF0052CC),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customerName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  time,
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            '+${amount.toStringAsFixed(0)} ${isAmharic ? 'ብር' : 'ETB'}',
            style: const TextStyle(
              color: Colors.green,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}
