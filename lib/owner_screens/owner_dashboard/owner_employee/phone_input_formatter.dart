import 'package:flutter/services.dart';

/// የኢትዮጵያ ስልክ ቁጥር ግቤትን የሚያስተካክል ፎርማተር።
/// ሳጥኑ ፊት ላይ "+251" ቋሚ ስላለ ሳጥኑ 9 አሃዝ ብቻ ያሳያል (owner 2026-11-08)፦
/// 0912… → 912… · 0712… → 712… · 251912… (ተለጥፎ) → 912…
/// ስለዚህ "09" ሲጻፍ በስክሪኑ ላይ "+251 9…" ይታያል እንጂ "+251 09…" አይደለም።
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

/// Digits only, without a typed country code or leading 0, at most 9.
/// "251…" is dropped only once more than 9 digits were typed, so a number
/// typed digit by digit as 2519… still ends as 9….
String displayPhoneDigits(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length > 9 && digits.startsWith('251')) {
    digits = digits.substring(3);
  }
  digits = digits.replaceFirst(RegExp(r'^0+'), '');
  return digits.length > 9 ? digits.substring(0, 9) : digits;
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
