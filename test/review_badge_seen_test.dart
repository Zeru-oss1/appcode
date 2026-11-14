// Review-badge fix (owner 2026-11-14): «ግምገማ የሚፈልግ» badge counts only review
// payments not opened yet; opening marks seen locally; the row stays review.
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';
import 'package:paybirr/services/review_seen_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> row(String id, OwnerPaymentState s) =>
    <String, dynamic>{'id': id, 'ownerState': s.name};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ReviewSeenService.resetForTest();
  });

  final rows = <Map<String, dynamic>>[
    for (var i = 1; i <= 7; i++) row('r$i', OwnerPaymentState.review),
    row('c1', OwnerPaymentState.confirmed),
    row('k1', OwnerPaymentState.checking),
  ];

  test('nothing opened: badge = all review rows (7), other states ignored', () {
    expect(ReviewSeenService.unseenReviewCount(rows, <String>{}), 7);
  });

  test('opening one review card lowers the badge by one; row stays review',
      () async {
    expect(await ReviewSeenService.markSeen('shopA', 'r1'), isTrue);
    expect(
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIds),
      6,
    );
    expect(rows.first['ownerState'], OwnerPaymentState.review.name);
    expect(rows.where(ReviewSeenService.isReview).length, 7);
  });

  test('opening the same card twice counts once', () async {
    await ReviewSeenService.markSeen('shopA', 'r1');
    expect(await ReviewSeenService.markSeen('shopA', 'r1'), isFalse);
    expect(
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIds),
      6,
    );
  });

  test('seen survives an app restart (read back from SharedPreferences)',
      () async {
    await ReviewSeenService.markSeen('shopA', 'r1');
    await ReviewSeenService.markSeen('shopA', 'r2');
    ReviewSeenService.resetForTest();
    await ReviewSeenService.load('shopA');
    expect(
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIds),
      5,
    );
  });

  test('seen is per shop: another shop on the same phone starts at full count',
      () async {
    await ReviewSeenService.markSeen('shopA', 'r1');
    await ReviewSeenService.load('shopB');
    expect(
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIds),
      7,
    );
  });

  test('a new review payment after all were opened shows the badge again',
      () async {
    for (var i = 1; i <= 7; i++) {
      await ReviewSeenService.markSeen('shopA', 'r$i');
    }
    expect(
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIds),
      0,
    );
    final more = [...rows, row('r8', OwnerPaymentState.review)];
    expect(
      ReviewSeenService.unseenReviewCount(more, ReviewSeenService.seenIds),
      1,
    );
  });

  test('an empty id or shop marks nothing; an id-less review row always counts', () async {
    expect(await ReviewSeenService.markSeen('shopA', ''), isFalse);
    expect(await ReviewSeenService.markSeen('', 'r1'), isFalse);
    final noId = <String, dynamic>{'ownerState': OwnerPaymentState.review.name};
    expect(ReviewSeenService.unseenReviewCount([noId], <String>{''}), 1);
  });

  test('stored list is capped (oldest dropped)', () async {
    for (var i = 0; i < ReviewSeenService.maxStored + 5; i++) {
      await ReviewSeenService.markSeen('shopA', 'x$i');
    }
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(ReviewSeenService.keyFor('shopA'))!;
    expect(stored.length, ReviewSeenService.maxStored);
    expect(stored.contains('x0'), isFalse);
    expect(stored.last, 'x${ReviewSeenService.maxStored + 4}');
  });
}
