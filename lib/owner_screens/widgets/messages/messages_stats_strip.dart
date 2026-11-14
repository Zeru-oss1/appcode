import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import 'message_card.dart' show formatAmountEtb;

class MessagesStatsStrip extends StatelessWidget {
  final bool isAmharic;
  final double totalIncome;
  final int forwardedCount;
  final int pendingCount;
  final bool isAmountHidden;
  final VoidCallback onToggleHidden;

  /// Task 10 Step 2 (opt-in): title for a picked day ("የጥቅምት 28 ጠቅላላ ገቢ").
  /// null (default) = the old "የዛሬ ጠቅላላ ገቢ", unchanged.
  final String? incomeTitle;

  /// Task 10 Step 2 (opt-in): the day's totals could not be read →
  /// "ማግኘት አልተቻለም", never a fake 0. false (default) = unchanged.
  final bool incomeUnknown;

  /// Task 10 Step 2 (opt-in): the day's totals are still being read → "…".
  final bool incomeLoading;

  const MessagesStatsStrip({
    super.key,
    required this.isAmharic,
    required this.totalIncome,
    required this.forwardedCount,
    required this.pendingCount,
    required this.isAmountHidden,
    required this.onToggleHidden,
    this.incomeTitle,
    this.incomeUnknown = false,
    this.incomeLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.greyLight),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Total income ──────────────────────────────────────────────────
          Expanded(
            flex: 5,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        incomeTitle ??
                            (isAmharic
                                ? 'የዛሬ ጠቅላላ ገቢ'
                                : "Today's Total Income"),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.greyDark,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isAmountHidden
                            ? '•••••'
                            : incomeLoading
                            ? '…'
                            : incomeUnknown
                            ? (isAmharic ? 'ማግኘት አልተቻለም' : 'Could not load')
                            : '${formatAmountEtb(totalIncome)} ${isAmharic ? 'ብር' : 'ETB'}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: onToggleHidden,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.greyBackground,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isAmountHidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 17,
                      color: AppColors.greyDark,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Container(
            width: 1,
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: AppColors.greyLight,
          ),

          // ── Forwarded ─────────────────────────────────────────────────────
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAmharic ? 'የተላለፉ' : 'Forwarded',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.greyDark,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.blue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        (incomeUnknown || incomeLoading)
                            ? '—'
                            : '$forwardedCount',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // ── Pending ───────────────────────────────────────────────────────
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAmharic ? 'ያልተላለፉ' : 'Pending',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.greyDark,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        (incomeUnknown || incomeLoading)
                            ? '—'
                            : '$pendingCount',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
