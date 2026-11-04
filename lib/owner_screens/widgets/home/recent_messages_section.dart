import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../../../../services/owner_local_ledger_service.dart';
import '../../widgets/messages/message_card.dart';
import '../../widgets/messages/message_detail_sheet.dart';

class RecentMessagesSection extends StatelessWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> messages;
  final VoidCallback? onViewAll;
  final VoidCallback? onChanged;

  const RecentMessagesSection({
    super.key,
    required this.isAmharic,
    required this.messages,
    this.onViewAll,
    this.onChanged,
  });

  void _openDetail(BuildContext context, Map<String, dynamic> message) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      builder: (_) =>
          MessageDetailSheet(message: message, isAmharic: isAmharic),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Section header ─────────────────────────────────────────────────
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.mark_email_read_outlined,
                  size: 17,
                  color: AppColors.blue,
                ),
                const SizedBox(width: 7),
                Text(
                  isAmharic ? 'የቅርብ ጊዜ የክፍያ መልዕክቶች' : 'Recent Payment Messages',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ],
            ),
            GestureDetector(
              onTap: onViewAll,
              child: Text(
                isAmharic ? 'ሁሉንም →' : 'View all →',
                style: const TextStyle(
                  color: AppColors.blue,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── List or empty state ────────────────────────────────────────────
        if (messages.isEmpty)
          _emptyState()
        else
          ...messages.take(3).map(
                (m) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: MessageCard(
                    message: m,
                    isAmharic: isAmharic,
                    // ✅ tap → detail sheet (same as Messages tab)
                    onTap: () => _openDetail(context, m),
                    // Forwarding to an employee is not built yet (Task 6/7).
                    onForward: () {},
                    showCompactDate: true,
                    // §7u: [ዝለል] also on the home page (one tap, §7v feedback).
                    onSkip: () => skipPaymentWithFeedback(
                      context,
                      (m['id'] as String?) ?? '',
                      isAmharic,
                    ),
                    onIgnore: () {
                      OwnerLocalLedgerService.ignore((m['id'] as String?) ?? '');
                      m['status'] = 'ignored';
                      onChanged?.call();
                      _showActionSnackbar(context, 'ignored');
                    },
                  ),
                ),
              ),
      ],
    );
  }

  void _showActionSnackbar(BuildContext context, String newStatus) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          newStatus == 'forwarded'
              ? (isAmharic ? 'የክፍያ መልዕክቱ ተላልፏል' : 'Payment message forwarded')
              : (isAmharic ? 'የክፍያ መልዕክቱ ችላ ተብሏል' : 'Payment message ignored'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30),
      alignment: Alignment.center,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.mark_email_read_outlined,
              size: 26,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isAmharic
                ? 'ምንም የክፍያ መልዕክት አልተገኘም'
                : 'No payment messages found',
            style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
          ),
        ],
      ),
    );
  }
}
