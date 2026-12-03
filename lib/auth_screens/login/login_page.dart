import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/core/app_colors.dart';
import '../../services/firebase_service.dart';
import '../../services/app_session.dart';
import '../../services/pin_service.dart';
import '../pin_login_screen.dart';
import 'otp_verification_screen.dart';
import 'contact_support_page.dart';

/// PR 2: why this phone was signed out (empty number box, OTP + PIN needed).
enum LoginSecurityNotice { simChanged, tooManyWrongPins }

class LoginPage extends StatefulWidget {
  /// O14 / O22: opened from "Forgot PIN?" on the PIN screen. Always sends a
  /// real OTP, only for the locked account's own number, and leads to a
  /// new PIN. The current PIN stays valid until the new one is saved.
  final bool pinRecovery;

  /// PR 1: non-null when this owner phone was signed out because another phone
  /// activated the account (foreground listener or background notification tap).
  final String? displacedByDeviceLabel;

  /// PR 2: opened by «አፑን ቆልፍ» (owner). Capture keeps running; the remembered
  /// number is shown masked and «ቀጥል» goes straight to the PIN screen.
  final bool appLock;

  /// PR 2: security sign-out reason shown above the empty number box.
  final LoginSecurityNotice? securityNotice;

  const LoginPage({
    super.key,
    this.pinRecovery = false,
    this.displacedByDeviceLabel,
    this.appLock = false,
    this.securityNotice,
  });

  /// PR 2: `+2519XXXXXXXX` → `9******89` (shown after the fixed +251 prefix).
  /// null when the remembered number is not a valid Ethiopian mobile number.
  @visibleForTesting
  static String? maskOwnerPhone(String e164) {
    if (!RegExp(r'^\+2519\d{8}$').hasMatch(e164)) return null;
    final local = e164.substring(4);
    return '${local[0]}******${local.substring(7)}';
  }

  @override
  State<LoginPage> createState() => _LoginPageState();
}

/// PR 2: while the masked number is shown, ANY edit (Back, a digit, paste)
/// clears the whole box; the owner must then type the full number. The masked
/// text itself is never sent anywhere.
@visibleForTesting
class MaskedPhoneGuardFormatter extends TextInputFormatter {
  MaskedPhoneGuardFormatter({required this.isMasked, required this.onUnmask});

  final bool Function() isMasked;
  final VoidCallback onUnmask;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!isMasked() || newValue.text == oldValue.text) return newValue;
    onUnmask();
    return TextEditingValue.empty;
  }
}

class _LoginPageState extends State<LoginPage> {
  // Keep the language the user already chose (e.g. back from role selection).
  String selectedLanguage = AppSession.language == 'English'
      ? 'English'
      : 'አማርኛ';
  final TextEditingController _phoneController = TextEditingController();
  bool isLoading = false;
  bool _displacementDialogShown = false;
  bool _masked = false;

  final Map<String, Map<String, String>> texts = {
    'አማርኛ': {
      'hint': 'ስልክ ቁጥር ያስገቡ',
      'button': 'ቀጥል',
      'login_title': 'ይግቡ',
      'tagline1': 'ለቢዝነስዎ ቅልጥፍና እና አመቺነት',
      'tagline2': 'የቢዝነስ ባለቤቱ ንግዱን የሚቆጣጠርበት እና ሰራተኛው የባለቤቱን ዋና ሂሳብ ሳያይ በሞባይል የተከፈሉ ክፍያዎችን በራሱ የሚያረጋግጥበት ነው።',
      'read_more': 'ተጨማሪ ያንብቡ',
      'help': 'እገዛ',
      'close': 'ዝጋ',
      'invalid_phone': 'እባክዎ ትክክለኛ ስልክ ቁጥር ያስገቡ!',
      'error': 'ስህተት አጋጥሟል: ',
      'invalid_otp': 'ያስገቡት ኮድ ትክክል አይደለም!',
      'recovery_title': 'PIN ዳግም ማስጀመር',
      'recovery_wrong_phone':
          'ይህ የዚህ መለያ ስልክ ቁጥር አይደለም። እባክዎ የመለያዎን ስልክ ቁጥር ያስገቡ።',
      'back': 'ተመለስ',
    },
    'English': {
      'hint': 'Enter Phone Number',
      'button': 'Next',
      'login_title': 'Login',
      'tagline1': 'For your business\'s efficiency and convenience',
      'tagline2': 'Where the business owner oversees operations, and employees can verify mobile payments themselves without seeing the owner\'s main account.',
      'read_more': 'Read more',
      'help': 'Help',
      'close': 'Close',
      'invalid_phone': 'Please enter a valid phone number!',
      'error': 'An error occurred: ',
      'invalid_otp': 'The code you entered is incorrect!',
      'recovery_title': 'Reset PIN',
      'recovery_wrong_phone': 'This is not this account\'s phone number. Please enter your account\'s number.',
      'back': 'Back',
    },
  };

