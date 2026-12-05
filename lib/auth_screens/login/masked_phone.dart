import 'package:flutter/services.dart';

/// PR 2 App Lock: the owner's/employee's own number shown partly hidden on
/// LoginPage, written after the fixed "+251" prefix so it starts with 9,
/// e.g. `+251912345689` → `9** *** *89`. Anything that is not a full
/// Ethiopian mobile number (+2519XXXXXXXX or +2517XXXXXXXX) → null (no mask).
String? maskedLockedPhone(String e164) {
  if (e164.length != 13 || !e164.startsWith('+251')) return null;
  final local = e164.substring(4);
  if (!RegExp(r'^[79]\d{8}$').hasMatch(local)) return null;
  return '${local[0]}** *** *${local.substring(7)}';
}

/// While the masked number is shown, ANY edit (Back, a digit, paste) clears
/// the whole box: `*` can never be edited, kept or submitted, and the user has
/// to type the full number again. Placed before the digits-only formatter.
class MaskedPhoneGuardFormatter extends TextInputFormatter {
  MaskedPhoneGuardFormatter({required this.isMasked, required this.onCleared});

  final bool Function() isMasked;
  final void Function() onCleared;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!isMasked() || newValue.text == oldValue.text) return newValue;
    onCleared();
    return TextEditingValue.empty;
  }
}
