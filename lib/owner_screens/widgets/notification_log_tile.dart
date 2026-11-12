import 'package:flutter/material.dart';
import 'messages/message_card.dart' show formatAmountEtb;

class NotificationLogTile extends StatelessWidget {
  final String customerName;
  final double amount;
  final String? forwardedToEmployee;
  final String time;
  final bool isAmharic;
  final String status; // 'shared' | 'pending' | 'not_shared'

  const NotificationLogTile({
    super.key,
    required this.customerName,
    required this.amount,
    required this.forwardedToEmployee,
    required this.time,
    required this.isAmharic,
    required this.status,
  });

  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);
  static const Color warningColor = Color(0xFFF59E0B);

  Map<String, dynamic> get _statusInfo {
    switch (status) {
      case 'shared':
        return {
          'icon': Icons.check_circle_rounded,
          'color': successColor,
          'labelAm': 'መልዕክቱ ተጋርቷል',
          'labelEn': 'Shared',
        };
      case 'pending':
        return {
          'icon': Icons.access_time_rounded,
          'color': warningColor,
          'labelAm': 'በመጠባበቅ',
          'labelEn': 'Pending',
        };
      default:
        return {
          'icon': Icons.info_outline_rounded,
          'color': Colors.grey.shade500,
          'labelAm': 'መልዕክቱ አልተጋራም',
          'labelEn': 'Not Shared',
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _statusInfo;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: primaryColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  customerName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isAmharic
                    ? 'መጠን: ${formatAmountEtb(amount)} ብር'
                    : 'Amount: ${formatAmountEtb(amount)} ETB',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.person_outline_rounded,
                size: 14,
                color: Colors.grey.shade500,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  forwardedToEmployee != null
                      ? (isAmharic
                            ? 'ለ: $forwardedToEmployee'
                            : 'To: $forwardedToEmployee')
                      : (isAmharic
                            ? 'ገና ለማንም አልተላለፈም'
                            : 'Not assigned to anyone yet'),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                time,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (info['color'] as Color).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      info['icon'] as IconData,
                      size: 12,
                      color: info['color'] as Color,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isAmharic
                          ? info['labelAm'] as String
                          : info['labelEn'] as String,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: info['color'] as Color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
