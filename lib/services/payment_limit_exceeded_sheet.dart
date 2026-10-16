import 'package:flutter/material.dart';
import '../owner_screens/widgets/premium/premium_models.dart';
import '../models/entitlements.dart';

// ─────────────────────────────────────────────────────────────────
/// showPaymentLimitExceededSheet
///
/// ሁለት አጋጣሚዎች ላይ ይከፈታል:
///   1. ክፍያ ለማስገባት ሲሞክሩ Limit ላይ ሲደርሱ (hard block)
///   2. Limit ቅርብ ሲሆን (soft warning — ከ 3 ቀሪ ክፍያዎች)
///
/// [usedCount]    — አሁን ስንት ጥቅም ላይ ዋሏል
/// [limitCount]   — the current limit from Entitlements
/// [isPremium]    — ፕሪሚየም ነው ወይ (ለ copy text ብቻ)
/// [isEmployeeLimit] — employee wording; defaults to payment wording
/// [onSeePlans]   — "ፕላን ይምረጡ" ሲነካ
/// [isHardBlock]  — true = limit ሙሉ (አስፈላጊ)
///                  false = soft warning (ትንሽ ቀሪ አለ)
// ─────────────────────────────────────────────────────────────────
Future<void> showPaymentLimitExceededSheet({
  required BuildContext context,
  required bool isAmharic,
  required int usedCount,
  required int limitCount,
  required bool isPremium,
  required VoidCallback onSeePlans,
  bool isHardBlock = true,
  bool isEmployeeLimit = false,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _LimitExceededSheet(
      isAmharic: isAmharic,
      usedCount: usedCount,
      limitCount: limitCount,
      isPremium: isPremium,
      onSeePlans: onSeePlans,
      isHardBlock: isHardBlock,
      isEmployeeLimit: isEmployeeLimit,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────
class _LimitExceededSheet extends StatelessWidget {
  final bool isAmharic;
  final int usedCount;
  final int limitCount;
  final bool isPremium;
  final VoidCallback onSeePlans;
  final bool isHardBlock;
  final bool isEmployeeLimit;

  const _LimitExceededSheet({
    required this.isAmharic,
    required this.usedCount,
    required this.limitCount,
    required this.isPremium,
    required this.onSeePlans,
    required this.isHardBlock,
    required this.isEmployeeLimit,
  });

  @override
  Widget build(BuildContext context) {
    final double progress = (usedCount / limitCount).clamp(0.0, 1.0);
    final int remaining = (limitCount - usedCount).clamp(0, limitCount);
    const free = Entitlements.free;
    final premium = Entitlements.premium();
    final title = isEmployeeLimit
        ? (isAmharic ? 'ተጨማሪ ሰራተኞችን ማከል' : 'Add more employees')
        : isHardBlock
        ? (isAmharic ? 'የክፍያ ገደብ ላይ ደርሷል' : 'Payment Limit Reached')
        : (isAmharic ? 'ጥቂት ክፍያዎች ብቻ ቀርተዋል' : 'Almost at your limit');
    final subtitle = isEmployeeLimit
        ? (isAmharic
              ? 'ተጨማሪ ሰራተኛ ለመጨመር ያሳድጉ'
              : 'Upgrade to add more employees')
        : isHardBlock
        ? (isAmharic ? 'ተጨማሪ ቀናት ለማግኘት ያሳድጉ' : 'Upgrade to get more capacity')
        : (isAmharic
              ? '$remaining ክፍያ ብቻ ይቀራል'
              : '$remaining payments remaining');

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        22,
        14,
        22,
        22 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Handle bar ─────────────────────────────────────────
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
          const SizedBox(height: 20),

          // ── Icon + Title ───────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: isHardBlock
                      ? const Color(0xFFFEE2E2) // ቀይ ለ hard block
                      : const Color(0xFFFEF3C7), // ቢጫ ለ warning
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isHardBlock
                      ? Icons.block_rounded
                      : Icons.warning_amber_rounded,
                  color: isHardBlock
                      ? const Color(0xFFDC2626)
                      : const Color(0xFFF59E0B),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF6B7280),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ── Progress Bar ───────────────────────────────────────
          _ProgressBar(
            usedCount: usedCount,
            limitCount: limitCount,
            progress: progress,
            isAmharic: isAmharic,
            isPremium: isPremium,
            isEmployeeLimit: isEmployeeLimit,
          ),

          const SizedBox(height: 20),

          // ── Divider ────────────────────────────────────────────
          const Divider(height: 1, color: Color(0xFFE5E7EB)),
          const SizedBox(height: 16),

          // ── Benefits ──────────────────────────────────────────
          Text(
            isAmharic ? 'ፕሪሚየምን ሲያንቁ ያገኛሉ፦' : 'With Premium you get:',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 10),
          _benefitRow(
            icon: Icons.receipt_long_rounded,
            color: PremiumColors.primary,
            text: isAmharic
                ? 'በቀን እስከ ${premium.dailyPaymentLimit} ክፍያ (ነፃ: ${free.dailyPaymentLimit})'
                : 'Up to ${premium.dailyPaymentLimit} payments/day (free: ${free.dailyPaymentLimit})',
          ),
          _benefitRow(
            icon: Icons.history_rounded,
            color: PremiumColors.primary,
            text: isAmharic
                ? '${premium.retentionDays} ቀን ታሪክ (ነፃ: ${free.retentionDays} ቀን)'
                : '${premium.retentionDays}-day history (free: ${free.retentionDays} days)',
          ),
          _benefitRow(
            icon: Icons.group_rounded,
            color: PremiumColors.primary,
            text: isAmharic ? 'ተጨማሪ ሰራተኞች' : 'More employees',
          ),
          _benefitRow(
            icon: Icons.account_balance_rounded,
            color: PremiumColors.primary,
            text: isAmharic
                ? '${premium.allowedBanks.length} ባንኮች (ነፃ: ${free.allowedBanks.length})'
                : '${premium.allowedBanks.length} banks (free: ${free.allowedBanks.length})',
          ),

          const SizedBox(height: 20),

          // ── CTA Button ─────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                onSeePlans();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: PremiumColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.workspace_premium_rounded, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    isAmharic ? 'ወደ ፕሪሚየም ይሻሻሉ' : 'Upgrade to Premium',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Dismiss (soft warning only) ────────────────────────
          if (!isHardBlock) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  isAmharic ? 'አሁን አይደለም' : 'Not now',
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 4),
        ],
      ),
    );
  }

  // ── Benefit row helper ──────────────────────────────────────────
  static Widget _benefitRow({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, color: Color(0xFF374151)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
/// Progress Bar widget — ስንት ጥቅም ላይ ዋለ እና ምን ያህል ቀረ
// ─────────────────────────────────────────────────────────────────
class _ProgressBar extends StatelessWidget {
  final int usedCount;
  final int limitCount;
  final double progress;
  final bool isAmharic;
  final bool isPremium;
  final bool isEmployeeLimit;

  const _ProgressBar({
    required this.usedCount,
    required this.limitCount,
    required this.progress,
    required this.isAmharic,
    required this.isPremium,
    required this.isEmployeeLimit,
  });

  @override
  Widget build(BuildContext context) {
    // ቀለም — 80%+ ቀይ፣ 60-79% ብርቱካናማ፣ ሌላ ሰማያዊ
    final Color barColor = progress >= 1.0
        ? const Color(0xFFDC2626)
        : progress >= 0.8
        ? const Color(0xFFF59E0B)
        : PremiumColors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                isEmployeeLimit
                    ? (isAmharic
                          ? '$usedCount / $limitCount የሰራተኛ ቦታዎች ተጠቅመዋል'
                          : '$usedCount / $limitCount employee slots used')
                    : (isAmharic
                          ? '$usedCount / $limitCount ክፍያዎች ጥቅም ላይ ዋለዋል'
                          : '$usedCount / $limitCount payments used'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF374151),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isPremium
                    ? const Color(0xFFF0FDF4)
                    : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isPremium
                      ? const Color(0xFF16A34A)
                      : PremiumColors.primary,
                  width: 0.8,
                ),
              ),
              child: Text(
                isPremium
                    ? (isAmharic ? 'ፕሪሚየም' : 'Premium')
                    : (isAmharic ? 'ነጻ እቅድ' : 'Free Plan'),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: isPremium
                      ? const Color(0xFF16A34A)
                      : PremiumColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Bar
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 9,
            backgroundColor: const Color(0xFFE5E7EB),
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }
}
