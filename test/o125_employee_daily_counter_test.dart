// O125: employee Home "today's shared payments N / limit".
// Pure check of when the employee sees nothing, a warning, or the full stop.
// Limits come from Entitlements (never a literal 20/50 in the app code).
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/shared_transaction_service.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/owner_screens/today_payments_page.dart'
    show counterListenerMayStart, sharedTodayFromCounter;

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

  // O125 review 4 (owner 2026-11-18): the counter is read only when it
  // changes — one listener. Open / return / pull / «ላክ» may all ask for it:
  // an attached listener is never started twice (no read), and a failed one
  // (refused, rules older than the app) is tried again only 60 s later.
  group('when the counter listener may start', () {
    const Duration s = Duration(seconds: 1);

    test('attached = never started again (pull, return, «ላክ» read nothing)', () {
      expect(
        counterListenerMayStart(listening: true, sinceFailure: null),
        isFalse,
      );
      expect(
        counterListenerMayStart(listening: true, sinceFailure: s * 600),
        isFalse,
      );
    });

    test('not attached and no failure yet = start', () {
      expect(
        counterListenerMayStart(listening: false, sinceFailure: null),
        isTrue,
      );
    });

    test('a failed listener is not tried again within 60 s', () {
      expect(
        counterListenerMayStart(listening: false, sinceFailure: Duration.zero),
        isFalse,
      );
      expect(
        counterListenerMayStart(listening: false, sinceFailure: s * 59),
        isFalse,
      );
    });

    test('60 s after a failure = one more try', () {
      expect(
        counterListenerMayStart(listening: false, sinceFailure: s * 60),
        isTrue,
      );
    });
  });

  // Owner 2026-11-18: at the limit the employee sees two ways out — wait
  // until tomorrow, or ask the owner to move to Premium (free shop only).
  group('what the employee reads when the limit is full', () {
    test('free shop: wait until tomorrow OR ask the owner for Premium', () {
      final String am = employeeDailyLimitFullBody(
        isAmharic: true,
        isPremium: false,
      );
      expect(am, contains('እስከ ነገ ይጠብቁ'));
      expect(am, contains('ፕሪሚየም'));
      final String en = employeeDailyLimitFullBody(
        isAmharic: false,
        isPremium: false,
      );
      expect(en, contains('tomorrow'));
      expect(en, contains('Premium'));
    });

    test('Premium shop: only "wait until tomorrow" (nothing to upgrade to)', () {
      final String am = employeeDailyLimitFullBody(
        isAmharic: true,
        isPremium: true,
      );
      expect(am, contains('እስከ ነገ ይጠብቁ'));
      expect(am, isNot(contains('ፕሪሚየም')));
      final String en = employeeDailyLimitFullBody(
        isAmharic: false,
        isPremium: true,
      );
      expect(en, contains('tomorrow'));
      expect(en, isNot(contains('Premium')));
    });

    test('no limit number is written into the text (Entitlements only)', () {
      for (final bool am in [true, false]) {
        for (final bool p in [true, false]) {
          final String text = employeeDailyLimitFullBody(
            isAmharic: am,
            isPremium: p,
          );
          expect(text, isNot(contains('$free')));
          expect(text, isNot(contains('$premium')));
        }
      }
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

    // Review 4: the listener keeps yesterday's document until the first
    // offer of the new day; the kept number must read as 0, with no read.
    test('a kept document of an older day = 0 used on the new day', () {
      final Map<String, dynamic> kept = {'day': 20773, 'count': free};
      expect(
        sharedTodayFromCounter(exists: true, data: kept, utcDay: 20773),
        free,
      );
      expect(
        sharedTodayFromCounter(exists: true, data: kept, utcDay: 20774),
        0,
      );
    });

    test('no document yet = 0 used · bad fields = unknown (no block)', () {
      expect(sharedTodayFromCounter(exists: false, data: null, utcDay: 20774), 0);
      final int? bad = sharedTodayFromCounter(
        exists: true,
        data: {'day': null, 'count': null},
        utcDay: 20774,
      );
      expect(bad, isNull);
      expect(
        employeeDailyLimitState(used: bad, limit: free),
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
