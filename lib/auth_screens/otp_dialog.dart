import 'dart:async';
import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';

class OTPDialogWidget extends StatefulWidget {
  final Color primaryColor;
  final String language;
  final Function(String) onVerify;
  final VoidCallback onResend;

  const OTPDialogWidget({
    super.key,
    required this.primaryColor,
    required this.language,
    required this.onVerify,
    required this.onResend,
  });

  @override
  State<OTPDialogWidget> createState() => _OTPDialogWidgetState();
}

class _OTPDialogWidgetState extends State<OTPDialogWidget> {
  final TextEditingController _otpController = TextEditingController();
  Timer? _timer;
  int _start = 300; // 5 minutes

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    setState(() {
      _start = 300;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_start == 0) {
        if (mounted) {
          setState(() {
            timer.cancel();
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _start--;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool isExpired = _start == 0;
    int minutes = _start ~/ 60;
    int seconds = _start % 60;
    String timeString =
        '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    bool isAmharic = widget.language == 'አማርኛ';

    String titleText = isAmharic ? 'የማረጋገጫ ኮድ' : 'Verification Code';
    String descText = isAmharic
        ? 'የተላከልዎትን ማረጋገጫ ኮድ ያስገቡ'
        : 'Enter the verification code sent to your phone';
    String expiredText = isAmharic ? 'ጊዜው አልፎበታል' : 'Code Expired';
    String cancelText = isAmharic ? 'ሰርዝ' : 'Cancel';
    String verifyText = isAmharic ? 'አረጋግጥ' : 'Verify';
    String resendText = isAmharic ? 'ደግመህ ላክ' : 'Resend Code';

    return AlertDialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      title: Text(
        titleText,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 20,
          color: AppColors.black,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            descText,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.greyDark,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: isExpired
                  ? AppColors.error.withValues(alpha: 0.08)
                  : AppColors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              isExpired ? expiredText : timeString,
              style: TextStyle(
                fontSize: isExpired ? 16 : 28,
                fontWeight: FontWeight.bold,
                color: isExpired ? AppColors.error : AppColors.blue,
                letterSpacing: isExpired ? 0 : 2,
              ),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            enabled: !isExpired,
            autofocus: true,
            style: const TextStyle(
              fontSize: 24,
              letterSpacing: 8,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
            decoration: InputDecoration(
              counterText: "",
              hintText: "••••••",
              hintStyle: const TextStyle(
                letterSpacing: 6,
                color: AppColors.greyMedium,
              ),
              fillColor: AppColors.greyBackground,
              filled: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppColors.greyLight, width: 1.5),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppColors.greyLight, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppColors.blue, width: 2),
              ),
            ),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            cancelText,
            style: const TextStyle(
              color: AppColors.greyMedium,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ),
        if (isExpired)
          ElevatedButton(
            onPressed: () {
              _otpController.clear();
              _startTimer();
              widget.onResend();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              resendText,
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          )
        else
          ElevatedButton(
            onPressed: () {
              String code = _otpController.text.trim();
              if (code.isNotEmpty) {
                widget.onVerify(code);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              verifyText,
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ),
      ],
    );
  }
}