  @override
  void initState() {
    super.initState();
    // Recovery: prefill the locked account's number (+2519XXXXXXXX → 09…).
    // Never prefill when displaced by another owner phone (OTP required).
    final phone = AppSession.phoneNumber;
    if (widget.displacedByDeviceLabel == null &&
        widget.pinRecovery &&
        phone.startsWith('+251') &&
        phone.length == 13) {
      _phoneController.text = '0${phone.substring(4)}';
    }
    // PR 2 App Lock: masked remembered number (never after a security sign-out).
    if (widget.appLock &&
        !widget.pinRecovery &&
        widget.displacedByDeviceLabel == null &&
        widget.securityNotice == null) {
      final masked = LoginPage.maskOwnerPhone(phone);
      if (masked != null) {
        _masked = true;
        _phoneController.text = masked;
      }
    }
    if (widget.displacedByDeviceLabel != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_displacementDialogShown) {
          _displacementDialogShown = true;
          _showDisplacedSecurityDialog();
        }
      });
    }
  }

  void _showDisplacedSecurityDialog() {
    final isAmharic = selectedLanguage == 'አማርኛ';
    final device = (widget.displacedByDeviceLabel ?? '').trim().isEmpty
        ? (isAmharic ? 'ሌላ ስልክ' : 'another phone')
        : widget.displacedByDeviceLabel!.trim();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isAmharic
                    ? 'መለያዎ በሌላ ስልክ ተከፍቷል'
                    : 'Account opened on another phone',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          isAmharic
              ? 'መለያዎ በአዲስ ስልክ ($device) ላይ ስለተከፈተ በዚህ ስልክ ክፍያ ማንበብና ማጋራት ወዲያው ቆሟል።\n\n'
                    'እርስዎ ካልሆኑ፦\n'
                    '1. ወዲያው ለሰራተኛዎ ይደውሉና እስኪያስተካክሉ ድረስ በPayBirr ክፍያ እንዳይቀበል ይንገሩት።\n'
                    '2. ስልክ ቁጥርዎን እዚህ አስገብተው በOTP + PIN እንደገና ይግቡ — ሲገቡ ሌላው ስልክ ወዲያው ከሰርቨር ይዘጋል።'
              : 'Your account was activated on a new phone ($device), so payment capture and sharing have stopped on this phone.\n\n'
                    'If this was not you:\n'
                    '1. Immediately tell your employee not to accept PayBirr payments until you secure your account.\n'
                    '2. Enter your phone number here and sign in with OTP + PIN to immediately lock out the other phone.',
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              isAmharic ? 'ተረድቻለሁ (በOTP ልግባ)' : 'Understood (Sign in with OTP)',
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(color: AppColors.white),
          ),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// Same trusted device AND same account → PIN only, no OTP (see _sendOTP).
  Future<bool> _isSameTrustedAccount(
    User? currentUser,
    String fullPhone,
  ) async {
    if (currentUser == null) return false;
    final hasLocalPin = await PinService.hasPinForUid(currentUser.uid);
    return hasLocalPin &&
        AppSession.fullName.isNotEmpty &&
        AppSession.phoneNumber.isNotEmpty &&
        AppSession.phoneNumber == fullPhone &&
        currentUser.phoneNumber == fullPhone &&
        AppSession.authUid.isNotEmpty &&
        AppSession.authUid == currentUser.uid;
  }

  void _openPinScreen(String fullPhone) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => PinLoginScreen(
          language: selectedLanguage,
          fullName: AppSession.fullName,
          phoneNumber: fullPhone,
          onSuccess: () {},
        ),
      ),
    );
  }

  void _unmask() {
    _masked = false;
    _phoneController.clear();
    if (mounted) setState(() {});
  }

  /// PR 2: «ቀጥል» on the masked App Lock number. The real number comes from
  /// AppSession, never from the box. If the session is no longer trusted
  /// (e.g. signed out meanwhile), the box is cleared and the full number is
  /// required — no OTP is ever sent to a hidden number.
  Future<void> _continueFromAppLock() async {
    final fullPhone = AppSession.phoneNumber;
    final trusted = await _isSameTrustedAccount(
      FirebaseAuth.instance.currentUser,
      fullPhone,
    );
    if (!mounted) return;
    if (trusted) {
      _openPinScreen(fullPhone);
      return;
    }
    _unmask();
    _showSnack(
      selectedLanguage == 'አማርኛ'
          ? 'እባክዎ ሙሉ ስልክ ቁጥርዎን ይጻፉ።'
          : 'Please type your full phone number.',
    );
  }

  /// PR 2: owner-approved wording for a security sign-out.
  String _securityNoticeText(LoginSecurityNotice notice) {
    final am = selectedLanguage == 'አማርኛ';
    switch (notice) {
      case LoginSecurityNotice.simChanged:
        return am
            ? 'አዲስ መለያ ወይም ሲም ገብቷል እባክዎ እንደገና ይግቡ'
            : 'A new account or SIM was inserted. Please sign in again.';
      case LoginSecurityNotice.tooManyWrongPins:
        return am
            ? 'ብዙ ጊዜ የተሳሳተ PIN ስለገባ ለደህንነት ወጥተዋል። እባክዎ በOTP + PIN እንደገና ይግቡ'
            : 'Too many wrong PINs, so you were signed out for safety. Please sign in again with OTP + PIN.';
    }
  }

  void _sendOTP() async {
    if (_masked) {
      await _continueFromAppLock();
      return;
    }
    final raw = _phoneController.text.trim();

    bool isValid = false;

    // 9 ብሎ ከጀመረ 9 ቁጥር መሆን አለበት፣ 0 ብሎ ከጀመረ 10 ቁጥር መሆን አለበት
    if (raw.startsWith('9') && raw.length == 9) {
      isValid = true;
    } else if (raw.startsWith('0') && raw.length == 10) {
      isValid = true;
    }

    // ከላይ ከተሰጠው ውጪ ከሆነ ስህተት ያሳያል
    if (!isValid) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              texts[selectedLanguage]!['invalid_phone']!,
              style: const TextStyle(color: AppColors.white),
            ),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    // Normalize to +251 format:
    // "09XXXXXXXX" (10 digits, starts with 0) → strip leading '0' → "+2519XXXXXXXX"
    // "9XXXXXXXX"  (9 digits, starts with 9) → use as-is  → "+2519XXXXXXXX"
    final localPart = raw.startsWith('0') ? raw.substring(1) : raw;
    final fullPhone = '+251$localPart';

    // ════════════════════════════════════════════════════════════
    // SAME TRUSTED DEVICE CHECK (Rule 2: Fail Closed if uncertain)
    // ════════════════════════════════════════════════════════════
    // Only App Lock keeps Firebase Auth signed in on purpose (G1 owner /
    // O28 employee); a full logout calls signOut() and falls through to OTP.
    // The live session here usually comes from App Lock. This is also
    // the screen the user lands on after backing out of the app from an
    // onboarding step. If ALL of the following hold, this is the SAME
    // trusted device AND the same account, so no OTP is sent - the user
    // just re-enters their local PIN and is put back exactly where they
    // left off (PinLoginScreen routes by AppSession.role, falling back to
    // RoleSelectionPage when onboarding was never finished):
    //
    //   1. a live Firebase session exists on this device,
    //   2. the phone number just typed matches the cached one,
    //   3. the cached authUid matches that live Firebase session,
    //   4. a local PIN exists AND is bound to that very same uid
    //      (hasPinForUid - never another account's PIN), and
    //   5. the cached profile is complete (a name was stored), i.e. the
    //      user actually got past Profile Setup. An unfinished profile is
    //      NOT trusted - it falls through to a real OTP.
    //
    // Any mismatch or missing piece falls through to real OTP (fail closed).
    // O14: PIN recovery never takes this shortcut (it would only reopen the
    // PIN screen) and is limited to the locked account's own number.
    if (widget.pinRecovery &&
        (AppSession.phoneNumber.isEmpty ||
            fullPhone != AppSession.phoneNumber)) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              texts[selectedLanguage]!['recovery_wrong_phone']!,
              style: const TextStyle(color: AppColors.white),
            ),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final currentUser = FirebaseAuth.instance.currentUser;
    final isSameTrustedAccount =
        !widget.pinRecovery &&
        await _isSameTrustedAccount(currentUser, fullPhone);

    if (isSameTrustedAccount) {
      debugPrint(
        '[LoginPage] Same trusted device/account detected - skipping OTP',
      );
      if (!mounted) return;
      _openPinScreen(fullPhone);
      return;
    }

    // PR 2: someone types ANOTHER number while this owner is still signed in
    // (e.g. on the App Lock screen) → stop the old owner's capture with a full
    // sign-out BEFORE any OTP starts.
    if (!widget.pinRecovery &&
        currentUser != null &&
        AppSession.role == 'owner' &&
        (currentUser.phoneNumber ?? '') != fullPhone) {
      setState(() => isLoading = true);
      final res = await AppSession.signOutFully(clearRememberedPhone: true);
      if (!mounted) return;
      if (!res.firebaseSignedOut) {
        setState(() => isLoading = false);
        _showSnack(
          selectedLanguage == 'አማርኛ'
              ? 'መውጣት አልተሳካም። እባክዎ እንደገና ይሞክሩ።'
              : 'Sign out failed. Please try again.',
        );
        return;
      }
    }

    setState(() {
      isLoading = true;
    });

    // Send OTP via Firebase
    await FirebaseService.sendOTP(
      phoneNumber: fullPhone,
      onCodeSent: (verificationId) {
        if (!mounted) return;
        setState(() {
          isLoading = false;
        });

        // Navigate with verificationId
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => OTPVerificationScreen(
              language: selectedLanguage,
              phoneNumber: fullPhone,
              verificationId: verificationId,
              pinRecovery: widget.pinRecovery,
            ),
          ),
        );
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          isLoading = false;
        });

        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(
                '${texts[selectedLanguage]!['error']!}$error',
                style: const TextStyle(color: AppColors.white),
              ),
              backgroundColor: AppColors.black,
              behavior: SnackBarBehavior.floating,
            ),
          );
      },
    );
  }

  void _openHelpPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ContactSupportPage(language: selectedLanguage),
      ),
    );
  }

  Future<void> _openReadMore() async {
    final Uri uri = Uri.parse('https://paybirr.com');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      debugPrint('Could not launch read more URL');
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryColor = AppColors.blue;

    return Scaffold(
      backgroundColor: AppColors.white,
      body: Column(
        children: [
          // ============================================================
          // 1. የላይኛው ክፍል (Logo, Help, Language)
          // ============================================================
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      // Recovery: a back arrow in the logo's place (same size,
                      // so narrow screens do not overflow).
                      if (widget.pinRecovery)
                        SizedBox(
                          width: 35,
                          height: 35,
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            tooltip: texts[selectedLanguage]!['back'],
                            icon: Icon(Icons.arrow_back, color: primaryColor),
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        )
                      else
                        // ✅ ሎጎው ከ እገዛ አጠገብ በግራ ጥግ ገብቷል
                        Container(
                          width: 35,
                          height: 35,
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: primaryColor.withValues(alpha: 0.15),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(5.0),
                            child: Image.asset(
                              'assets/logo.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: () => _openHelpPage(context),
                        icon: Icon(
                          Icons.help_outline,
                          color: primaryColor,
                          size: 18,
                        ),
                        label: Text(
                          texts[selectedLanguage]!['help']!,
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: DropdownButton<String>(
                      value: selectedLanguage,
                      dropdownColor: AppColors.white,
                      underline: const SizedBox(),
                      icon: Icon(Icons.language, color: primaryColor, size: 20),
                      style: TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.bold,
                      ),
                      items: ['አማርኛ', 'English']
                          .map(
                            (String value) => DropdownMenuItem<String>(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (String? newValue) =>
                          setState(() => selectedLanguage = newValue!),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 10),

          // ============================================================
          // 2. ዋናው ይዘት
          // ============================================================
          Expanded(
            child: SafeArea(
              bottom: false,
              top: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 25.0),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          children: [
                            // ✅ ይሄ Expanded ስልክ መፃፊያው እና PayBirr ፅሁፉን በትክክል Center ያደርገዋል
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (widget.displacedByDeviceLabel !=
                                      null) ...[
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      margin: const EdgeInsets.only(bottom: 18),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF3CD),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFFFFC107),
                                        ),
                                      ),
                                      child: InkWell(
                                        onTap: _showDisplacedSecurityDialog,
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Icon(
                                              Icons.info_outline,
                                              color: Color(0xFF856404),
                                              size: 20,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                selectedLanguage == 'አማርኛ'
                                                    ? 'መለያዎ በአዲስ ስልክ (${widget.displacedByDeviceLabel}) ላይ ስለተከፈተ እዚህ ክፍያ ማጋራት ቆሟል። መልሰው ለማንቃት በOTP ይግቡ።'
                                                    : 'Account opened on (${widget.displacedByDeviceLabel}). Sign in with OTP to reactivate this phone.',
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  color: Color(0xFF533F03),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (widget.securityNotice != null)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      margin: const EdgeInsets.only(bottom: 18),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF3CD),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFFFFC107),
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Icon(
                                            Icons.sim_card_alert_outlined,
                                            color: Color(0xFF856404),
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              _securityNoticeText(
                                                widget.securityNotice!,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: Color(0xFF533F03),
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  RichText(
                                    text: const TextSpan(
                                      children: [
                                        TextSpan(
                                          text: 'Pay',
                                          style: TextStyle(
                                            fontSize: 34,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.blue,
                                          ),
                                        ),
                                        TextSpan(
                                          text: 'Birr',
                                          style: TextStyle(
                                            fontSize: 34,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF4CAF50),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  Text(
                                    texts[selectedLanguage]!['tagline1']!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.black,
                                    ),
                                  ),
                                  const SizedBox(height: 25),

                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        texts[selectedLanguage]![widget
                                                .pinRecovery
                                            ? 'recovery_title'
                                            : 'login_title']!,
                                        style: TextStyle(
                                          fontSize: 30,
                                          fontWeight: FontWeight.bold,
                                          color: primaryColor,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        width: 50,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: AppColors.blue,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 15),

                                      Container(
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          color: AppColors.white,
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.black.withValues(
                                                alpha: 0.07,
                                              ),
                                              blurRadius: 24,
                                              offset: const Offset(0, 10),
                                            ),
                                          ],
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(18.0),
                                          child: Column(
                                            children: [
                                              TextField(
                                                controller: _phoneController,
                                                keyboardType:
                                                    TextInputType.phone,
                                                maxLength: 10,
                                                inputFormatters: [
                                                  MaskedPhoneGuardFormatter(
                                                    isMasked: () => _masked,
                                                    onUnmask: () {
                                                      _masked = false;
                                                      WidgetsBinding.instance
                                                          .addPostFrameCallback(
                                                            (_) {
                                                              if (mounted) {
                                                                setState(() {});
                                                              }
                                                            },
                                                          );
                                                    },
                                                  ),
                                                  FilteringTextInputFormatter
                                                      .digitsOnly,
                                                ],
                                                style: const TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: 1,
                                                  color: AppColors.greyDark,
                                                ),
                                                decoration: InputDecoration(
                                                  hintText:
                                                      texts[selectedLanguage]!['hint'],
                                                  hintStyle: TextStyle(
                                                    color: AppColors.greyLight,
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w400,
                                                  ),
                                                  counterText: "",
                                                  filled: true,
                                                  fillColor: primaryColor
                                                      .withValues(alpha: 0.04),
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 14,
                                                        horizontal: 12,
                                                      ),
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              17,
                                                            ),
                                                        borderSide: BorderSide(
                                                          color: primaryColor
                                                              .withValues(
                                                                alpha: 0.20,
                                                              ),
                                                          width: 1.5,
                                                        ),
                                                      ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              17,
                                                            ),
                                                        borderSide: BorderSide(
                                                          color: primaryColor,
                                                          width: 2,
                                                        ),
                                                      ),
                                                  prefixIcon: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 14.0,
                                                        ),
                                                    child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        Text(
                                                          '+251',
                                                          style:
                                                              const TextStyle(
                                                                color: AppColors
                                                                    .greyDark,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                fontSize: 18,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 17),

                                              SizedBox(
                                                width: double.infinity,
                                                height: 55,
                                                child: ElevatedButton(
                                                  onPressed: isLoading
                                                      ? null
                                                      : _sendOTP,
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        AppColors.blue,
                                                    foregroundColor:
                                                        AppColors.white,
                                                    elevation: 4,
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            18,
                                                          ),
                                                    ),
                                                  ),
                                                  child: isLoading
                                                      ? const CircularProgressIndicator(
                                                          color: Colors.white,
                                                        )
                                                      : Text(
                                                          texts[selectedLanguage]!['button']!,
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 18,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                color: Colors
                                                                    .white,
                                                              ),
                                                        ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // ✅ ከስር ያሉት ፅሁፎች ከላይኛው Card Center መሆን ጋር ሳይነካኩ በትክክል ከታች (ግርጌ) ይቆያሉ
                            const SizedBox(height: 20),
                            Text(
                              texts[selectedLanguage]!['tagline2']!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.greyMedium,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextButton.icon(
                              onPressed: _openReadMore,
                              icon: Icon(
                                Icons.info_outline,
                                size: 16,
                                color: primaryColor,
                              ),
                              label: Text(
                                texts[selectedLanguage]!['read_more']!,
                                style: TextStyle(
                                  color: primaryColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
