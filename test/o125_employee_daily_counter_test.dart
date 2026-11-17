// O125: employee Home "today's shared payments N / limit".
// Pure check of when the employee sees nothing, a warning, or the full stop.
// Limits come from Entitlements (never a literal 20/50 in the app code).
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/shared_transaction_service.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/owner_screens/today_payments_page.dart'
    show sharedTodayFromCounter;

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

  // O125 review fix (Spark quota): when a return to the app reads again.
  group('read on return to the app', () {
    const Duration s = Duration(seconds: 1);

    test('a quick glance away (< 5 s) never reads', () {
      expect(
        shouldReadSharedTodayOnResume(away: s * 4, sinceAnswer: null),
        isFalse,
      );
      expect(
        shouldReadSharedTodayOnResume(away: s * 4, sinceAnswer: s * 600),
        isFalse,
      );
    });

    test('a real trip with no good answer known reads (failed / new day)', () {
      expect(
        shouldReadSharedTodayOnResume(away: s * 5, sinceAnswer: null),
        isTrue,
      );
    });

    test('a good answer younger than 60 s is reused', () {
      expect(
        shouldReadSharedTodayOnResume(away: s * 30, sinceAnswer: s * 59),
        isFalse,
      );
    });

    test('a good answer 60 s or older is read again', () {
      expect(
        shouldReadSharedTodayOnResume(away: s * 30, sinceAnswer: s * 60),
        isTrue,
      );
      expect(
        shouldReadSharedTodayOnResume(away: s * 3600, sinceAnswer: s * 3600),
        isTrue,
      );
    });
  });

  // O125 review 2 (GPT-6.1): the day is judged on server-anchored time only.
  group('counter day from trusted time', () {
    // 2026-11-17 00:00 UTC = 03:00 in Ethiopia = day 20774 (rules utcDay()).
    final DateTime newDay = DateTime.utc(2026, 11, 17);

    test('no trusted time = unknown day (no banner, no block)', () {
      expect(counterUtcDay(null), isNull);
    });

    test('the day changes at 00:00 UTC (03:00 Ethiopia), as in the rules', () {
      expect(counterUtcDay(newDay), 20774);
      expect(
        counterUtcDay(newDay.subtract(const Duration(milliseconds: 1))),
        20773,
      );
      // Same instant written in local time: same day number.
      expect(counterUtcDay(newDay.toLocal()), 20774);
    });

    test('yesterday full + trusted new day = 0 used, not a block', () {
      final int? used = sharedTodayFromCounter(
        exists: true,
        data: {'day': 20773, 'count': free},
        utcDay: counterUtcDay(newDay)!,
      );
      expect(used, 0);
      expect(
        employeeDailyLimitState(used: used, limit: free),
        EmployeeDailyLimitState.none,
      );
    });

    test('today full on trusted time = full (request stopped)', () {
      final int? used = sharedTodayFromCounter(
        exists: true,
        data: {'day': 20774, 'count': free},
        utcDay: counterUtcDay(newDay)!,
      );
      expect(
        employeeDailyLimitState(used: used, limit: free),
        EmployeeDailyLimitState.full,
      );
    });
  });
}
