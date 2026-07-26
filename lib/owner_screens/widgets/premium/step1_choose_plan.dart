import 'package:flutter/material.dart';
import 'premium_models.dart';
import 'plan_card.dart';
import 'benefits_list.dart';

/// STEP 1: Choose Plan
class Step1ChoosePlan extends StatelessWidget {
  final bool isAmharic;
  final List<PremiumPlan> plans;
  final String? selectedPlanId;
  final ValueChanged<String> onPlanSelected;

  const Step1ChoosePlan({
    super.key,
    required this.isAmharic,
    required this.plans,
    required this.selectedPlanId,
    required this.onPlanSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAmharic ? 'ፕላን ይምረጡ' : 'Choose Your Plan',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: PremiumColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'ለንግድዎ የሚስማማውን ይምረጡ'
                : 'Pick the plan that fits your business',
            style: const TextStyle(fontSize: 13, color: PremiumColors.textSecondary),
          ),
          const SizedBox(height: 16),
          ...plans.map(
            (plan) => PremiumPlanCard(
              plan: plan,
              isAmharic: isAmharic,
              isSelected: selectedPlanId == plan.id,
              onTap: () => onPlanSelected(plan.id),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isAmharic ? 'ምን ያገኛሉ' : "What's Included",
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: PremiumColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          PremiumBenefitsList(isAmharic: isAmharic),
        ],
      ),
    );
  }
}
