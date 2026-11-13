// Task 4 B: owner home "sent to employees today: N / limit".
// Pure check of how the dailyCounters/offers document becomes N.
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/today_payments_page.dart';

void main() {
  const int today = 20405;

  test('no counter document yet = 0', () {
    expect(sharedTodayFromCounter(exists: false, data: null, utcDay: today), 0);
  });

  test('counter of today = its count', () {
    expect(
      sharedTodayFromCounter(
        exists: true,
        data: {'day': today, 'count': 7},
        utcDay: today,
      ),
      7,
    );
  });

  test('counter of an older day = 0 (new UTC day)', () {
    expect(
      sharedTodayFromCounter(
        exists: true,
        data: {'day': today - 1, 'count': 20},
        utcDay: today,
      ),
      0,
    );
  });

  test('malformed counter = null (unknown), never a guessed 0', () {
    expect(
      sharedTodayFromCounter(
        exists: true,
        data: {'day': 'x', 'count': 3},
        utcDay: today,
      ),
      isNull,
    );
    expect(
      sharedTodayFromCounter(exists: true, data: {'day': today}, utcDay: today),
      isNull,
    );
    expect(
      sharedTodayFromCounter(
        exists: true,
        data: {'day': today, 'count': -1},
        utcDay: today,
      ),
      isNull,
    );
  });
}
