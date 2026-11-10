import 'package:flutter/services.dart';

/// የኢትዮጵያ ስልክ ቁጥር ግቤትን የሚያስተካክል ፎርማተር።
/// የተጻፈ 0 በሳጥኑ ላይ ይታያል (owner 2026-11-09፤ አንድ 0 ብቻ)፦
/// 0912… → 0912… · 912… → 912… · 251912… (ተለጥፎ) → 912…
/// ወደ ሰርቨር የሚላከው ቁጥር ለብቻው ይስተካከላል (`normalizeInvitePhone` → +2519…)።
class EthiopianPhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = displayPhoneDigits(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Digits only, without a typed country code; a typed leading 0 is kept
/// (one only), then at most 9 more digits.
/// "251…" is dropped only once more than 9 digits were typed, so a number
/// typed digit by digit as 2519… still ends as 9….
String displayPhoneDigits(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  final typedZero = digits.startsWith('0');
  digits = digits.replaceFirst(RegExp(r'^0+'), '');
  if (digits.length > 9 && digits.startsWith('251')) {
    digits = digits.substring(3);
  }
  if (digits.length > 9) digits = digits.substring(0, 9);
  return typedZero ? '0$digits' : digits;
}

/// ከስልክ ቁጥሩ ላይ ከፊት ያለውን 0 አስወግዶ ወደ 9 አሃዝ ይቀይራል
String cleanPhoneNumber(String rawPhone) {
  String phone = rawPhone.trim();
  if (phone.startsWith('0')) {
    phone = phone.substring(1);
  }
  return phone;
}

/// ስልክ ቁጥሩ ትክክለኛ ባለ 9 አሃዝ መሆኑን ያረጋግጣል
bool isValidEthiopianPhone(String rawPhone) {
  String phone = cleanPhoneNumber(rawPhone);
  return phone.length == 9;
}
