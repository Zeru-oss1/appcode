import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core/app_colors.dart';
import 'forgot_pin_screen.dart';
import 'role_selection_page.dart';

class PinLoginScreen extends StatefulWidget {
  final String language;
  final VoidCallback onSuccess;
  final VoidCallback? onForgotPin;
  final String fullName;
  final String phoneNumber;

  const PinLoginScreen({
    super.key,
    required this.language,
    required this.onSuccess,
    this.onForgotPin,
    this.fullName = '',
    this.phoneNumber = '',
  });

  @override
  State<PinLoginScreen> createState() => _PinLoginScreenState();
}

class _PinLoginScreenState extends State<PinLoginScreen> {
  final List<TextEditingController> _controllers = List.generate(
    4,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());
  bool _hasError = false;

  final String _correctPin = '1234';

  @override
  void initState() {
    super.initState();
    for (var node in _focusNodes) {
      node.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (var c in _controllers) {
      c.dispose();
    }
    for (var f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _onDigitChanged(String value, int index) {
    if (_hasError) setState(() => _hasError = false);

    if (value.isNotEmpty && index < 3) {
      _focusNodes[index + 1].requestFocus();
    }
  }

  void _verifyPin(String pin) {
    if (pin.length < 4) return;
    FocusScope.of(context).unfocus();

    if (pin == _correctPin) {
      widget.onSuccess();

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => RoleSelectionPage(
            language: widget.language,
            fullName: widget.fullName,
            phoneNumber: widget.phoneNumber,
          ),
        ),
      );
    } else {
      setState(() => _hasError = true);
      for (var c in _controllers) {
        c.clear();
      }
      _focusNodes[0].requestFocus();
    }
  }

  Widget _buildPinBox(int index) {
    bool isFocused = _focusNodes[index].hasFocus;
    return Container(
      width: 55,
      height: 55,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _hasError
              ? AppColors.error
              : (isFocused ? AppColors.blue : AppColors.greyLight),
          width: isFocused ? 2 : 1.5,
        ),
      ),
      child: Center(
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          maxLength: 1,
          obscureText: true,
          obscuringCharacter: '●',
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: AppColors.blue,
          ),
          decoration: const InputDecoration(
            counterText: '',
            border: InputBorder.none,
          ),
          onChanged: (value) => _onDigitChanged(value, index),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.language == 'አማርኛ';

    return Scaffold(
      backgroundColor: AppColors.white,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.12,
              ),
              Image.asset(
                'assets/logo.png',
                width: 85,
                height: 85,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 20),
              Text(
                isAmharic ? 'ወደ መለያዎ ይግቡ' : 'Login to your account',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isAmharic ? 'የሚስጥር ቁጥር ያስገቡ' : 'Enter PIN',
                style: const TextStyle(fontSize: 14, color: AppColors.greyDark),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(4, (i) => _buildPinBox(i)),
              ),
              if (_hasError) ...[
                const SizedBox(height: 12),
                Text(
                  isAmharic ? 'የተሳሳተ ሚስጥር ቁጥር' : 'Incorrect PIN',
                  style: const TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 32),
              Container(
                width: double.infinity,
                height: 55,
                decoration: BoxDecoration(
                  color: AppColors.blue,
                  borderRadius: BorderRadius.circular(16),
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
                    borderRadius: BorderRadius.circular(16),
                    onTap: () =>
                        _verifyPin(_controllers.map((c) => c.text).join()),
                    child: Center(
                      child: Text(
                        isAmharic ? 'ይግቡ' : 'Login',
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ForgotPinScreen(
                        language: widget.language,
                        onBackToPin: () {
                          Navigator.pop(context);
                        },
                        onSendCode: (phone) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$phone ላይ OTP ተልኳል')),
                          );
                        },
                      ),
                    ),
                  );
                },
                child: Text(
                  isAmharic ? 'የሚስጥር ቁጥር ረስተዋል?' : 'Forgot PIN?',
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
    );
  }
}
