import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/firebase_service.dart';
import '../services/input_validator.dart';
import '../services/pin_service.dart';
import '../services/pin_security_service.dart';
import '../owner_screens/owner_dashboard/widgets/exit_confirm_dialog.dart';
import 'role_selection_page.dart';

class ProfileSetupScreen extends StatefulWidget {
  final String language;
  final String phoneNumber;

  const ProfileSetupScreen({
    super.key,
    required this.language,
    required this.phoneNumber,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmPinController = TextEditingController();

  bool _isPinVisible = false;
  bool _isConfirmPinVisible = false;
  bool _hasProfilePicture = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _phoneController.text = widget.phoneNumber;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  void _pickImage() => setState(() => _hasProfilePicture = true);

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

  // ─── FLOW A: ProfileSetupScreen → RoleSelectionPage ───────────────────────
  // PIN ትክክለኛ ሲሆን AppSession ያስቀምጣልና ቀጥታ RoleSelectionPage ይሄዳል።
  // PinLoginScreen ይህ flow ላይ አያስፈልግም።
  Future<void> _onContinuePressed() async {
    if (_isSaving) return;
    final isAmharic = widget.language == 'አማርኛ';

    final rawName = _fullNameController.text.trim();
    final pin = _pinController.text.trim();
    final conf = _confirmPinController.text.trim();

    // Validate name
    if (rawName.isEmpty) {
      _showError(
        isAmharic ? 'እባክዎ ሙሉ ስምዎን ያስገቡ!' : 'Please enter your full name!',
      );
      return;
    }

    // Sanitize name (XSS prevention)
    final name = InputValidator.sanitizeName(rawName);

    if (name.isEmpty) {
      _showError(
        isAmharic
            ? 'ስም ልክ ያልሆነ ቁምፊዎችን ይዟል!'
            : 'Name contains invalid characters!',
      );
      return;
    }

    if (!InputValidator.isValidName(name)) {
      _showError(
        isAmharic
            ? 'ስም ቢያንስ 2 ፊደል መሆን አለበት!'
            : 'Name must be at least 2 characters!',
      );
      return;
    }

    // Validate PIN length and format
    if (!InputValidator.hasValidPinFormat(pin)) {
      _showError(InputValidator.pinLengthMessage(isAmharic: isAmharic));
      return;
    }

    // Check for weak PIN patterns
    if (InputValidator.isWeakPIN(pin)) {
      _showError(InputValidator.weakPinMessage(isAmharic: isAmharic));
      return;
    }

    if (pin != conf) {
      _showError(
        isAmharic ? 'ያስገቡት ሚስጥር ቁጥር አይመሳሰልም!' : 'The PINs do not match!',
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      // Save to Firestore
      final user = FirebaseService.currentUser;
      if (user == null) throw Exception('User not authenticated');

      // Save PIN securely (hardware-encrypted + Firestore verifier)
      await PinService.savePin(pin, ownerUid: user.uid);

      // Create Firestore security record (PBKDF2 verifier).
      // RESUME-SAFE: if the user already got this far once and came back
      // (abandoned onboarding, back-press, cleared local data), a record
      // already exists — `createSecurityRecord` would be rejected by
      // firestore.rules, so the existing verifier is reset to the PIN
      // just entered instead of creating a second record.
      if (await PinSecurityService.hasSecurityRecord()) {
        await PinSecurityService.resetPinVerifier(pin);
      } else {
        await PinSecurityService.createSecurityRecord(pin);
      }

      // Checked: without the profile the role page cannot save the role.
      final saved = await FirebaseService.createUserProfile(
        userId: user.uid,
        fullName: name,
        phoneNumber: widget.phoneNumber,
        role: 'pending', // Will be updated in RoleSelectionPage
      );
      if (!saved) throw StateError('profile not saved');

      // ✅ CRITICAL: Save Firebase user.uid to AppSession (primary identifier)
      // Save to AppSession (local storage) - NO PIN!
      AppSession.language = widget.language;
      AppSession.fullName = name;
      AppSession.phoneNumber = widget.phoneNumber;
      AppSession.authUid =
          user.uid; // ✅ NEW: Firebase Auth UID (primary identifier)
      // PIN removed from AppSession - now in secure storage
      // role is intentionally NOT set here — RoleSelectionPage sets it.
      await AppSession.save();

      print('✅ [Profile Setup] authUid saved to AppSession: ${user.uid}');

      if (!mounted) return;
      setState(() => _isSaving = false);

      // FLOW A: Go directly to RoleSelectionPage
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RoleSelectionPage(
            language: widget.language,
            fullName: name,
            phoneNumber: widget.phoneNumber,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showError(
        isAmharic
            ? 'መረጃዎን ማስቀመጥ አልተቻለም፣ እባክዎ እንደገና ይሞክሩ!'
            : 'Failed to save profile. Please try again!',
      );
    }
  }

  Widget _buildPinField({
    required TextEditingController controller,
    required String hint,
    required bool isVisible,
    required VoidCallback onToggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: !isVisible,
      keyboardType: TextInputType.number,
      maxLength: 4,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 18,
        letterSpacing: 4,
        color: AppColors.blue,
      ),
      decoration: InputDecoration(
        counterText: '',
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.greyMedium),
        prefixIcon: const Icon(Icons.lock_outline, color: AppColors.blue),
        suffixIcon: IconButton(
          icon: Icon(
            isVisible ? Icons.visibility : Icons.visibility_off,
            color: AppColors.blue,
          ),
          onPressed: onToggle,
        ),
        filled: true,
        fillColor: AppColors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.greyLight, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.blue, width: 2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.language == 'አማርኛ';

    return PopScope(
      canPop: false,
      // BACK AFTER OTP: the phone number is already verified by real
      // Firebase Phone Auth by the time this screen is reached, so back
      // must not walk backwards into the OTP/login stack. Offer to leave
      // the app instead. On the next launch the user lands on LoginPage,
      // enters the same number, and — because this profile was never
      // finished — gets a fresh real OTP and resumes registration here
      // (the existing users/{uid} document is updated, never duplicated).
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldExit = await showExitConfirmDialog(
          context: context,
          title: isAmharic ? 'መውጣት ይፈልጋሉ?' : 'Do you want to exit?',
          yesLabel: isAmharic ? 'አዎ' : 'Yes',
          noLabel: isAmharic ? 'አይ' : 'No',
        );
        if (shouldExit) SystemNavigator.pop();
      },
      child: _buildScaffold(isAmharic),
    );
  }

  Widget _buildScaffold(bool isAmharic) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.black),
        centerTitle: true,
        title: Text(
          isAmharic ? 'የግል መረጃዎን ያስገቡ' : 'Setup Profile',
          style: const TextStyle(
            color: AppColors.black,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(25.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Profile picture ──────────────────────────────────────
              Center(
                child: Stack(
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: AppColors.greyBackground,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.blue, width: 2),
                      ),
                      child: Icon(
                        _hasProfilePicture
                            ? Icons.person
                            : Icons.person_outline,
                        size: 80,
                        color: AppColors.blue,
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: _pickImage,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: AppColors.blue,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            color: AppColors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 35),

              // ── Full Name ─────────────────────────────────────────────
              Text(
                isAmharic ? 'ሙሉ ስም' : 'Full Name',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.black,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _fullNameController,
                style: const TextStyle(color: AppColors.black),
                decoration: InputDecoration(
                  hintText: isAmharic ? 'ሙሉ ስምዎን ያስገቡ' : 'Enter your full name',
                  hintStyle: const TextStyle(color: AppColors.greyMedium),
                  prefixIcon: const Icon(Icons.person, color: AppColors.blue),
                  filled: true,
                  fillColor: AppColors.greyBackground,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.greyLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.blue,
                      width: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ── Phone (read-only) ─────────────────────────────────────
              Text(
                isAmharic ? 'ስልክ ቁጥር' : 'Phone Number',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.black,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _phoneController,
                readOnly: true,
                style: const TextStyle(color: AppColors.greyDark),
                decoration: InputDecoration(
                  prefixIcon: const Icon(
                    Icons.phone_locked,
                    color: AppColors.blue,
                  ),
                  filled: true,
                  fillColor: AppColors.greyLight.withValues(alpha: 0.5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ── PIN ───────────────────────────────────────────────────
              Text(
                isAmharic ? '4 አሃዝ ሚስጥር ቁጥር ያስገቡ' : 'Enter 4-digit PIN',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.black,
                ),
              ),
              const SizedBox(height: 8),
              _buildPinField(
                controller: _pinController,
                hint: '****',
                isVisible: _isPinVisible,
                onToggle: () => setState(() => _isPinVisible = !_isPinVisible),
              ),
              const SizedBox(height: 20),

              // ── Confirm PIN ───────────────────────────────────────────
              Text(
                isAmharic ? 'ሚስጥር ቁጥር ያረጋግጡ' : 'Confirm PIN',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.black,
                ),
              ),
              const SizedBox(height: 8),
              _buildPinField(
                controller: _confirmPinController,
                hint: '****',
                isVisible: _isConfirmPinVisible,
                onToggle: () => setState(
                  () => _isConfirmPinVisible = !_isConfirmPinVisible,
                ),
              ),
              const SizedBox(height: 40),

              // ── Continue button ───────────────────────────────────────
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
                    onTap: _isSaving ? null : _onContinuePressed,
                    child: Center(
                      child: _isSaving
                          ? const CircularProgressIndicator(
                              color: AppColors.white,
                              strokeWidth: 2,
                            )
                          : Text(
                              isAmharic ? 'ቀጥል' : 'Continue',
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
            ],
          ),
        ),
      ),
    );
  }
}
