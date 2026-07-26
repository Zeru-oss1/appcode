import 'package:flutter/material.dart';

class RecentMessagesSection extends StatelessWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> messages;
  final VoidCallback? onViewAll;

  const RecentMessagesSection({
    super.key,
    required this.isAmharic,
    required this.messages,
    this.onViewAll,
  });

  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);
  static const Color warningColor = Color(0xFFF59E0B);

  Widget _messageTile(Map<String, dynamic> m) {
    bool isForwarded = m['status'] == 'forwarded';
    Color statusColor = isForwarded ? successColor : warningColor;

    return GestureDetector(
      onTap: onViewAll,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mail_outline_rounded,
                color: primaryColor,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m['customerName'],
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        m['bank'],
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('•', style: TextStyle(color: Colors.grey.shade400)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isAmharic
                              ? 'ለ: ${m['employeeName']}'
                              : 'To: ${m['employeeName']}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${(m['amount'] as double).toStringAsFixed(0)} ${isAmharic ? 'ብር' : 'ETB'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  m['time'],
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
                ),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isForwarded
                        ? (isAmharic ? 'ተላልፏል' : 'Forwarded')
                        : (isAmharic ? 'በመጠባበቅ' : 'Waiting'),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30),
      alignment: Alignment.center,
      child: Column(
        children: [
          Icon(
            Icons.mark_email_read_outlined,
            size: 34,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'ዛሬ ምንም የክፍያ መልዕክት አልደረሰም'
                : 'No payment messages received today',
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '📨 ${isAmharic ? 'የቅርብ ጊዜ የክፍያ መልዕክቶች' : 'Recent Payment Messages'}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            GestureDetector(
              onTap: onViewAll,
              child: Text(
                isAmharic ? 'ሁሉንም ይመልከቱ →' : 'View all →',
                style: const TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (messages.isEmpty) _emptyState() else ...messages.map(_messageTile),
      ],
    );
  }
}
