import 'package:flutter/material.dart';
import 'premium_models.dart';

/// አንድ Plan ካርድ - Vertical, 20dp radius, 1dp border, ተመርጦ ሲመረጥ ሰማያዊ border + checkmark
class PremiumPlanCard extends StatelessWidget {
  final PremiumPlan plan;
  final bool isSelected;
  final bool isAmharic;
  final VoidCallback onTap;

  const PremiumPlanCard({
    super.key,
    required this.plan,
    required this.isSelected,
    required this.isAmharic,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minHeight: 128),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isSelected ? PremiumColors.primarySoft : PremiumColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? PremiumColors.primary : PremiumColors.border,
                  width: isSelected ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plan.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: PremiumColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              plan.priceLabel,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: PremiumColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isAmharic
                                  ? 'ብር ${plan.periodLabel}'
                                  : 'ETB ${plan.periodLabel}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: PremiumColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        if (plan.savingsLabel != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            plan.savingsLabel!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: PremiumColors.success,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? PremiumColors.primary : Colors.transparent,
                      border: Border.all(
                        color: isSelected ? PremiumColors.primary : PremiumColors.border,
                        width: 1.6,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, size: 15, color: Colors.white)
                        : null,
                  ),
                ],
              ),
            ),
          ),
          if (plan.isRecommended)
            Positioned(
              top: -4,
              left: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: PremiumColors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isAmharic ? 'በጣም ተወዳጅ' : 'Most Popular',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
