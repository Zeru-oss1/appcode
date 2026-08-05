import 'package:flutter/services.dart';

/// የኢትዮጵያ ስልክ ቁጥር ግቤትን የሚያስተካክል ፎርማተር።
/// - ተጠቃሚው "0" ብሎ መጀመር እና መተየብ ይችላል (ለምሳሌ 0912345678)።
/// - 0 ሲኖር እስከ 10 አሃዝ፣ 0 ሳይኖር እስከ 9 አሃዝ ብቻ እንዲተይብ ይገድባል።
class EthiopianPhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    String text = newValue.text;
    int maxLen = text.startsWith('0') ? 10 : 9;

    if (text.length > maxLen) {
      text = text.substring(0, maxLen);
    }

    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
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
