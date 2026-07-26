import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// PayBirr - Payment Input Section (Amount, Note, "⏳ ክፍያ ጠብቅ" Button)
class PaymentInputSection extends StatelessWidget {
  final TextEditingController amountController;
  final TextEditingController noteController;
  final VoidCallback onSubmit;
  final bool isAmharic;

  const PaymentInputSection({
    super.key,
    required this.amountController,
    required this.noteController,
    required this.onSubmit,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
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
              fontWeight: FontWeight.bold,
              color: Color(0xFF111827),
            ),
            decoration: InputDecoration(
              hintText: '0.00 ብር',
              hintStyle: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade300,
              ),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          const Divider(height: 24),
          TextField(
            controller: noteController,
            maxLines: 1,
            style: const TextStyle(fontSize: 14, color: Color(0xFF111827)),
            decoration: InputDecoration(
              hintText: isAmharic
                  ? 'የደንበኛ ስም ወይም ማስታወሻ (ለምሳሌ፦ አበበ, 2 ዘይት)'
                  : 'Customer name or note (e.g. Abebe, 2 oil)',
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
              prefixIcon: Icon(Icons.edit_note, color: Colors.grey.shade400),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: onSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0052CC),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('⏳', style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  Text(
                    isAmharic ? 'ክፍያ ጠብቅ' : 'Wait for Payment',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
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
