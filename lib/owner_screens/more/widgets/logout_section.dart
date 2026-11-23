import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../widgets/owner_session_actions.dart';

// ***** G1 / O12: Lock app (blue) + Full sign out (red) *****
class LogoutSection extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback onLoggedOut;
  // O28: the employee uses the same two buttons; only the texts differ
  // (an employee phone never receives payments).
  final bool forEmployee;

  const LogoutSection({
    super.key,
    required this.isAmharic,
    required this.onLoggedOut,
    this.forEmployee = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 🔒 Lock app — session and payment capture stay active.
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: () => lockOwnerApp(context),
            icon: const Icon(
              Icons.lock_outline_rounded,
              color: AppColors.blue,
              size: 18,
            ),
            label: Text(
              isAmharic ? 'አፑን ቆልፍ' : 'Lock app',
              style: const TextStyle(
                color: AppColors.blue,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.blue),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          forEmployee
              ? (isAmharic
                    ? 'ወደ አፑ ለመመለስ PIN ያስፈልጋል።'
                    : 'Your PIN is needed to return.')
              : (isAmharic
                    ? 'ክፍያዎችን መቀበል ይቀጥላል። ወደ አፑ ለመመለስ PIN ያስፈልጋል።'
                    : 'Payments keep being received. Your PIN is needed to return.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.greyDark),
        ),
        const SizedBox(height: 12),
        // 🚪 Full sign out — capture stops, returns to LoginPage.
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: () => confirmFullSignOut(
              context,
              isAmharic: isAmharic,
              onSignedOut: onLoggedOut,
              forEmployee: forEmployee,
            ),
            icon: const Icon(
              Icons.logout_rounded,
              color: AppColors.error,
              size: 18,
            ),
            label: Text(
              isAmharic ? 'ከአካውንት ሙሉ በሙሉ ውጣ' : 'Sign out completely',
              style: const TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.error),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
