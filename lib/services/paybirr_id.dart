import 'dart:math';

/// Human-readable, permanent short IDs for PayBirr support and Console lookup.
///
/// - User (`users/{uid}`): `PB-XXXX-XXXX` (never changes on role/shop changes)
/// - Shop (`businesses/{id}`): `PBS-XXXX-XXXX` (permanent shop identifier)
///
/// Pure lookup/display identifiers only — never used for authentication or
/// authorization (Firestore rules always rely on Firebase Auth UID and doc IDs).
class PaybirrId {
  static final RegExp _userPattern = RegExp(r'^PB-[0-9]{4}-[0-9]{4}$');
  static final RegExp _shopPattern = RegExp(r'^PBS-[0-9]{4}-[0-9]{4}$');

  static String generateUserId([Random? rng]) => _generate('PB', rng);

  static String generateShopId([Random? rng]) => _generate('PBS', rng);

  static bool isValidUserId(String? value) =>
      value != null && _userPattern.hasMatch(value);

  static bool isValidShopId(String? value) =>
      value != null && _shopPattern.hasMatch(value);

  static String _generate(String prefix, Random? rng) {
    final random = rng ?? Random.secure();
    final a = random.nextInt(10000).toString().padLeft(4, '0');
    final b = random.nextInt(10000).toString().padLeft(4, '0');
    return '$prefix-$a-$b';
  }
}
