import 'package:flutter/material.dart';

import '../../../core/core/app_colors.dart';
import '../../../models/entitlements.dart';

/// Unified Premium expiry dialog shown at most once in the last 24 hours
/// ([isExpired] = false) and at most once when Premium ends ([isExpired] = true).
///
/// Rule 13: Every displayed Free limit, bank list, and daily payment limit is
/// read dynamically from [Entitlements.free] and [Entitlements.premium()] —
/// never hardcoded.
class PremiumExpiryReminderDialog extends StatelessWidget {
  final bool isAmharic;
  final bool isExpired;
  final List<String> removedEmployeeNames;
  final int cancelledPendingCount;
  final VoidCallback? onRenew;

  const PremiumExpiryReminderDialog({
    super.key,
    required this.isAmharic,
    this.isExpired = false,
    this.removedEmployeeNames = const <String>[],
    this.cancelledPendingCount = 0,
    this.onRenew,
  });

  static String _bankDisplayName(String id, bool isAmharic) {
    switch (id.trim().toLowerCase()) {
      case 'telebirr':
        return isAmharic ? 'ቴሌብር' : 'Telebirr';
      case 'cbe':
        return 'CBE';
      case 'awash':
        return isAmharic ? 'አዋሽ' : 'Awash';
      case 'boa':
        return isAmharic ? 'አቢሲኒያ' : 'Abyssinia';
      default:
        return id;
    }
  }

  static String _bankListText(List<String> banks, bool isAmharic) =>
      banks.map((b) => _bankDisplayName(b, isAmharic)).join(isAmharic ? '፣ ' : ', ');

