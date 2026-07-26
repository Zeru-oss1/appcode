import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';

class OTPDialogWidget extends StatefulWidget {
  final Color primaryColor;
  final String language;
  final Function(String) onVerify;

  const OTPDialogWidget({
    super.key,
    required this.primaryColor,
    required this.language,
    required this.onVerify,
  });

  @override
  State<OTPDialogWidget> createState() => _OTPDialogWidgetState();
}

class _OTPDialogWidgetState extends State<OTPDialogWidget> {
  final TextEditingController _otpController = TextEditingController();
  Timer? _timer;
  int _start = 90;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_start == 0) {
        setState(() {
          timer.cancel();
        });
      } else {
        setState(() {
          _start--;
        });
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

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        isAmharic ? 'የ SMS ኮድ' : 'SMS Code',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isAmharic
                ? 'ወደ ስልክዎ የተላከውን ባለ 6-አሃዝ ኮድ ያስገቡ'
                : 'Enter the 6-digit code sent to your phone',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 15),
          Text(
            isExpired
                ? (isAmharic ? 'ጊዜው አልፎበታል' : 'Code Expired')
                : timeString,
            style: TextStyle(
              fontSize: isExpired ? 18 : 28,
              fontWeight: FontWeight.bold,
              color: isExpired ? AppColors.error : widget.primaryColor,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            enabled: !isExpired,
            style: const TextStyle(
              fontSize: 24,
              letterSpacing: 8,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              counterText: "",
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: widget.primaryColor, width: 2),
              ),
            ),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            isAmharic ? 'ሰርዝ' : 'Cancel',
            style: const TextStyle(color: AppColors.greyMedium),
          ),
        ),
        if (!isExpired)
          ElevatedButton(
            onPressed: () => widget.onVerify(_otpController.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.primaryColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              isAmharic ? 'አረጋግጥ' : 'Verify',
              style: const TextStyle(color: AppColors.white),
            ),
          )
        else
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              isAmharic ? 'ዝጋ' : 'Close',
              style: const TextStyle(color: AppColors.white),
            ),
          ),
      ],
    );
  }
}
