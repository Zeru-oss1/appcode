import 'package:flutter/material.dart';
import '../utils/app_colors.dart';

/// "ሰራተኛ ጨምር" ቁልፍ - ከ send_request እና ok_continue ጋር ተመሳሳይ
/// የተሞላ ሰማያዊ ቀለም (ለወጥነት)።
class AddEmployeeButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const AddEmployeeButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: const Icon(Icons.add),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }
}