  @override
  Widget build(BuildContext context) {
    final free = Entitlements.free;
    final premium = Entitlements.premium();
    final extraBanks = premium.allowedBanks
        .where((b) => !free.allowedBanks.contains(b))
        .toList();
    final freeBanksNames = _bankListText(free.allowedBanks, isAmharic);
    final extraBanksNames = _bankListText(extraBanks, isAmharic);

    final freeItems = <_PlanFeatureItem>[
      _PlanFeatureItem(
        icon: Icons.person_outline_rounded,
        label: isAmharic ? 'ሰራተኞች' : 'Employees',
        value: isAmharic
            ? '${free.maxEmployees} ሰራተኛ'
            : '${free.maxEmployees} employee',
      ),
      _PlanFeatureItem(
        icon: Icons.account_balance_outlined,
        label: isAmharic ? 'ባንኮች' : 'Banks',
        value: isAmharic
            ? '${free.allowedBanks.length} ባንኮች ($freeBanksNames)'
            : '${free.allowedBanks.length} banks ($freeBanksNames)',
      ),
      _PlanFeatureItem(
        icon: Icons.history_rounded,
        label: isAmharic ? 'የክፍያ ታሪክ' : 'Payment history',
        value: isAmharic
            ? '${free.retentionDays} ቀናት'
            : '${free.retentionDays} days',
      ),
      _PlanFeatureItem(
        icon: Icons.send_outlined,
        label: isAmharic ? 'የሰራተኛ ክፍያ ማጋሪያ' : 'Daily shared payments',
        value: isAmharic
            ? 'በቀን ${free.dailyPaymentLimit}'
            : '${free.dailyPaymentLimit} / day',
      ),
      _PlanFeatureItem(
        icon: Icons.support_agent_outlined,
        label: isAmharic ? 'ድጋፍ' : 'Support',
        value: isAmharic ? 'መደበኛ ድጋፍ' : 'Standard support',
      ),
    ];

    final premiumItems = <_PlanFeatureItem>[
      _PlanFeatureItem(
        icon: Icons.groups_rounded,
        label: isAmharic ? 'ሰራተኞች' : 'Employees',
        value: isAmharic ? 'ተጨማሪ ሰራተኞች' : 'More employees',
      ),
      _PlanFeatureItem(
        icon: Icons.account_balance_rounded,
        label: isAmharic ? 'ባንኮች' : 'Banks',
        value: extraBanks.isEmpty
            ? (isAmharic ? 'ተጨማሪ ባንኮች' : 'More banks')
            : (isAmharic
                  ? 'ተጨማሪ ባንኮች (+$extraBanksNames)'
                  : 'More banks (+$extraBanksNames)'),
      ),
      _PlanFeatureItem(
        icon: Icons.event_repeat_rounded,
        label: isAmharic ? 'የክፍያ ታሪክ' : 'Payment history',
        value: isAmharic ? 'ተጨማሪ የክፍያ ታሪኮች' : 'More payment history',
      ),
      _PlanFeatureItem(
        icon: Icons.send_rounded,
        label: isAmharic ? 'የሰራተኛ ክፍያ ማጋሪያ' : 'Daily shared payments',
        value: isAmharic
            ? 'በቀን ${premium.dailyPaymentLimit}'
            : '${premium.dailyPaymentLimit} / day',
      ),
      _PlanFeatureItem(
        icon: Icons.verified_user_outlined,
        label: isAmharic ? 'ድጋፍ' : 'Support',
        value: isAmharic ? 'ቅድሚያ የደንበኛ ድጋፍ' : 'Priority support',
      ),
    ];

    return Dialog(
      backgroundColor: AppColors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    color: AppColors.premiumLight,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.workspace_premium_rounded,
                    color: AppColors.premium,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isExpired
                            ? (isAmharic
                                  ? 'የፕሪሚየም ፕላንዎን አጠናቀዋል'
                                  : 'Your Premium plan has ended')
                            : (isAmharic
                                  ? 'የፕሪሚየም ፕላንዎ ዛሬ ያልቃል'
                                  : 'Your Premium plan ends today'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isExpired
                            ? (isAmharic
                                  ? 'አሁን ወደ ነፃው ዕቅድ ተመልሰዋል። የነፃውና የፕሪሚየም ልዩነት፦'
                                  : 'You are now back on the Free plan. Free vs Premium:')
                            : (isAmharic
                                  ? 'አገልግሎትዎ ሳይቋረጥ እንዲቀጥል ፕላንዎን ያድሱ። የነፃውና የፕሪሚየም ልዩነት፦'
                                  : 'Renew today to keep your Premium limits without interruption:'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.greyDark,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  key: const ValueKey('expiry_reminder_close'),
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(20),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: AppColors.greyMedium,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // ── Side-by-side Free (left) vs Premium (right) vertical columns ──
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _PlanColumnCard(
                      title: isAmharic ? 'ነፃ (Free)' : 'Free',
                      isPremiumColumn: false,
                      items: freeItems,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PlanColumnCard(
                      title: isAmharic ? 'ፕሪሚየም' : 'Premium',
                      isPremiumColumn: true,
                      items: premiumItems,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ── Concise continuity / expired action note ──
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.greyBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.greyLight),
              ),
              child: Text(
                _buildFooterNote(free.maxEmployees),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.greyDark,
                  height: 1.35,
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ── Actions ──
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('expiry_reminder_later'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.greyDark,
                      side: const BorderSide(color: AppColors.greyLight),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      isExpired
                          ? (isAmharic ? 'እሺ' : 'Got it')
                          : (isAmharic ? 'በኋላ' : 'Later'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    key: const ValueKey('expiry_reminder_renew'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onRenew?.call();
                    },
                    icon: const Icon(
                      Icons.star_rounded,
                      size: 17,
                      color: AppColors.white,
                    ),
                    label: Text(
                      isAmharic ? 'ፕሪሚየም አድስ' : 'Renew Premium',
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.blue,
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
      ),
    );
  }

  String _buildFooterNote(int freeMaxEmployees) {
    if (!isExpired) {
      return isAmharic
          ? 'ማሳሰቢያ፦ ፕላኑ ካበቃ ከ$freeMaxEmployees ሰራተኛ በላይ ያለው ተጨማሪ ግብዣ ወይም ሰራተኛ በራስ-ሰር ይነሳል። የክፍያ መዝገቦችዎ አይጠፉም።'
          : 'Note: Once Premium ends, any extra pending invitation or employee above $freeMaxEmployees is automatically removed. Your payment records stay safe.';
    }
    final parts = <String>[];
    if (removedEmployeeNames.isNotEmpty) {
      final joined = removedEmployeeNames.join(isAmharic ? '፣ ' : ', ');
      parts.add(
        isAmharic
            ? '$joined ከነፃው ዕቅድ ገደብ ($freeMaxEmployees ሰራተኛ) በላይ ስለነበሩ ከሱቅዎ ተነስተዋል።'
            : '$joined exceeded the Free plan limit ($freeMaxEmployees employee) and was removed from your shop.',
      );
    }
    if (cancelledPendingCount > 0) {
      parts.add(
        isAmharic
            ? '$cancelledPendingCount በመጠባበቅ ላይ ያለ ግብዣ ተሰርዟል።'
            : '$cancelledPendingCount pending invitation${cancelledPendingCount == 1 ? '' : 's'} cancelled.',
      );
    }
    parts.add(
      isAmharic
          ? 'የክፍያ መዝገቦችዎ አልተሰረዙም። በማንኛውም ጊዜ ፕሪሚየም ማደስ ይችላሉ።'
          : 'Your payment records remain safe. You can renew Premium anytime.',
    );
    return parts.join(' ');
  }
}

class _PlanFeatureItem {
  final IconData icon;
  final String label;
  final String value;

  const _PlanFeatureItem({
    required this.icon,
    required this.label,
    required this.value,
  });
}

class _PlanColumnCard extends StatelessWidget {
  final String title;
  final bool isPremiumColumn;
  final List<_PlanFeatureItem> items;

  const _PlanColumnCard({
    required this.title,
    required this.isPremiumColumn,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: isPremiumColumn
            ? AppColors.blue.withValues(alpha: 0.04)
            : AppColors.greyBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isPremiumColumn
              ? AppColors.blue.withValues(alpha: 0.35)
              : AppColors.greyLight,
          width: isPremiumColumn ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isPremiumColumn ? AppColors.blue : AppColors.white,
              borderRadius: BorderRadius.circular(8),
              border: isPremiumColumn
                  ? null
                  : Border.all(color: AppColors.greyLight),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isPremiumColumn) ...[
                  const Icon(
                    Icons.star_rounded,
                    size: 13,
                    color: AppColors.premium,
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isPremiumColumn ? AppColors.white : AppColors.black,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) ...[
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: isPremiumColumn
                    ? AppColors.blue.withValues(alpha: 0.12)
                    : AppColors.greyLight,
              ),
              const SizedBox(height: 8),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  items[i].icon,
                  size: 14,
                  color: isPremiumColumn ? AppColors.blue : AppColors.greyDark,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        items[i].label,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.greyDark,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        items[i].value,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isPremiumColumn
                              ? AppColors.black
                              : AppColors.greyDark,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows [PremiumExpiryReminderDialog] once for either the last-day reminder
/// ([isExpired] = false) or when Premium ends ([isExpired] = true).
Future<void> showPremiumExpiryReminderDialog({
  required BuildContext context,
  required bool isAmharic,
  bool isExpired = false,
  List<String> removedEmployeeNames = const <String>[],
  int cancelledPendingCount = 0,
  VoidCallback? onRenew,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => PremiumExpiryReminderDialog(
      isAmharic: isAmharic,
      isExpired: isExpired,
      removedEmployeeNames: removedEmployeeNames,
      cancelledPendingCount: cancelledPendingCount,
      onRenew: onRenew,
    ),
  );
}
