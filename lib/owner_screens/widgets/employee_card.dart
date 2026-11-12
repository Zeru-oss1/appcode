import 'package:flutter/material.dart';
import 'messages/message_card.dart' show formatAmountEtb;

class EmployeeCard extends StatelessWidget {
  final String? employeeName;
  final String phone;
  final bool isPending;
  final String permissionType;
  final double? thresholdAmount;
  final bool isAmharic;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const EmployeeCard({
    super.key,
    required this.employeeName,
    required this.phone,
    required this.isPending,
    required this.permissionType,
    required this.thresholdAmount,
    required this.isAmharic,
    required this.onEdit,
    required this.onRemove,
  });

  String _permissionLabel() {
    switch (permissionType) {
      case 'all':
        return isAmharic ? 'ሁሉንም ላክ' : 'Forward All';
      case 'manual':
        return isAmharic ? 'በራሴ ልፍቀድ' : 'Manual Approval';
      case 'threshold':
        final formattedAmount = thresholdAmount == null
            ? null
            : formatAmountEtb(thresholdAmount!);
        return isAmharic
            ? 'ከ $formattedAmount ብር በታች'
            : 'Under $formattedAmount ETB';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: isPending
                      ? Colors.orange.withValues(alpha: 0.15)
                      : const Color(0xFF0052CC).withValues(alpha: 0.1),
                  child: Icon(
                    isPending ? Icons.hourglass_top : Icons.person,
                    color: isPending ? Colors.orange : const Color(0xFF0052CC),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isPending
                            ? (isAmharic ? 'በመጠባበቅ ላይ...' : 'Pending...')
                            : (employeeName ?? ''),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: isPending
                              ? Colors.orange.shade800
                              : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '+251 $phone',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      if (!isPending) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF0052CC,
                            ).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _permissionLabel(),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF0052CC),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // ***** ተስተካክሏል: እርሳስ → ማርሽ (Settings) ምልክት *****
                if (!isPending)
                  IconButton(
                    icon: const Icon(
                      Icons.settings,
                      color: Colors.grey,
                      size: 22,
                    ),
                    onPressed: onEdit,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // ***** አዲስ ተጨመረ: "አስወግድ" ጽሁፍ ያለው በተን *****
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onRemove,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.close, size: 16),
                label: Text(
                  isPending
                      ? (isAmharic ? 'ጥያቄ ሰርዝ' : 'Cancel Request')
                      : (isAmharic ? 'አስወግድ' : 'Remove'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
