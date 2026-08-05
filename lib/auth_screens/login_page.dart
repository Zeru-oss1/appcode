import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core/app_colors.dart';
import 'login/otp_verification_screen.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  String selectedLanguage = 'አማርኛ';
  final TextEditingController _phoneController = TextEditingController();
  bool isLoading = false;
  String verificationID = "";

  /// ሰው ሲጽፍ 0 ካለ ያስወጣዋል፣ 9 ቁጥር ብቻ ይቀበላል
  void _onPhoneChanged(String value) {
    // ሰው 0 ወይም 09 ብሎ ቢጀምር ወዲያው ያስወጣዋል
    String cleaned = value.replaceAll(RegExp(r'^0+'), '');
    if (cleaned != value) {
      _phoneController.value = TextEditingValue(
        text: cleaned,
        selection: TextSelection.collapsed(offset: cleaned.length),
      );
    }
  }

  final Map<String, Map<String, String>> texts = {
    'አማርኛ': {
      'hint': 'ስልክ ቁጥር ያስገቡ',
      'button': 'ቀጥል',
      'login_title': 'ይግቡ',
      'tagline1': 'ለቢዝነስዎ ቅልጥፍና እና አመቺነት',
      'tagline2':
          'የቢዝነስ ባለቤቱ ንግዱን የሚቆጣጠርበት እና ሰራተኛው የባለቤቱን ዋና ሂሳብ ሳያይ በሞባይል የተከፈሉ ክፍያዎችን በራሱ የሚያረጋግጥበት ነው።',
      'read_more': 'ተጨማሪ ያንብቡ',
      'help': 'እገዛ',
      'close': 'ዝጋ',
      'invalid_phone': 'እባክዎ ትክክለኛ ስልክ ቁጥር ያስገቡ!',
      'error': 'ስህተት አጋጥሟል: ',
      'invalid_otp': 'ያስገቡት ኮድ ትክክል አይደለም!',
    },
    'English': {
      'hint': 'Enter Phone Number',
      'button': 'Login',
      'login_title': 'Login',
      'tagline1': 'For your business\'s efficiency and convenience',
      'tagline2':
          'Where the business owner oversees operations, and employees can verify mobile payments themselves without seeing the owner\'s main account.',
      'read_more': 'Read more',
      'help': 'Help',
      'close': 'Close',
      'invalid_phone': 'Please enter a valid phone number!',
      'error': 'An error occurred: ',
      'invalid_otp': 'The code you entered is incorrect!',
    },
  };

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  void _sendOTP() async {
    // leading 0 ካለ ያስወጣዋል
    String phone = _phoneController.text.trim().replaceAll(RegExp(r'^0+'), '');

    // Ethiopian phone: ያለ country code ትክክለኛው 9 ቁጥር ነው (e.g. 912345678)
    if (phone.isEmpty || phone.length != 9) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(texts[selectedLanguage]!['invalid_phone']!),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() {
      isLoading = true;
    });

    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() {
      isLoading = false;
    });

    // ትክክለኛው ቁጥር: +251 + 9 ቁጥሮች (ምሳሌ: +251912345678)
    final fullPhoneNumber = '+251$phone';

    // Navigate to the full OTP Verification Screen
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OTPVerificationScreen(
          language: selectedLanguage,
          phoneNumber: fullPhoneNumber,
        ),
      ),
    );
  }

  void _showInfoSheet(BuildContext context) {
    bool isAmharic = selectedLanguage == 'አማርኛ';
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(25.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PayBirr',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(height: 15),
              // ----------------------------------------------------
              // ✅ የፅሁፍ እና ሊንክ ማስቀመጫ ቦታ (Placeholders)
              // ----------------------------------------------------
              Text(
                isAmharic
                    ? '[እዚህ ጋር ፅሁፍ ይገባል]'
                    : '[Text Placeholder goes here]',
                style: const TextStyle(
                  fontSize: 16,
                  color: AppColors.black,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () {}, // ሊንኩ ሲነካ ለሚሰራው ስራ
                child: Text(
                  isAmharic
                      ? '[እዚህ ጋር ሊንክ ይገባል]'
                      : '[Link Placeholder goes here]',
                  style: const TextStyle(
                    fontSize: 16,
                    color: AppColors.blue,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              const SizedBox(height: 25),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    texts[selectedLanguage]!['close']!,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryColor = AppColors.blue;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEAF2FF), Color(0xFFF2FBF9), AppColors.white],
            stops: [0.0, 0.5, 1.0],
          ),
        ),
        child: Column(
          children: [
            // ============================================================
            // 1. የላይኛው ክፍል (Logo, Help, Language)
            // ============================================================
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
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
                            ), // ✅ አድራሻው ተስተካክሏል
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () => _showInfoSheet(context),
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
                        // ✅ Contact Us ሙሉ በሙሉ ጠፍቷል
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
                        icon: Icon(
                          Icons.language,
                          color: primaryColor,
                          size: 20,
                        ),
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
                                          texts[selectedLanguage]!['login_title']!,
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
                                                color: AppColors.black
                                                    .withValues(alpha: 0.07),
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
                                                  // 9 ቁጥር ብቻ (ያለ leading 0)
                                                  maxLength: 9,
                                                  onChanged: _onPhoneChanged,
                                                  inputFormatters: [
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
                                                    hintStyle: const TextStyle(
                                                      color:
                                                          AppColors.greyMedium,
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                    counterText: "",
                                                    filled: true,
                                                    fillColor: primaryColor
                                                        .withValues(
                                                          alpha: 0.04,
                                                        ),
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

                                                Container(
                                                  width: double.infinity,
                                                  height: 55,
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          18,
                                                        ),
                                                    gradient:
                                                        const LinearGradient(
                                                          colors: [
                                                            AppColors.blue,
                                                            Color(0xFF1E88E5),
                                                          ],
                                                          begin: Alignment
                                                              .centerLeft,
                                                          end: Alignment
                                                              .centerRight,
                                                        ),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: primaryColor
                                                            .withValues(
                                                              alpha: 0.35,
                                                            ),
                                                        blurRadius: 16,
                                                        offset: const Offset(
                                                          0,
                                                          8,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  child: Material(
                                                    color: Colors.transparent,
                                                    child: InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            18,
                                                          ),
                                                      onTap: isLoading
                                                          ? null
                                                          : _sendOTP,
                                                      child: Center(
                                                        child: isLoading
                                                            ? const CircularProgressIndicator(
                                                                color: Colors
                                                                    .white,
                                                              )
                                                            : Text(
                                                                texts[selectedLanguage]!['button']!,
                                                                style: const TextStyle(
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
                                onPressed: () => _showInfoSheet(context),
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
      ),
    );
  }
}
