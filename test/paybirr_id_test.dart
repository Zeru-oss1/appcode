import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/paybirr_id.dart';

void main() {
  group('PaybirrId', () {
    test('generateUserId produces valid PB-XXXX-XXXX format', () {
      final rng = Random(42);
      for (var i = 0; i < 50; i++) {
        final id = PaybirrId.generateUserId(rng);
        expect(PaybirrId.isValidUserId(id), isTrue, reason: id);
        expect(PaybirrId.isValidShopId(id), isFalse, reason: id);
      }
    });

    test('generateShopId produces valid PBS-XXXX-XXXX format', () {
      final rng = Random(99);
      for (var i = 0; i < 50; i++) {
        final id = PaybirrId.generateShopId(rng);
        expect(PaybirrId.isValidShopId(id), isTrue, reason: id);
        expect(PaybirrId.isValidUserId(id), isFalse, reason: id);
      }
    });

    test('validators reject malformed and swapped IDs', () {
      expect(PaybirrId.isValidUserId('PB-0001-9999'), isTrue);
      expect(PaybirrId.isValidShopId('PBS-0001-9999'), isTrue);

      for (final bad in [null, '', 'PB-1001', 'PB-1234-567', 'PB-1234-567A', 'PBS-1234-5678']) {
        expect(PaybirrId.isValidUserId(bad), isFalse, reason: '$bad');
      }
      for (final bad in [null, '', 'PBS-1001', 'PBS-1234-567', 'PBS-1234-567A', 'PB-1234-5678']) {
        expect(PaybirrId.isValidShopId(bad), isFalse, reason: '$bad');
      }
    });
  });
}
