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
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIdsFor('shopA')),
      6,
    );
    expect(rows.first['ownerState'], OwnerPaymentState.review.name);
    expect(rows.where(ReviewSeenService.isReview).length, 7);
  });

  test('opening the same card twice counts once', () async {
    await ReviewSeenService.markSeen('shopA', 'r1');
    expect(await ReviewSeenService.markSeen('shopA', 'r1'), isFalse);
    expect(
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIdsFor('shopA')),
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
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIdsFor('shopA')),
      5,
    );
  });

  test('seen is per shop: another shop on the same phone starts at full count',
      () async {
    await ReviewSeenService.markSeen('shopA', 'r1');
    await ReviewSeenService.load('shopB');
    expect(
      ReviewSeenService.unseenReviewCount(
          rows, ReviewSeenService.seenIdsFor('shopB')),
      7,
    );
  });

  test('a new review payment after all were opened shows the badge again',
      () async {
    for (var i = 1; i <= 7; i++) {
      await ReviewSeenService.markSeen('shopA', 'r$i');
    }
    expect(
      ReviewSeenService.unseenReviewCount(rows, ReviewSeenService.seenIdsFor('shopA')),
      0,
    );
    final more = [...rows, row('r8', OwnerPaymentState.review)];
    expect(
      ReviewSeenService.unseenReviewCount(more, ReviewSeenService.seenIdsFor('shopA')),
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

  test('sign-out (empty shop) clears memory; another shop never sees A ids',
      () async {
    await ReviewSeenService.markSeen('shopA', 'r1');
    await ReviewSeenService.load('');
    expect(ReviewSeenService.seenIdsFor(''), isEmpty);
    expect(ReviewSeenService.seenIdsFor('shopA'), isEmpty);
    expect(ReviewSeenService.seenIdsFor('shopB'), isEmpty);
    expect(
      ReviewSeenService.unseenReviewCount(
          rows, ReviewSeenService.seenIdsFor('shopB')),
      7,
    );
  });

  test('corrupt stored value: load does not throw, badge = full count, '
      'markSeen does not overwrite disk', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ReviewSeenService.keyFor('shopA'): 42,
    });
    ReviewSeenService.resetForTest();
    await ReviewSeenService.load('shopA');
    expect(
      ReviewSeenService.unseenReviewCount(
          rows, ReviewSeenService.seenIdsFor('shopA')),
      7,
    );
    expect(await ReviewSeenService.markSeen('shopA', 'r1'), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.get(ReviewSeenService.keyFor('shopA')), 42);
  });

  test('tap during page-open load is kept (calls run one at a time)',
      () async {
    final l = ReviewSeenService.load('shopA');
    final a = ReviewSeenService.markSeen('shopA', 'r1');
    final b = ReviewSeenService.markSeen('shopA', 'r2');
    await Future.wait<Object?>([l, a, b]);
    expect(ReviewSeenService.seenIdsFor('shopA'), {'r1', 'r2'});
    ReviewSeenService.resetForTest();
    await ReviewSeenService.load('shopA');
    expect(ReviewSeenService.seenIdsFor('shopA'), {'r1', 'r2'});
  });

  test('whitespace ids match after trim; blank id always counts; '
      'non-review states ignored', () async {
    await ReviewSeenService.markSeen('shopA', ' r1 ');
    final seen = ReviewSeenService.seenIdsFor('shopA');
    expect(
      ReviewSeenService.unseenReviewCount(
          [row(' r1 ', OwnerPaymentState.review)], seen),
      0,
    );
    expect(await ReviewSeenService.markSeen('shopA', '   '), isFalse);
    expect(
      ReviewSeenService.unseenReviewCount(
          [row('   ', OwnerPaymentState.review)], seen),
      1,
    );
    expect(
      ReviewSeenService.unseenReviewCount([
        row('n1', OwnerPaymentState.noRequest),
        row('s1', OwnerPaymentState.sent),
      ], <String>{}),
      0,
    );
  });

  test('duplicates in the stored list are removed on load', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ReviewSeenService.keyFor('shopA'): <String>['r1', 'r1', '', 'r2'],
    });
    ReviewSeenService.resetForTest();
    await ReviewSeenService.load('shopA');
    expect(ReviewSeenService.seenIdsFor('shopA').toList(), ['r1', 'r2']);
  });

  group('badge does not depend on the list page (owner phone test #2)', () {
    // Newest 200 rows: review rows at 3, 20, 150 (two of them past row 15).
    final all = <Map<String, dynamic>>[
      for (var i = 0; i < 200; i++)
        row('p$i', {3, 20, 150}.contains(i)
            ? OwnerPaymentState.review
            : OwnerPaymentState.confirmed),
    ];

    test('«ሁሉም» (15-row page) and a chip (200 rows) give the same count',
        () {
      final onAll = ReviewSeenService.badgeRowsAfterReload(
        badgeRead: all,
        listRows: all.take(15).toList(),
        previous: const [],
      );
      final onChip = ReviewSeenService.badgeRowsAfterReload(
        badgeRead: all,
        listRows: all,
        previous: const [],
      );
      expect(ReviewSeenService.unseenReviewCount(onAll, {'p20'}), 2);
      expect(ReviewSeenService.unseenReviewCount(onChip, {'p20'}), 2);
    });

    test('failed badge read keeps the last good rows', () {
      final previous = [row('old', OwnerPaymentState.review)];
      expect(
        ReviewSeenService.badgeRowsAfterReload(
          badgeRead: null,
          listRows: all.take(15).toList(),
          previous: previous,
        ),
        same(previous),
      );
    });

    test('failed badge read on first load uses the visible review rows', () {
      final rows = ReviewSeenService.badgeRowsAfterReload(
        badgeRead: null,
        listRows: all.take(15).toList(),
        previous: const [],
      );
      expect(rows.map((m) => m['id']), ['p3']);
    });

    test('isLoadedFor is true only for the loaded shop', () async {
      expect(ReviewSeenService.isLoadedFor('shopA'), isFalse);
      await ReviewSeenService.load('shopA');
      expect(ReviewSeenService.isLoadedFor('shopA'), isTrue);
      expect(ReviewSeenService.isLoadedFor('shopB'), isFalse);
      expect(ReviewSeenService.isLoadedFor(''), isFalse);
    });
  });
}
