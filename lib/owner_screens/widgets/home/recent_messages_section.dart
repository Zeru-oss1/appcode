import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../../widgets/messages/message_card.dart';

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

  @override
  Widget build(BuildContext context) {
    // ── section header ──────────────────────────────────────────────────────
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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

        // ── list or empty state ─────────────────────────────────────────────
        if (messages.isEmpty)
          _emptyState()
        else
          // show max 3 messages using the real MessageCard
          ...messages
              .take(3)
              .map(
                (m) => MessageCard(
                  message: m,
                  isAmharic: isAmharic,
                  onTap: () => onViewAll?.call(),
                  onForward: () {},
                  onIgnore: () {},
                ),
              ),
      ],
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
                ? 'ዛሬ ምንም የክፍያ መልዕክት አልደረሰም'
                : 'No payment messages received today',
            style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
          ),
        ],
      ),
    );
  }
}
