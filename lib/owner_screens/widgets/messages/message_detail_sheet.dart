import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class MessageDetailSheet extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isAmharic;

  const MessageDetailSheet({
    super.key,
    required this.message,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            isAmharic ? 'የክፍያ መልዕክት ዝርዝር' : 'Payment Message Detail',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          const SizedBox(height: 16),
          _row(isAmharic ? 'ባንክ' : 'Bank', message['bank']),
          _row(
            isAmharic ? 'የገንዘብ መጠን' : 'Amount',
            '${(message['amount'] as double).toStringAsFixed(2)} ${isAmharic ? 'ብር' : 'ETB'}',
          ),
          _row(isAmharic ? 'የላከው ደንበኛ' : 'Sender', message['customerName']),
          _row(isAmharic ? 'ስልክ ቁጥር' : 'Phone', message['customerPhone']),
          _row(
            isAmharic ? 'የተቀበለ ሰራተኛ' : 'Received by',
            message['employeeName'],
          ),
          _row(
            isAmharic ? 'ሰዓት' : 'Time',
            '${message['time']} • ${message['dateLabel']}',
          ),
          _row('Reference', message['referenceNumber']),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F9FC),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              message['rawSms'],
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF4B5563)),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: message['rawSms']));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isAmharic ? 'ተቀድቷል' : 'Copied'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text(isAmharic ? 'ገልብጥ' : 'Copy'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1565C0),
                    side: const BorderSide(color: Color(0xFF1565C0)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    // TODO: ወደፊት 'share_plus' ፓኬጅ ተጨምሮ እውነተኛ ማጋሪያ ይተገበራል
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isAmharic
                              ? 'ይህ ባህሪ በቅርቡ ይመጣል'
                              : 'This feature is coming soon',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.share, size: 16),
                  label: Text(isAmharic ? 'አጋራ' : 'Share'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1F2937),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
