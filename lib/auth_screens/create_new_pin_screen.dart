import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/input_validator.dart';
import '../services/pin_service.dart';
import 'pin_login_screen.dart';

class CreateNewPinScreen extends StatefulWidget {
  final String language;

  const CreateNewPinScreen({super.key, required this.language});

  @override
  State<CreateNewPinScreen> createState() => _CreateNewPinScreenState();
}

class _CreateNewPinScreenState extends State<CreateNewPinScreen> {
  final TextEditingController _newPinController = TextEditingController();
  final TextEditingController _confirmPinController = TextEditingController();

  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool isLoading = false;

  @override
  void dispose() {
    _newPinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(color: AppColors.white)),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _onSavePressed() async {
    bool isAmharic = widget.language == 'አማርኛ';
    final newPin = _newPinController.text.trim();
    final confirmPin = _confirmPinController.text.trim();

    // Length validation
    if (!InputValidator.hasValidPinFormat(newPin)) {
      _showError(InputValidator.pinLengthMessage(isAmharic: isAmharic));
      return;
    }

    if (confirmPin.length != 4) {
      _showError(
        isAmharic ? 'እባክዎ ኮዱን እንደገና ያረጋግጡ!' : 'Please confirm your PIN!',
      );
      return;
    }

    // Weak PIN check
    if (InputValidator.isWeakPIN(newPin)) {
      _showError(InputValidator.weakPinMessage(isAmharic: isAmharic));
      return;
    }

    // Match validation
    if (newPin != confirmPin) {
      _showError(
        isAmharic ? 'ያስገቡት ኮድ አይመሳሰልም!' : 'The PINs you entered do not match!',
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      // Save new PIN securely using PinService (bound to the current
      // Firebase account UID — defense-in-depth against account mixing)
      await PinService.savePin(
        newPin,
        ownerUid: FirebaseAuth.instance.currentUser?.uid,
      );
      await AppSession.save();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (context) =>
              PinLoginScreen(language: widget.language, onSuccess: () {}),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);

      // Show error
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.language == 'አማርኛ'
                  ? 'ሚስጥር ቁጥር ማስቀመጥ አልተቻለም!'
                  : 'Failed to save PIN!',
              style: const TextStyle(color: AppColors.white),
            ),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Widget _buildPinInput({
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggleObscure,
  }) {
    bool isAmharic = widget.language == 'አማርኛ';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: AppColors.black,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 55,
          child: TextField(
            controller: controller,
            obscureText: obscure,
            obscuringCharacter: '●',
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlignVertical: TextAlignVertical.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 4,
              color: AppColors.blue,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: isAmharic ? '4 አሃዝ' : '4 digits',
              hintStyle: const TextStyle(
                color: AppColors.greyMedium,
                fontSize: 13,
                fontWeight: FontWeight.w400,
                letterSpacing: 0,
              ),
              filled: true,
              fillColor: AppColors.greyBackground,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              suffixIcon: IconButton(
                icon: Icon(
                  obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.blue,
                  size: 20,
                ),
                onPressed: onToggleObscure,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppColors.greyLight,
                  width: 1.5,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.blue, width: 2),
              ),
            ),
          ),
        ),
      ],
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
              SizedBox(height: MediaQuery.of(context).size.height * 0.08),
              Image.asset(
                'assets/logo.png',
                width: 90,
                height: 90,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 20),
              Text(
                isAmharic ? 'አዲስ ሚስጥር ቁጥር ያስገቡ' : 'Enter New PIN',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isAmharic ? 'አዲስ ባለ 4 አሃዝ ኮድ ያዘጋጁ' : 'Create a new 4-digit PIN',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
              ),
              const SizedBox(height: 32),
              _buildPinInput(
                label: isAmharic ? 'አዲስ PIN' : 'New PIN',
                controller: _newPinController,
                obscure: _obscureNew,
                onToggleObscure: () =>
                    setState(() => _obscureNew = !_obscureNew),
              ),
              const SizedBox(height: 20),
              _buildPinInput(
                label: isAmharic ? 'በድጋሜ ያረጋግጡ' : 'Confirm PIN',
                controller: _confirmPinController,
                obscure: _obscureConfirm,
                onToggleObscure: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              const SizedBox(height: 32),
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
                    onTap: isLoading ? null : _onSavePressed,
                    child: Center(
                      child: isLoading
                          ? const CircularProgressIndicator(
                              color: AppColors.white,
                            )
                          : Text(
                              isAmharic ? 'ሚስጥር ቁጥር አስቀምጥ' : 'Save PIN',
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
            ],
          ),
        ),
      ),
    );
  }
}
