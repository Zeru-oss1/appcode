import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/core/app_colors.dart';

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
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.greyLight,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 18),

          Text(
            isAmharic ? 'የክፍያ መልዕክት ዝርዝር' : 'Payment Message Detail',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 16),

          _row(isAmharic ? 'ባንክ' : 'Bank', (message['bank'] as String?) ?? ''),
          _row(
            isAmharic ? 'የገንዘብ መጠን' : 'Amount',
            '${((message['amount'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2)} ${isAmharic ? 'ብር' : 'ETB'}',
          ),
          _row(isAmharic ? 'የላከው ደንበኛ' : 'Sender', (message['customerName'] as String?) ?? ''),
          _row(isAmharic ? 'ስልክ ቁጥር' : 'Phone', (message['customerPhone'] as String?) ?? (isAmharic ? 'አልተጠቀሰም' : 'Not specified')),
          _row(
            isAmharic ? 'የተቀበለ ሰራተኛ' : 'Received by',
            (message['employeeName'] as String?) ?? (isAmharic ? 'አልተመደበም' : 'Not assigned'),
          ),
          _row(
            isAmharic ? 'ሰዓት' : 'Time',
            '${message['time'] ?? ''} • ${isAmharic ? (message['dateLabelAm'] ?? message['dateLabel'] ?? 'ዛሬ') : (message['dateLabelEn'] ?? message['dateLabel'] ?? 'Today')}',
          ),
          _row('Reference', (message['referenceNumber'] as String?) ?? (isAmharic ? 'አልተጠቀሰም' : 'N/A')),
          const SizedBox(height: 10),

          // Raw SMS
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.greyBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.greyLight),
            ),
            child: Text(
              (message['rawSms'] as String?) ?? '',
              style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
            ),
          ),
          const SizedBox(height: 18),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: (message['rawSms'] as String?) ?? ''));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isAmharic ? 'ተቀድቷል' : 'Copied'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(isAmharic ? 'ገልብጥ' : 'Copy'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.blue,
                    side: const BorderSide(color: AppColors.blue),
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
                  icon: const Icon(Icons.share_rounded, size: 16),
                  label: Text(isAmharic ? 'አጋራ' : 'Share'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    foregroundColor: AppColors.white,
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
              style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
