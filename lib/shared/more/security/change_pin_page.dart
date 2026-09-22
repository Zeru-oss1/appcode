import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/core/app_colors.dart';
import '../../../services/app_session.dart';
import '../../../services/input_validator.dart';
import '../../../services/pin_service.dart';
import '../../../services/pin_security_service.dart';

/// PayBirr - Change PIN / ሚስጥር ቁጥር መቀየሪያ ገጽ
/// 3 Steps: Verify current PIN → Enter new PIN → Confirm new PIN
class ChangePinPage extends StatefulWidget {
  final bool isAmharic;

  const ChangePinPage({super.key, required this.isAmharic});

  @override
  State<ChangePinPage> createState() => _ChangePinPageState();
}

class _ChangePinPageState extends State<ChangePinPage> {
  // 3 steps
  int _step = 0; // 0=current, 1=new, 2=confirm

  final _currentPinCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;

  bool get isAmharic => widget.isAmharic;

  @override
  void dispose() {
    _currentPinCtrl.dispose();
    _newPinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: AppColors.white)),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Future<void> _onNext() async {
    if (_step == 0) {
      // Verify current PIN
      final pin = _currentPinCtrl.text.trim();
      if (pin.length != 4) {
        _showError(
          isAmharic
              ? 'እባክዎ የ4 አሃዝ ሚስጥር ቁጥር ያስገቡ'
              : 'Please enter your 4-digit PIN',
        );
        return;
      }

      // Verify with secure storage (local, throttled/rate-limited)
      final result = await PinService.verifyPin(pin);
      if (result.isLockedOut) {
        final minutes = ((result.remainingSeconds ?? 0) / 60).ceil();
        _showError(
          isAmharic
              ? 'በጣም ብዙ ጊዜ የተሳሳተ ሚስጥር ቁጥር ገብቷል። በ $minutes ደቂቃ ውስጥ ይሞክሩ።'
              : 'Too many incorrect attempts. Try again in $minutes minute(s).',
        );
        _currentPinCtrl.clear();
        return;
      }
      if (!result.isValid) {
        _showError(
          isAmharic ? 'ሚስጥር ቁጥሩ ትክክል አይደለም' : 'Incorrect PIN. Try again.',
        );
        _currentPinCtrl.clear();
        return;
      }
      setState(() => _step = 1);
    } else if (_step == 1) {
      // Enter new PIN
      final pin = _newPinCtrl.text.trim();
      if (!InputValidator.hasValidPinFormat(pin)) {
        _showError(InputValidator.pinLengthMessage(isAmharic: isAmharic));
        return;
      }

      // Check for weak PIN
      if (InputValidator.isWeakPIN(pin)) {
        _showError(InputValidator.weakPinMessage(isAmharic: isAmharic));
        return;
      }

      // Check if new PIN is different from old
      final currentPin = _currentPinCtrl.text.trim();
      if (pin == currentPin) {
        _showError(
          isAmharic
              ? 'አዲሱ ሚስጥር ቁጥር ከድሮው ጋር አንድ አይሁን'
              : 'New PIN must be different from the current PIN',
        );
        return;
      }
      setState(() => _step = 2);
    } else {
      // Confirm new PIN
      final newPin = _newPinCtrl.text.trim();
      final confirm = _confirmPinCtrl.text.trim();
      if (confirm.length != 4) {
        _showError(
          isAmharic ? 'እባክዎ ሚስጥር ቁጥሩን ያረጋግጡ' : 'Please confirm your PIN',
        );
        return;
      }
      if (newPin != confirm) {
        _showError(
          isAmharic
              ? 'ያስገቡት ሚስጥር ቁጥር አይመሳሰልም'
              : 'PINs do not match. Try again.',
        );
        _confirmPinCtrl.clear();
        return;
      }

      setState(() => _isLoading = true);

      try {
        // ════════════════════════════════════════════════════════
        // Keep the local secure PIN and the Firestore PBKDF2 verifier
        // in sync (same architecture used by ForgotPinScreen). The
        // remote verifier is updated FIRST so that, if it fails (e.g.
        // offline), the local PIN is NOT changed - avoiding a local vs.
        // server mismatch that would break new-device/OLD-PIN recovery.
        // ════════════════════════════════════════════════════════
        try {
          await PinSecurityService.resetPinVerifier(newPin);
        } catch (e) {
          // Self-heal legacy accounts that never got a security record
          // (e.g. created before PinSecurityService existed).
          if (e.toString().contains('No security record found')) {
            await PinSecurityService.createSecurityRecord(newPin);
          } else {
            rethrow;
          }
        }

        // Save new PIN securely on-device (bound to the current Firebase
        // account UID - defense-in-depth against account mixing)
        final currentUid = FirebaseAuth.instance.currentUser?.uid;
        await PinService.savePin(newPin, ownerUid: currentUid);

        // Keep AppSession.save() for other data
        await AppSession.save();

        if (!mounted) return;
        setState(() => _isLoading = false);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAmharic ? '✅ ሚስጥር ቁጥሩ ተቀይሯል!' : '✅ PIN changed successfully!',
              style: const TextStyle(color: AppColors.white),
            ),
            backgroundColor: AppColors.blue,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        _showError(
          isAmharic
              ? 'ሚስጥር ቁጥር ማሻሻል አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
              : 'Failed to change PIN. Please try again.',
        );
      }
    }
  }

  void _onBack() {
    if (_step == 0) {
      Navigator.pop(context);
    } else {
      setState(() {
        _step -= 1;
        if (_step == 0) _currentPinCtrl.clear();
        if (_step == 1) _confirmPinCtrl.clear();
      });
    }
  }

  // Step info
  String get _stepTitle {
    switch (_step) {
      case 0:
        return isAmharic ? 'የቀድሞ ሚስጥር ቁጥር' : 'Current PIN';
      case 1:
        return isAmharic ? 'አዲስ ሚስጥር ቁጥር' : 'New PIN';
      default:
        return isAmharic ? 'ሚስጥር ቁጥሩን ያረጋግጡ' : 'Confirm New PIN';
    }
  }

  String get _stepSubtitle {
    switch (_step) {
      case 0:
        return isAmharic
            ? 'የቀድሞዎን ሚስጥር ቁጥር ያስገቡ'
            : 'Enter your current PIN to continue';
      case 1:
        return isAmharic
            ? 'አዲስ ባለ 4 አሃዝ ሚስጥር ቁጥር ያዘጋጁ'
            : 'Create a new 4-digit PIN';
      default:
        return isAmharic
            ? 'አዲሱን ሚስጥር ቁጥር እንደገና ያስገቡ'
            : 'Re-enter your new PIN to confirm';
    }
  }

  String get _buttonLabel {
    switch (_step) {
      case 0:
        return isAmharic ? 'ቀጥል' : 'Continue';
      case 1:
        return isAmharic ? 'ቀጥል' : 'Continue';
      default:
        return isAmharic ? 'ሚስጥር ቁጥሩን ቀይር' : 'Change PIN';
    }
  }

  Widget _buildPinField({
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.greyDark,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 56,
          child: TextField(
            controller: controller,
            obscureText: obscure,
            obscuringCharacter: '●',
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlignVertical: TextAlignVertical.center,
            autofocus: true,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 10,
              color: AppColors.blue,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '• • • •',
              hintStyle: const TextStyle(
                color: AppColors.greyLight,
                fontSize: 20,
                letterSpacing: 6,
              ),
              filled: true,
              fillColor: AppColors.greyBackground,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              suffixIcon: IconButton(
                icon: Icon(
                  obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.blue,
                  size: 20,
                ),
                onPressed: onToggle,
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

  Widget _buildStepIndicator() {
    return LinearProgressIndicator(
      value: (_step + 1) / 3,
      backgroundColor: AppColors.greyLight,
      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.blue),
      minHeight: 4,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        surfaceTintColor: AppColors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          color: AppColors.black,
          onPressed: _onBack,
        ),
        title: Text(
          isAmharic ? 'ሚስጥር ቁጥር መቀየሪያ' : 'Change PIN',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.black,
          ),
        ),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: _buildStepIndicator(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    size: 34,
                    color: AppColors.blue,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Title
              Center(
                child: Text(
                  _stepTitle,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.black,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  _stepSubtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.greyDark,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 40),

              // PIN field based on step
              if (_step == 0)
                _buildPinField(
                  label: isAmharic ? 'የቀድሞ ሚስጥር ቁጥር' : 'Current PIN',
                  controller: _currentPinCtrl,
                  obscure: _obscureCurrent,
                  onToggle: () =>
                      setState(() => _obscureCurrent = !_obscureCurrent),
                )
              else if (_step == 1)
                _buildPinField(
                  label: isAmharic ? 'አዲስ ሚስጥር ቁጥር' : 'New PIN',
                  controller: _newPinCtrl,
                  obscure: _obscureNew,
                  onToggle: () => setState(() => _obscureNew = !_obscureNew),
                )
              else
                _buildPinField(
                  label: isAmharic ? 'ሚስጥር ቁጥሩን ያረጋግጡ' : 'Confirm New PIN',
                  controller: _confirmPinCtrl,
                  obscure: _obscureConfirm,
                  onToggle: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),

              const SizedBox(height: 40),

              // Continue / Save Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _onNext,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    foregroundColor: AppColors.white,
                    disabledBackgroundColor: AppColors.blue.withValues(
                      alpha: 0.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                    shadowColor: AppColors.blue.withValues(alpha: 0.3),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: AppColors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          _buttonLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              // Back button (step > 0)
              if (_step > 0) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: TextButton(
                    onPressed: _onBack,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.greyDark,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      isAmharic ? 'ወደኋላ' : 'Back',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
