import 'package:flutter/material.dart';
import '../more_theme.dart';

// ***** ስልክ ቁጥር ቀይር - New Number -> OTP -> Confirm (Logout አያድርግም) *****
// Demo OTP: 0000
Future<void> showChangePhoneSheet(
  BuildContext context, {
  required bool isAmharic,
  required String currentPhone,
  required ValueChanged<String> onPhoneUpdated,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (context) => _ChangePhoneFlow(
      isAmharic: isAmharic,
      currentPhone: currentPhone,
      onPhoneUpdated: onPhoneUpdated,
    ),
  );
}

class _ChangePhoneFlow extends StatefulWidget {
  final bool isAmharic;
  final String currentPhone;
  final ValueChanged<String> onPhoneUpdated;

  const _ChangePhoneFlow({
    required this.isAmharic,
    required this.currentPhone,
    required this.onPhoneUpdated,
  });

  @override
  State<_ChangePhoneFlow> createState() => _ChangePhoneFlowState();
}

class _ChangePhoneFlowState extends State<_ChangePhoneFlow> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  bool _otpSent = false;

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAmharic ? 'ስልክ ቁጥር ቀይር' : 'Change Phone Number',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'የአሁኑ ቁጥር: ${widget.currentPhone}'
                : 'Current number: ${widget.currentPhone}',
            style: const TextStyle(
              fontSize: 12,
              color: MoreTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          if (!_otpSent) ...[
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: isAmharic ? 'አዲስ ስልክ ቁጥር' : 'New phone number',
                filled: true,
                fillColor: const Color(0xFFF8F9FA),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _phoneController.text.trim().isEmpty
                    ? null
                    : () => setState(() => _otpSent = true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: MoreTheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(MoreTheme.buttonRadius),
                  ),
                ),
                child: Text(
                  isAmharic ? 'OTP ላክ' : 'Send OTP',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ] else ...[
            Text(
              isAmharic
                  ? 'ወደ ${_phoneController.text} የተላከውን ኮድ ያስገቡ (Demo: 0000)'
                  : 'Enter the code sent to ${_phoneController.text} (Demo: 0000)',
              style: const TextStyle(
                fontSize: 12.5,
                color: MoreTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _otpController,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: InputDecoration(
                hintText: 'OTP',
                counterText: '',
                filled: true,
                fillColor: const Color(0xFFF8F9FA),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () {
                  if (_otpController.text == '0000') {
                    widget.onPhoneUpdated(_phoneController.text.trim());
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isAmharic ? 'ስልክ ቁጥርዎ ተቀይሯል' : 'Phone number updated',
                        ),
                        backgroundColor: const Color(0xFF16A34A),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isAmharic ? 'የተሳሳተ ኮድ' : 'Incorrect code',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: MoreTheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(MoreTheme.buttonRadius),
                  ),
                ),
                child: Text(
                  isAmharic ? 'አረጋግጥ' : 'Verify',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
