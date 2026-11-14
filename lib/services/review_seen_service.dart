// Owner-approved 2026-11-14 (review-badge fix): the «ግምገማ የሚፈልግ» chip badge
// counts only review payments the owner has NOT opened yet. Opening a card
// marks its local row id as seen in SharedPreferences (this phone only, per
// shop). The payment itself is never changed: it stays under «ግምገማ የሚፈልግ»
// with its label; only the badge number goes down. No Kotlin/SQLite/sync.
//
// Safety (Gemini 4 Carbon review of PR #13): another shop's ids are never
// returned; a failed read never lets a later write overwrite the stored list;
// load/markSeen run one at a time so a tap during page open is not lost.
import 'package:shared_preferences/shared_preferences.dart';

import 'owner_local_ledger_service.dart';

class ReviewSeenService {
  ReviewSeenService._();

  /// Oldest ids are dropped past this many (rows older than the Premium
  /// window are no longer loaded anyway), so the stored list stays small.
  static const int maxStored = 1000;

  static String keyFor(String businessId) =>
      'owner_review_seen_v1_${businessId.trim()}';

  static String _loadedFor = '';
  // Insertion-ordered (LinkedHashSet): O(1) contains, no duplicates,
  // oldest first for the cap.
  static Set<String> _seen = <String>{};
  static Future<void> _queue = Future<void>.value();

  /// Seen ids of [businessId]; empty unless that exact shop is loaded, so
  /// another shop's ids can never lower this shop's badge.
  static Set<String> seenIdsFor(String businessId) {
    final b = businessId.trim();
    if (b.isEmpty || _loadedFor != b) return const <String>{};
    return Set<String>.unmodifiable(_seen);
  }

  /// True when [businessId]'s seen list is already in memory.
  static bool isLoadedFor(String businessId) {
    final b = businessId.trim();
    return b.isNotEmpty && _loadedFor == b;
  }

  static Future<T> _serial<T>(Future<T> Function() op) {
    final Future<T> result = _queue.then<T>((_) => op());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static Set<String> _normalize(Iterable<String> raw) {
    final out = <String>{};
    for (final s in raw) {
      final id = s.trim();
      if (id.isEmpty) continue;
      out.remove(id); // keep the latest position
      out.add(id);
    }
    while (out.length > maxStored) {
      out.remove(out.first);
    }
    return out;
  }

  static Future<void> _loadNow(String b) async {
    _loadedFor = '';
    _seen = <String>{};
    if (b.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _seen = _normalize(prefs.getStringList(keyFor(b)) ?? const <String>[]);
      _loadedFor = b;
      // Counts only — no id, shop or payment data is logged.
      // ignore: avoid_print
      print('[ReviewSeen] LOADED seen=${_seen.length}');
    } catch (e) {
      // Not loaded: badge shows the full count (never fewer) and markSeen
      // will not write, so the stored list is never overwritten.
      _loadedFor = '';
      _seen = <String>{};
      // ignore: avoid_print
      print('[ReviewSeen] LOAD_FAILED error=${e.runtimeType}');
    }
  }

  /// Reads the seen ids of [businessId] (local only, no network). An empty
  /// shop clears the in-memory copy.
  static Future<void> load(String businessId) =>
      _serial(() => _loadNow(businessId.trim()));

  /// Marks [rowId] seen for [businessId]. Returns true when it was new.
  /// Returns false (badge unchanged, disk untouched) when the shop's stored
  /// list could not be read.
  static Future<bool> markSeen(String businessId, String rowId) {
    final b = businessId.trim();
    final id = rowId.trim();
    if (b.isEmpty || id.isEmpty) {
      // ignore: avoid_print
      print(
        '[ReviewSeen] MARK_SKIPPED reason=${b.isEmpty ? 'NO_SHOP' : 'NO_ID'}',
      );
      return Future<bool>.value(false);
    }
    return _serial(() async {
      if (_loadedFor != b) await _loadNow(b);
      if (_loadedFor != b) {
        // ignore: avoid_print
        print('[ReviewSeen] MARK_SKIPPED reason=NOT_LOADED');
        return false;
      }
      if (_seen.contains(id)) return false;
      _seen.add(id);
      while (_seen.length > maxStored) {
        _seen.remove(_seen.first);
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(keyFor(b), _seen.toList());
        // ignore: avoid_print
        print('[ReviewSeen] MARKED seen=${_seen.length}');
      } catch (e) {
        // Kept for this session only; the badge may come back after restart.
        // ignore: avoid_print
        print('[ReviewSeen] SAVE_FAILED error=${e.runtimeType}');
      }
      return true;
    });
  }

  /// True when [row] is a «ግምገማ የሚፈልግ» payment.
  static bool isReview(Map<String, dynamic> row) =>
      row['ownerState'] == OwnerPaymentState.review.name;

  /// Review rows the badge counts after one reload of the Messages page.
  /// [badgeRead] is the newest-200 read (null when it failed); it never
  /// depends on how many rows the list page loaded. A failed read keeps
  /// [previous]; only when nothing was loaded yet, the list page's review
  /// rows are used so the badge never shows 0 next to visible review cards.
  static List<Map<String, dynamic>> badgeRowsAfterReload({
    required List<Map<String, dynamic>>? badgeRead,
    required List<Map<String, dynamic>> listRows,
    required List<Map<String, dynamic>> previous,
  }) {
    if (badgeRead != null) return badgeRead.where(isReview).toList();
    if (previous.isNotEmpty) return previous;
    return listRows.where(isReview).toList();
  }

  /// Badge number: review rows whose id is not in [seen]. A row without an id
  /// can never be marked seen, so it is always counted.
  static int unseenReviewCount(
    Iterable<Map<String, dynamic>> rows,
    Set<String> seen,
  ) {
    var n = 0;
    for (final m in rows) {
      if (!isReview(m)) continue;
      final raw = m['id'];
      final id = raw is String ? raw.trim() : '';
      if (id.isEmpty || !seen.contains(id)) n++;
    }
    return n;
  }

  /// Test only: forget the in-memory copy.
  static void resetForTest() {
    _loadedFor = '';
    _seen = <String>{};
    _queue = Future<void>.value();
  }
}
