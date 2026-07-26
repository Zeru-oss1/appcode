import 'package:flutter/material.dart';
import 'premium_models.dart';

/// ቀላል 3-Step progress indicator (Choose Plan → Payment → Verification)
class PremiumStepHeader extends StatelessWidget {
  final int currentStep; // 0, 1, or 2
  final bool isAmharic;

  const PremiumStepHeader({
    super.key,
    required this.currentStep,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    final labels = isAmharic
        ? ['ፕላን ይምረጡ', 'ክፍያ', 'ማረጋገጫ']
        : ['Choose Plan', 'Payment', 'Verification'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      child: Row(
        children: List.generate(labels.length * 2 - 1, (i) {
          if (i.isOdd) {
            final leftStepDone = (i - 1) ~/ 2 < currentStep;
            return Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: leftStepDone ? PremiumColors.primary : PremiumColors.border,
              ),
            );
          }

          final stepIndex = i ~/ 2;
          final isDone = stepIndex < currentStep;
          final isActive = stepIndex == currentStep;

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (isDone || isActive) ? PremiumColors.primary : Colors.white,
                  border: Border.all(
                    color: (isDone || isActive) ? PremiumColors.primary : PremiumColors.border,
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: isDone
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : Text(
                          '${stepIndex + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isActive ? Colors.white : PremiumColors.textSecondary,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                labels[stepIndex],
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                  color: isActive ? PremiumColors.primary : PremiumColors.textSecondary,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
