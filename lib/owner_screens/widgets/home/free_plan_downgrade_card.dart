import 'package:flutter/material.dart';

import '../../../core/core/app_colors.dart';
import '../../../models/entitlements.dart';

/// O54: Dismissible card shown on the owner's Home page when Premium expires
/// and the shop steps back down to the Free plan.
///
/// Rule 13: Every Free vs Premium plan number is read dynamically from
/// [Entitlements.free] and [Entitlements.premium()] — never hardcoded.
class FreePlanDowngradeCard extends StatelessWidget {
  final bool isAmharic;
  final List<String> removedEmployeeNames;
  final int cancelledPendingCount;
  final VoidCallback? onRenew;
  final VoidCallback? onDismiss;

  const FreePlanDowngradeCard({
    super.key,
    required this.isAmharic,
    this.removedEmployeeNames = const <String>[],
    this.cancelledPendingCount = 0,
    this.onRenew,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final free = Entitlements.free;
    final premium = Entitlements.premium();
    final removedNames = removedEmployeeNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.premium.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header row ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.premiumLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.pending,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAmharic
                          ? 'ወደ ነፃው ዕቅድ ተመልሰዋል'
                          : 'You are back on the Free plan',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isAmharic
                          ? 'የፕሪሚየም ዕቅድዎ ጊዜ አብቅቷል። የነፃው እና የፕሪሚየም ልዩነቶች፦'
                          : 'Your Premium plan has ended. Here is what changed:',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.greyDark,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (onDismiss != null)
                InkWell(
                  onTap: onDismiss,
                  borderRadius: BorderRadius.circular(20),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.greyMedium,
                    ),
                  ),
                ),
            ],
          ),

          // ── Auto-removed employee / cancelled pending invite notice ──
          if (removedNames.isNotEmpty || cancelledPendingCount > 0) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.premiumLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.person_remove_outlined,
                      size: 16,
                      color: AppColors.pending,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _reductionNoticeText(
                        removedNames,
                        cancelledPendingCount,
                        free.maxEmployees,
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.black,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Free vs Premium comparison table (dynamic from Entitlements) ──
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: AppColors.greyBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.greyLight),
            ),
            child: Column(
              children: [
                _ComparisonHeaderRow(isAmharic: isAmharic),
                const Divider(height: 1, color: AppColors.greyLight),
                _ComparisonRow(
                  label: isAmharic ? 'ሰራተኞች' : 'Employees',
                  freeValue: '${free.maxEmployees}',
                  premiumValue: '${premium.maxEmployees}',
                ),
                const Divider(height: 1, color: AppColors.greyLight),
                _ComparisonRow(
                  label: isAmharic ? 'የቀን ክፍያ ገደብ' : 'Daily shared payments',
                  freeValue: '${free.dailyPaymentLimit}',
                  premiumValue: '${premium.dailyPaymentLimit}',
                ),
                const Divider(height: 1, color: AppColors.greyLight),
                _ComparisonRow(
                  label: isAmharic ? 'የክፍያ ታሪክ' : 'Payment history',
                  freeValue: isAmharic
                      ? '${free.retentionDays} ቀናት'
                      : '${free.retentionDays} days',
                  premiumValue: isAmharic
                      ? '${premium.retentionDays} ቀናት'
                      : '${premium.retentionDays} days',
                ),
                const Divider(height: 1, color: AppColors.greyLight),
                _ComparisonRow(
                  label: isAmharic ? 'የክፍያ ምንጮች' : 'Payment sources',
                  freeValue: isAmharic
                      ? '${free.allowedBanks.length} ባንኮች'
                      : '${free.allowedBanks.length} banks',
                  premiumValue: isAmharic
                      ? '${premium.allowedBanks.length} ባንኮች'
                      : '${premium.allowedBanks.length} banks',
                ),
              ],
            ),
          ),

          // ── Action buttons ──
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onRenew,
                  icon: const Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: AppColors.white,
                  ),
                  label: Text(
                    isAmharic ? 'ፕሪሚየም አድስ' : 'Renew Premium',
                    style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: onDismiss,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.greyDark,
                  side: const BorderSide(color: AppColors.greyLight),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  isAmharic ? 'እሺ' : 'Dismiss',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _reductionNoticeText(
    List<String> names,
    int pendingCancelled,
    int freeMaxEmployees,
  ) {
    final parts = <String>[];
    if (names.isNotEmpty) {
      final joined = names.join(', ');
      if (isAmharic) {
        parts.add(
          'በነፃው ዕቅድ ገደብ ($freeMaxEmployees ሰራተኛ) ምክንያት $joined በራስ-ሰር ከሱቁ ተነስቷል።',
        );
      } else {
        final verb = names.length == 1 ? 'was' : 'were';
        parts.add(
          '$joined $verb automatically removed due to the Free plan limit ($freeMaxEmployees).',
        );
      }
    }
    if (pendingCancelled > 0) {
      if (isAmharic) {
        parts.add(
          pendingCancelled == 1
              ? 'በነፃው ዕቅድ ገደብ ($freeMaxEmployees ሰራተኛ) ምክንያት 1 በመጠባበቅ ላይ የነበረ ግብዣ ተሰርዟል።'
              : 'በነፃው ዕቅድ ገደብ ($freeMaxEmployees ሰራተኛ) ምክንያት $pendingCancelled በመጠባበቅ ላይ የነበሩ ግብዣዎች ተሰርዘዋል።',
        );
      } else {
        parts.add(
          pendingCancelled == 1
              ? '1 pending invitation was automatically cancelled due to the Free plan limit ($freeMaxEmployees).'
              : '$pendingCancelled pending invitations were automatically cancelled due to the Free plan limit ($freeMaxEmployees).',
        );
      }
    }
    parts.add(
      isAmharic
          ? 'ፕሪሚየም ሲያድሱ እንደገና መጋበዝ ይችላሉ።'
          : 'You can re-invite after renewing Premium.',
    );
    return parts.join(' ');
  }
}

class _ComparisonHeaderRow extends StatelessWidget {
  final bool isAmharic;

  const _ComparisonHeaderRow({required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              isAmharic ? 'አገልግሎት' : 'Feature',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppColors.greyDark,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              isAmharic ? 'ነፃ (አሁን)' : 'Free (now)',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              isAmharic ? 'ፕሪሚየም' : 'Premium',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppColors.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComparisonRow extends StatelessWidget {
  final String label;
  final String freeValue;
  final String premiumValue;

  const _ComparisonRow({
    required this.label,
    required this.freeValue,
    required this.premiumValue,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.greyDark,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              freeValue,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.black,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              premiumValue,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
