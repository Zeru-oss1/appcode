// O124 (owner 2026-11-12): a [+5] whose answer was lost is never added twice.
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/models/payment_request.dart';
import 'package:paybirr/services/payment_request_service.dart';

void main() {
  int? next(int current, int expected) =>
      PaymentRequestService.nextExtensions(current, expected);

  test('phone and server agree: one +5 is added', () {
    expect(next(0, 0), 1);
    expect(next(1, 1), 2);
  });

  test('server already ahead (earlier answer lost): nothing is added', () {
    expect(next(1, 0), isNull);
    expect(next(2, 1), isNull);
    expect(next(2, 0), isNull);
  });

  test('the server cap is never passed', () {
    final max = PaymentRequest.maxExtensions;
    expect(next(max, max), isNull);
    expect(next(max - 1, max - 1), max);
  });

  test('a phone count behind the server never adds past it', () {
    // Phone thinks 0, server has 0 → 1; a retry with the stale 0 must not make it 2.
    expect(next(0, 0), 1);
    expect(next(1, 0), isNull);
  });
}
