import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pinput/pinput.dart';
import '../../core/core/app_colors.dart';
import '../../services/firebase_service.dart';
import '../profile_setup_screen.dart';
import 'existing_user_pin_screen.dart';

class OTPVerificationScreen extends StatefulWidget {
  final String language;
  final String phoneNumber;
  final String verificationId;

  const OTPVerificationScreen({
    super.key,
    required this.language,
    required this.phoneNumber,
    required this.verificationId,
  });

  @override
  State<OTPVerificationScreen> createState() => _OTPVerificationScreenState();
}

class _OTPVerificationScreenState extends State<OTPVerificationScreen> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  bool _isLoading = false;
  Timer? _timer;
  int _start = 60; // 60 seconds timer

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    setState(() {
      _start = 60;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_start == 0) {
        if (mounted) setState(() => timer.cancel());
      } else {
        if (mounted) setState(() => _start--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _verifyOTP(String otpCode) async {
    if (otpCode.length != 6) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // Verify OTP with Firebase
      final userCredential = await FirebaseService.verifyOTP(
        verificationId: widget.verificationId,
        smsCode: otpCode,
      );

      // ✅ CRITICAL: Capture Firebase user.uid immediately after authentication
      if (userCredential?.user != null) {
        final authUid = userCredential!.user!.uid;
        print('✅ [OTP Verification] Firebase user.uid captured: $authUid');
        // Note: authUid will be saved in ProfileSetupScreen after profile completion
      }

      if (!mounted) return;
      _showSuccessAndNavigate();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _otpController.clear();
      });
      _showError(
        widget.language == 'አማርኛ'
            ? 'ያስገቡት ኮድ ትክክል አይደለም!'
            : 'Invalid verification code!',
      );
    }
  }

  void _resendCode() async {
    setState(() {
      _isLoading = true;
    });
    try {
      // Resend OTP via Firebase
      await FirebaseService.sendOTP(
        phoneNumber: widget.phoneNumber,
        onCodeSent: (newVerificationId) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _otpController.clear();
          });
          _startTimer();
          _showSuccessSnackBar(
            widget.language == 'አማርኛ' ? 'ኮድ በድጋሚ ተልኳል!' : 'Code resent!',
          );

          // Note: verificationId changed, but we can't update widget parameter
          // User must enter new code with the same widget
        },
        onError: (error) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
          });
          _showError(
            widget.language == 'አማርኛ' ? 'ስህተት አጋጥሟል' : 'Failed to resend',
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      _showError(widget.language == 'አማርኛ' ? 'ስህተት አጋጥሟል' : 'Failed to resend');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.success),
    );
  }

  void _showSuccessAndNavigate() async {
    final isAmharic = widget.language == 'አማርኛ';

    // ════════════════════════════════════════════════════════════
    // CRITICAL: Detect New Device / Clear Storage scenario
    // ════════════════════════════════════════════════════════════
    
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showError(isAmharic ? 'ስህተት አጋጥሟል' : 'Authentication error');
      return;
    }

    try {
      // Check if user profile exists in Firestore
      final userProfile = await FirebaseService.getUserProfile(user.uid);

      if (userProfile != null && userProfile.isNotEmpty) {
        // ════════════════════════════════════════════════════════
        // EXISTING USER (New Device / Clear Storage)
        // ════════════════════════════════════════════════════════
        debugPrint('✅ [OTP] Existing user detected - PIN verification required');
        
        if (!mounted) return;
        
        // Navigate to PIN verification screen
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ExistingUserPinScreen(
              language: widget.language,
              phoneNumber: widget.phoneNumber,
              userProfile: userProfile,
            ),
          ),
        );
        return;
      }

      // ════════════════════════════════════════════════════════
      // NEW USER - Complete profile setup
      // ════════════════════════════════════════════════════════
      debugPrint('✅ [OTP] New user - proceeding to profile setup');
      
      if (!mounted) return;
      
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ProfileSetupScreen(
            language: widget.language,
            phoneNumber: widget.phoneNumber,
          ),
        ),
      );
    } catch (e) {
      debugPrint('❌ [OTP] Error checking user profile: $e');
      
      // Default to profile setup on error (fail open for new users)
      if (!mounted) return;
      
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ProfileSetupScreen(
            language: widget.language,
            phoneNumber: widget.phoneNumber,
          ),
        ),
      );
    }
  }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => ProfileSetupScreen(
          language: widget.language,
          phoneNumber: widget.phoneNumber,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.language == 'አማርኛ';
    bool isExpired = _start == 0;

    String titleText = isAmharic ? 'የማረጋገጫ ኮድ' : 'Verification Code';
    String descText = isAmharic
        ? 'ወደ ሚከተለው ስልክ ቁጥር የተላከውን ባለ 6-አሃዝ ኮድ ያስገቡ፡'
        : 'Enter the 6-digit verification code sent to:';
    String editPhoneText = isAmharic ? 'ቀይር' : 'Edit';
    String verifyButtonText = isAmharic ? 'አረጋግጥ' : 'Verify';
    String resendText = isAmharic ? 'ደግመህ ላክ' : 'Resend Code';
    String waitText = isAmharic ? 'በ ' : 'Wait ';
    String secondsText = isAmharic ? ' ሰከንድ በኋላ ደግመው ይሞክሩ' : 's to resend';

    final defaultPinTheme = PinTheme(
      width: 50,
      height: 56,
      textStyle: const TextStyle(
        fontSize: 22,
        color: AppColors.black,
        fontWeight: FontWeight.bold,
      ),
      decoration: BoxDecoration(
        color: AppColors.greyBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.greyLight, width: 1.5),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyDecorationWith(
      border: Border.all(color: AppColors.blue, width: 2),
      borderRadius: BorderRadius.circular(12),
    );

    final submittedPinTheme = defaultPinTheme.copyDecorationWith(
      color: AppColors.white,
      border: Border.all(color: AppColors.blue, width: 1.5),
    );

    final errorPinTheme = defaultPinTheme.copyDecorationWith(
      border: Border.all(color: AppColors.error, width: 1.5),
    );

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.black),
          onPressed: () {
            if (!_isLoading) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.message_rounded,
                    color: AppColors.blue,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  titleText,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  descText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.greyDark,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.phoneNumber,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () {
                        if (!_isLoading) Navigator.pop(context);
                      },
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child: Text(
                          editPhoneText,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.blue,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Pinput(
                    length: 6,
                    controller: _otpController,
                    focusNode: _focusNode,
                    autofocus: true,
                    defaultPinTheme: defaultPinTheme,
                    focusedPinTheme: focusedPinTheme,
                    submittedPinTheme: submittedPinTheme,
                    errorPinTheme: errorPinTheme,
                    pinputAutovalidateMode: PinputAutovalidateMode.onSubmit,
                    showCursor: true,
                    onCompleted: (pin) {
                      _verifyOTP(pin);
                    },
                  ),
                ),
                const SizedBox(height: 40),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: _isLoading
                        ? null
                        : () {
                            if (_otpController.text.length == 6) {
                              _verifyOTP(_otpController.text);
                            } else {
                              _showError(
                                isAmharic
                                    ? 'እባክዎ ትክክለኛ ኮድ ያስገቡ!'
                                    : 'Please enter a valid code!',
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.blue,
                      foregroundColor: AppColors.white,
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Text(
                            verifyButtonText,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 24),
                if (isExpired)
                  TextButton(
                    onPressed: _isLoading ? null : _resendCode,
                    child: Text(
                      resendText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.blue,
                      ),
                    ),
                  )
                else
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.greyDark,
                      ),
                      children: [
                        TextSpan(text: waitText),
                        TextSpan(
                          text: '00:${_start.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.black,
                          ),
                        ),
                        TextSpan(text: secondsText),
                      ],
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
