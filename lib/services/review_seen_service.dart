// Owner-approved 2026-11-14 (review-badge fix): the «ግምገማ የሚፈልግ» chip badge
// counts only review payments the owner has NOT opened yet. Opening a card
// marks its local row id as seen in SharedPreferences (this phone only, per
// shop). The payment itself is never changed: it stays under «ግምገማ የሚፈልግ»
// with its label; only the badge number goes down. No Kotlin/SQLite/sync.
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
  static List<String> _seen = <String>[];

  /// Ids marked seen for the loaded shop (empty until [load]).
  static Set<String> get seenIds => _seen.toSet();

  /// Reads the seen ids of [businessId] once (local only, no network).
  /// A failed read keeps an empty set: the badge then shows the full count,
  /// never fewer than the real unseen items.
  static Future<void> load(String businessId) async {
    final b = businessId.trim();
    if (b.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _seen = List<String>.of(prefs.getStringList(keyFor(b)) ?? const []);
      _loadedFor = b;
    } catch (e) {
      _seen = <String>[];
      _loadedFor = b;
      // ignore: avoid_print
      print('[ReviewSeen] LOAD_FAILED error=${e.runtimeType}');
    }
  }

  /// Marks [rowId] seen for [businessId]. Returns true when it was new.
  static Future<bool> markSeen(String businessId, String rowId) async {
    final b = businessId.trim();
    final id = rowId.trim();
    if (b.isEmpty || id.isEmpty) return false;
    if (_loadedFor != b) await load(b);
    if (_seen.contains(id)) return false;
    _seen.add(id);
    if (_seen.length > maxStored) {
      _seen = _seen.sublist(_seen.length - maxStored);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(keyFor(b), _seen);
    } catch (e) {
      // ignore: avoid_print
      print('[ReviewSeen] SAVE_FAILED error=${e.runtimeType}');
    }
    return true;
  }

  /// True when [row] is a «ግምገማ የሚፈልግ» payment.
  static bool isReview(Map<String, dynamic> row) =>
      row['ownerState'] == OwnerPaymentState.review.name;

  /// Badge number: review rows whose id is not in [seen]. A row without an id
  /// can never be marked seen, so it is always counted.
  static int unseenReviewCount(
    Iterable<Map<String, dynamic>> rows,
    Set<String> seen,
  ) {
    var n = 0;
    for (final m in rows) {
      if (!isReview(m)) continue;
      final id = (m['id'] as String?) ?? '';
      if (id.isEmpty || !seen.contains(id)) n++;
    }
    return n;
  }

  /// Test only: forget the in-memory copy.
  static void resetForTest() {
    _loadedFor = '';
    _seen = <String>[];
  }
}
