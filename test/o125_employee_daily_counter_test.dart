// O125: employee Home "today's shared payments N / limit".
// Pure check of when the employee sees nothing, a warning, or the full stop.
// Limits come from Entitlements (never a literal 20/50 in the app code).
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/shared_transaction_service.dart';
import 'package:paybirr/models/entitlements.dart';

void main() {
  final int free = Entitlements.free.dailyPaymentLimit;
  final int premium = Entitlements.premium().dailyPaymentLimit;

  test('unknown count (no internet / refused / not read) = nothing, no block', () {
    expect(
      employeeDailyLimitState(used: null, limit: free),
      EmployeeDailyLimitState.none,
    );
  });

  test('far from the limit = nothing', () {
    expect(
      employeeDailyLimitState(used: 0, limit: free),
      EmployeeDailyLimitState.none,
    );
    expect(
      employeeDailyLimitState(used: free - 4, limit: free),
      EmployeeDailyLimitState.none,
    );
  });

  test('3 or fewer left = warning (request still goes)', () {
    expect(
      employeeDailyLimitState(used: free - 3, limit: free),
      EmployeeDailyLimitState.warning,
    );
    expect(
      employeeDailyLimitState(used: free - 1, limit: free),
      EmployeeDailyLimitState.warning,
    );
  });

  test('limit reached or passed = full (request stopped)', () {
    expect(
      employeeDailyLimitState(used: free, limit: free),
      EmployeeDailyLimitState.full,
    );
    expect(
      employeeDailyLimitState(used: free + 2, limit: free),
      EmployeeDailyLimitState.full,
    );
  });

  test('premium shop uses its own limit', () {
    expect(
      employeeDailyLimitState(used: free, limit: premium),
      EmployeeDailyLimitState.none,
    );
    expect(
      employeeDailyLimitState(used: premium, limit: premium),
      EmployeeDailyLimitState.full,
    );
  });

  test('a broken limit (0) never blocks', () {
    expect(
      employeeDailyLimitState(used: 5, limit: 0),
      EmployeeDailyLimitState.none,
    );
  });
}
