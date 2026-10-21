import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/core/app_colors.dart';

/// PayBirr - Payment Input Section (Amount, Note, "⏳ ክፍያ ጠብቅ" Button)
class PaymentInputSection extends StatelessWidget {
  final TextEditingController amountController;
  final TextEditingController noteController;
  final VoidCallback onSubmit;

  /// O67: request is being saved on the server — show progress, block taps.
  final bool isSubmitting;
  final bool isAmharic;

  const PaymentInputSection({
    super.key,
    required this.amountController,
    required this.noteController,
    required this.onSubmit,
    this.isSubmitting = false,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.greyLight, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.black,
              letterSpacing: -0.5,
            ),
            decoration: InputDecoration(
              hintText: isAmharic ? '0.00 ብር' : '0.00 ETB',
              hintStyle: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.greyLight,
                letterSpacing: -0.5,
              ),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          Divider(height: 24, color: AppColors.greyLight),
          TextField(
            controller: noteController,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.black,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: isAmharic
                  ? 'የደንበኛ ስም ወይም ማስታወሻ  አበበ, ጫማ'
                  : 'Customer name or note',
              hintStyle: const TextStyle(
                fontSize: 13,
                color: AppColors.greyMedium,
                fontWeight: FontWeight.w400,
              ),
              prefixIcon: const Icon(
                Icons.edit_note_rounded,
                color: AppColors.greyMedium,
              ),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: isSubmitting ? null : onSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
                disabledBackgroundColor: AppColors.blue.withValues(alpha: 0.75),
                disabledForegroundColor: AppColors.white,
                elevation: 0,
                shadowColor: AppColors.blue.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isSubmitting)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  else
                    const Text('⏳', style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  Text(
                    isSubmitting
                        ? (isAmharic ? 'በመላክ ላይ…' : 'Sending…')
                        : (isAmharic ? 'ክፍያ ጠብቅ' : 'Wait for Payment'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
