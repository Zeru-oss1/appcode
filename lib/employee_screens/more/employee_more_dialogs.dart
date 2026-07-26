import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';

void showAccountPhoneChangeDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('ስልክ ቁጥር መቀየር'),
      content: const Text(
        'የሰራተኛ መለያ ስልክ ቁጥር በባለቤቱ ወይም በPayBirr ድጋፍ ብቻ ሊቀየር ይችላል።',
        style: TextStyle(fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ዝጋ', style: TextStyle(color: AppColors.greyDark)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'ድጋፍ ያግኙ',
            style: TextStyle(
              color: AppColors.blue,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

void showDeleteAccountDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('አካውንት ማጥፋት'),
      content: const Text(
        'የሰራተኛ መለያ በቀጥታ ሊጠፋ አይችልም። ከንግድ ባለቤትዎ ወይም ከPayBirr ድጋፍ ጋር ይገናኙ።',
        style: TextStyle(fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ዝጋ', style: TextStyle(color: AppColors.greyDark)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'ድጋፍ ያግኙ',
            style: TextStyle(
              color: AppColors.error,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

void showLogoutConfirmDialog(
  BuildContext context, {
  required VoidCallback onConfirmed,
}) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('ከአካውንትዎ መውጣት ይፈልጋሉ?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            '✖ ሰርዝ',
            style: TextStyle(color: AppColors.greyDark),
          ),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            onConfirmed();
          },
          child: const Text(
            '✅ አዎ፣ ውጣ',
            style: TextStyle(
              color: AppColors.error,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}
