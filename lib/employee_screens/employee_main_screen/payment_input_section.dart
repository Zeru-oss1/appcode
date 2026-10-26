import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/core/app_colors.dart';

/// PayBirr - Payment Input Section (Amount, Note, Bank, "⏳ ክፍያ ጠብቅ" Button)
class PaymentInputSection extends StatelessWidget {
  final TextEditingController amountController;
  final TextEditingController noteController;
  final VoidCallback onSubmit;

  /// Task 6: banks the shop accepts (from entitlements). The employee must
  /// pick one each time — nothing is pre-selected (owner decision 2026-10-21).
  final List<String> banks;
  final String? selectedBank;
  final ValueChanged<String>? onBankSelected;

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
    this.banks = const <String>[],
    this.selectedBank,
    this.onBankSelected,
  });

  static String bankLabel(String bank, bool isAmharic) {
    switch (bank) {
      case 'telebirr':
        return isAmharic ? 'ቴሌብር' : 'telebirr';
      case 'cbe':
        return isAmharic ? 'ንግድ ባንክ (CBE)' : 'CBE';
      case 'awash':
        return isAmharic ? 'አዋሽ' : 'Awash';
      case 'dashen':
        return isAmharic ? 'ዳሽን' : 'Dashen';
      case 'boa':
        return isAmharic ? 'አቢሲኒያ' : 'BoA';
      default:
        return bank;
    }
  }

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
              // Task 6 §3j: the note is for the owner only; matching never reads it.
              hintText: isAmharic
                  ? 'ማስታወሻ ለባለቤቱ (አማራጭ) — ጫማ'
                  : 'Note for the owner (optional) — shoes',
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
          if (banks.isNotEmpty) ...[
            Divider(height: 24, color: AppColors.greyLight),
            Text(
              isAmharic
                  ? 'ደንበኛው የሚከፍልበት ባንክ *'
                  : 'Bank the customer pays with *',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.greyMedium,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final bank in banks)
                  ChoiceChip(
                    label: Text(bankLabel(bank, isAmharic)),
                    selected: selectedBank == bank,
                    onSelected: isSubmitting || onBankSelected == null
                        ? null
                        : (_) => onBankSelected!(bank),
                    selectedColor: AppColors.blue.withValues(alpha: 0.15),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(
            isAmharic
                ? 'ደንበኛው ከመክፈሉ በፊት ጥያቄውን ይላኩ።'
                : 'Send the request before the customer pays.',
            style: const TextStyle(fontSize: 12, color: AppColors.greyMedium),
          ),
          const SizedBox(height: 12),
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
