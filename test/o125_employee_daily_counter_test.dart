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

  // O125 review 3 (owner, Spark quota): when a return to the app reads again.
  // The gap counts from the last ATTEMPT (good or failed): 5 min far from
  // the limit (more than 5 left), 1 min near it (5 or fewer) or unknown.
  group('read on return to the app', () {
    const Duration s = Duration(seconds: 1);
    const Duration m = Duration(minutes: 1);
    final int far = free - 6; // 6 left
    final int near = free - 5; // 5 left

    bool onResume(Duration away, Duration? sinceAttempt, int? used,
            [int? limit]) =>
        shouldReadSharedTodayOnResume(
          away: away,
          sinceAttempt: sinceAttempt,
          used: used,
          limit: limit ?? free,
        );

    test('a quick glance away (< 5 s) never reads', () {
      expect(onResume(s * 4, null, null), isFalse);
      expect(onResume(s * 4, m * 60, near), isFalse);
    });

    test('a real trip with no attempt yet reads', () {
      expect(onResume(s * 5, null, null), isTrue);
      expect(onResume(s * 5, null, far), isTrue);
    });

    test('far from the limit: no read within 5 min of the last attempt', () {
      expect(onResume(m * 10, m * 4 + s * 59, far), isFalse);
      expect(onResume(m * 10, m * 5, far), isTrue);
    });

    test('5 or fewer left: read again after 1 min', () {
      expect(onResume(s * 30, s * 59, near), isFalse);
      expect(onResume(s * 30, m, near), isTrue);
      expect(onResume(s * 30, m, free), isTrue); // full
    });

    test('unknown count (e.g. a failed read): not repeated within 1 min', () {
      expect(onResume(s * 30, s * 59, null), isFalse);
      expect(onResume(s * 30, m, null), isTrue);
    });

    test('a Premium shop is far from its own limit', () {
      expect(onResume(s * 30, m * 2, free, premium), isFalse);
      expect(onResume(s * 30, m * 2, premium - 5, premium), isTrue);
    });
  });

  // O125 review 3 (owner): «ላክ» never waits for the counter when it is
  // known, at most 10 min old and more than 5 places are left; otherwise one
  // fresh read (waited at most 2 s in the Home). "Full" only from that read.
  group('what «ላክ» does with the counter', () {
    const Duration m = Duration(minutes: 1);
    const Duration s = Duration(seconds: 1);

    SubmitCounterStep onSend(int? used, Duration? sinceAnswer, [int? limit]) =>
        submitCounterStep(
          used: used,
          limit: limit ?? free,
          sinceAnswer: sinceAnswer,
        );

    test('known, fresh and far from the limit = send now (no read, no wait)', () {
      expect(onSend(0, s), SubmitCounterStep.sendNow);
      expect(onSend(free - 6, m * 10), SubmitCounterStep.sendNow);
    });

    test('older than 10 min = read first', () {
      expect(onSend(free - 6, m * 10 + s), SubmitCounterStep.readFirst);
    });

    test('5 or fewer left, or full = read first (never blocked from cache)', () {
      expect(onSend(free - 5, s), SubmitCounterStep.readFirst);
      expect(onSend(free - 3, s), SubmitCounterStep.readFirst);
      expect(onSend(free, s), SubmitCounterStep.readFirst);
    });

    test('unknown count or age = read first', () {
      expect(onSend(null, s), SubmitCounterStep.readFirst);
      expect(onSend(free - 6, null), SubmitCounterStep.readFirst);
    });

    test('a Premium shop uses its own limit', () {
      expect(onSend(free, s, premium), SubmitCounterStep.sendNow);
      expect(onSend(premium - 5, s, premium), SubmitCounterStep.readFirst);
    });
  });

  // O125 review 3 (owner): after a request is created, one background read
  // only when the last attempt is more than 60 s old.
  group('read after a request is created', () {
    const Duration s = Duration(seconds: 1);

    test('no attempt yet = read in the background', () {
      expect(shouldReadSharedTodayAfterRequest(sinceAttempt: null), isTrue);
    });

    test('an attempt within 60 s (e.g. the «ላክ» read itself) = no read', () {
      expect(shouldReadSharedTodayAfterRequest(sinceAttempt: s * 2), isFalse);
      expect(shouldReadSharedTodayAfterRequest(sinceAttempt: s * 60), isFalse);
    });

    test('older than 60 s = one background read', () {
      expect(shouldReadSharedTodayAfterRequest(sinceAttempt: s * 61), isTrue);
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
