import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core/app_colors.dart';
import '../services/input_validator.dart';
import 'otp_verification_screen.dart';

class ForgotPinScreen extends StatefulWidget {
  final String language;
  final VoidCallback onBackToPin;
  final ValueChanged<String> onSendCode;

  const ForgotPinScreen({
    super.key,
    required this.language,
    required this.onBackToPin,
    required this.onSendCode,
  });

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen> {
  final TextEditingController _phoneController = TextEditingController();
  bool isLoading = false;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: AppColors.white)),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _onSendPressed() {
    bool isAmharic = widget.language == 'አማርኛ';
    String phone = _phoneController.text.trim();

    // Validate using InputValidator service
    if (!InputValidator.isValidEthiopianPhone(phone)) {
      _showError(
        isAmharic
            ? 'እባክዎ ትክክለኛ ስልክ ቁጥር ያስገቡ!'
            : 'Please enter a valid phone number!',
      );
      return;
    }

    // Clean phone for Firebase
    phone = InputValidator.cleanPhone(phone);

    FocusScope.of(context).unfocus();
    setState(() => isLoading = true);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OtpVerificationScreen(
          language: widget.language,
          phoneNumber: '+251$phone',
          onVerified: (code) {},
          onResend: () {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('ኮድ እንደገና ተልኳል')));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.language == 'አማርኛ';

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 30),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  MediaQuery.of(context).size.height -
                  MediaQuery.of(context).padding.top -
                  MediaQuery.of(context).padding.bottom,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/logo.png',
                  width: 110,
                  height: 110,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 24),
                Text(
                  isAmharic
                      ? 'የተመዘገበውን ስልክ ቁጥር ያስገቡ'
                      : 'Enter your registered phone number',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.blue,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isAmharic
                      ? 'የማረጋገጫ ኮድ ለመላክ ስልክ ቁጥርዎን ያስፈልገናል'
                      : 'We need your phone number to send a verification code',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.greyDark,
                  ),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                    color: AppColors.greyDark,
                  ),
                  decoration: InputDecoration(
                    hintText: isAmharic ? 'ስልክ ቁጥር' : 'Phone number',
                    hintStyle: const TextStyle(
                      color: AppColors.greyMedium,
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                    ),
                    counterText: '',
                    filled: true,
                    fillColor: AppColors.blue.withValues(alpha: 0.04),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: AppColors.blue.withValues(alpha: 0.20),
                        width: 1.5,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppColors.blue,
                        width: 2,
                      ),
                    ),
                    prefixIcon: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '+251',
                            style: TextStyle(
                              color: AppColors.greyDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Container(
                  width: double.infinity,
                  height: 50,
                  decoration: BoxDecoration(
                    color: AppColors.blue,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.blue.withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: isLoading ? null : _onSendPressed,
                      child: Center(
                        child: isLoading
                            ? const CircularProgressIndicator(
                                color: AppColors.white,
                              )
                            : Text(
                                isAmharic
                                    ? 'ማረጋገጫ ላክ'
                                    : 'Send Verification Code',
                                style: const TextStyle(
                                  color: AppColors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: widget.onBackToPin,
                  child: Text(
                    isAmharic ? 'ወደ ምስጥር ቁጥር ተመለስ' : 'Back to PIN',
                    style: const TextStyle(
                      color: AppColors.blue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
