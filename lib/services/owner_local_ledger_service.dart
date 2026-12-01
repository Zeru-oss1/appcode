import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/payment_event.dart';
import 'ethiopian_date_formatter.dart';
import 'local_history_range.dart';

/// Cursor over raw SQLite rows, never over the rows that happened to match.
typedef OwnerLedgerCursor = ({int createdAtMs, String id});
typedef OwnerLedgerPage = ({
  List<Map<String, dynamic>> rows,
  OwnerLedgerCursor? next,
});

const int ownerLedgerPageSize = 15;

/// One successful value and at most one joinable read for the current key.
/// The caller's scope owns this slot; failures are not remembered as empty data.
class OwnerLedgerReadMemo<T extends Object> {
  Object? _key;
  Object? _token;
  T? _value;
  Future<T?>? _pending;
  DateTime? _readAt;
  DateTime? _validUntil;

  T? current(Object key, DateTime now) => _key == key &&
      _readAt != null && !now.isBefore(_readAt!) &&
      (_validUntil == null || now.isBefore(_validUntil!)) ? _value : null;

  Future<T?> read({
    required Object key,
    required DateTime now,
    required Future<T?> Function() load,
    DateTime? Function(T)? validUntil,
  }) {
    final saved = current(key, now);
    if (saved != null) return Future<T?>.value(saved);
    final pending = _pending;
    if (_key == key && pending != null) return pending;
    final token = Object();
    _token = token;
    _key = key;
    _value = null;
    _readAt = now;
    _validUntil = null;
    final read = Future<T?>.microtask(load).then((value) {
      if (value != null && identical(token, _token)) {
        _validUntil = validUntil?.call(value);
        _value = value;
      }
      return value;
    }).whenComplete(() {
      if (identical(token, _token)) _pending = null;
    });
    _pending = read;
    return read;
  }

  void clear() {
    _token = null;
    _key = null;
    _value = null;
    _pending = null;
    _readAt = null;
    _validUntil = null;
  }
}

/// A cache key shares the same day's aggregate, even when Today was picked.
(int, int, int) ownerDayReadKey(int revision, LocalHistoryRange day) => (
  revision, day.start.millisecondsSinceEpoch, day.end.millisecondsSinceEpoch,
);

/// One user action scans a bounded batch. Even a batch without any matches
/// returns its continuation; a failed read is not an exhausted result.
Future<OwnerLedgerPage?> scanOwnerLedgerPages({
  required Future<OwnerLedgerPage?> Function(OwnerLedgerCursor?) read,
  required bool Function(Map<String, dynamic>) matches,
  required bool Function() isCurrent,
  required bool filtered,
  OwnerLedgerCursor? cursor,
}) async {
  final rows = <Map<String, dynamic>>[];
  final maxPages = filtered ? 4 : 1;
  for (var i = 0; i < maxPages && isCurrent(); i++) {
    final page = await read(cursor);
    if (!isCurrent() || page == null) return null;
    rows.addAll(page.rows.where(matches));
    cursor = page.next;
    if (cursor == null || rows.length >= ownerLedgerPageSize) break;
  }
  return isCurrent() ? (rows: rows, next: cursor) : null;
}

bool ownerLedgerMatchesText(Map<String, dynamic> row, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final minor = row['amountMinor'] as int? ?? 0;
  final amount = '${minor ~/ 100}.${(minor % 100).toString().padLeft(2, '0')}';
  return ((row['customerName'] as String?) ?? '').toLowerCase().contains(q) ||
      amount.contains(q);
}

/// Per-day totals of INCOMING payments captured on this phone (local SQLite).
///
/// Money is kept as integer minor units (Rule 5). `double` is never used here.
/// Part C (owner D5b + O98, 2026-11-03): counted by the real Task 6 state, not by
/// the old server-upload status (payments are no longer uploaded).
/// §7t (owner E2): confirmed = an employee confirmed it (claimed) ONLY; waiting =
/// still looking for a request + offered to an employee; review = please check.
/// §7w: today's payment count against yesterday's whole day. Counts only (integers).
/// Yesterday 0 → no percent (can not divide by 0); the difference is today's count.
class DailyChange {
  final int today;
  final int? yesterday; // null = unknown
  const DailyChange(this.today, this.yesterday);

  bool get known => yesterday != null;
  int get diff => today - (yesterday ?? 0);
  bool get hasPercent => (yesterday ?? 0) > 0;

  /// Rounded to the nearest whole percent (integer math), signed.
  int get percent {
    final int y = yesterday ?? 0;
    if (y <= 0) return 0;
    final int d = diff.abs();
    final int p = (d * 100 + y ~/ 2) ~/ y;
    return diff < 0 ? -p : p;
  }
}

/// O93 (§8a): a `suspect` payment (bank date/time does not fit its arrival) is in
/// [reviewCount] but NOT in [totalCount] / [totalMinor] — today's income.
class OwnerLedgerTotals {
  final int totalCount;
  final int confirmedCount;
  final int waitingCount;
  final int reviewCount;
  final int noRequestCount; // the owner's own income (no request took it)
  final int totalMinor;
  final DateTime? nextCheckingChange;

  const OwnerLedgerTotals({
    required this.totalCount,
    required this.confirmedCount,
    required this.waitingCount,
    required this.reviewCount,
    required this.noRequestCount,
    required this.totalMinor,
    this.nextCheckingChange,
  });

  static const OwnerLedgerTotals empty = OwnerLedgerTotals(
    totalCount: 0,
    confirmedCount: 0,
    waitingCount: 0,
    reviewCount: 0,
    noRequestCount: 0,
    totalMinor: 0,
  );
}

/// O104: what one [ዝለል]/[አቋርጥ] tap did.
enum OwnerSkipOutcome {
  skipped, // stopped: never goes to an employee, stays in today's income
  review, // bank time disagrees → "needs review", not income
  needsNetwork, // time could not be checked → nothing changed
  refused, // not stopped (offered meanwhile, or an error)
}

/// Where one payment stands for the owner (part C, owner D5b 2026-11-03).
enum OwnerPaymentState {
  confirmed, // an employee confirmed it (offer claimed)
  sent, // shown to an employee, not confirmed (yet)
  checking, // looking for a request / being sent
  review, // the owner must look at it
  noRequest, // no request took it
}

/// OwnerLocalLedgerService — reads the owner's incoming payments from the
/// phone's own SQLite (native Kotlin `NativePaymentDatabase`).
///
/// Why: the owner must see captured income even when Firestore has not
/// accepted it yet (offline, rejected, pending). Reading locally costs ZERO
/// Firestore reads.
///
/// Security: businessId / authUid are resolved NATIVELY (FirebaseAuth +
/// EncryptedPrefs). Nothing identity-related is sent from Dart.
///
/// Fail closed: any platform error returns an empty result and is logged
/// WITHOUT payment data. Never throws.
class OwnerLocalLedgerService {
  static final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  /// Foreground-only tick emitted after native SQLite commits a new payment.
  /// It carries no payment data; screens re-read their scoped local ledger.
  static Stream<void> get changes => _changesController.stream;

  static int _revision = 0;
  static int get revision => _revision;

  static void notifyChanged() {
    _revision++;
    if (!_changesController.isClosed) _changesController.add(null);
  }

  static const MethodChannel _channel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );

  /// O91: a request made up to this long after a payment can still take it, so
  /// an unmatched payment shows "checking" this long. = PaymentMatcher
  /// .GRACE_BEFORE_REQUEST_MS (Kotlin) = the `young` flag of getOwnerTotals.
  /// Replaces the old 30-minute pendingWindowMinutes (O77).
  static const Duration checkingWindow = Duration(minutes: 3); // §8b (owner): was 2

  /// The owner state of one payment from its native SQLite columns
  /// (match_status, offer_state; NativePaymentDatabase MATCH_* / OFFER_*).
  /// [young] = captured within [checkingWindow]. Unknown values never count as
  /// sent or as "no request": they stay "checking" (Rule: an unknown result is
  /// neither success nor failure).
  static OwnerPaymentState ownerStateOf({
    String? matchStatus,
    String? offerState,
    required bool young,
  }) {
    // §7u: the owner pressed [ዝለል] — his own income at once, no 2-minute wait.
    if (matchStatus == 'skipped') return OwnerPaymentState.noRequest;
    switch (offerState) {
      case 'claimed':
        return OwnerPaymentState.confirmed;
      case 'open':
      case 'published':
        return OwnerPaymentState.sent;
      case 'owner_review':
      case 'not_mine': // §8a: the employee sent it back
      case 'wrong_digits': // §8a: tries used up, nobody confirmed it
      case 'no_code':
      case 'overflow':
      case 'denied':
      case 'failed':
      case 'expired': // §7t: nobody confirmed it in time (judged on server time)
        return OwnerPaymentState.review;
      case 'retry':
        return OwnerPaymentState.checking;
      case 'late':
        return young ? OwnerPaymentState.checking : OwnerPaymentState.noRequest;
    }
    switch (matchStatus) {
      case 'conflict':
      case 'suspect':
        return OwnerPaymentState.review;
      case 'ineligible':
        // O147 (owner 2026-11-28): <10 ETB, >50,000 ETB, or unmatchable rows
        // never match an employee request — show "no request" at once instead
        // of "checking" for 2 minutes. Bad bank-time rows are already marked
        // 'suspect' (review) by O104 part C before becoming 'ineligible'.
        return OwnerPaymentState.noRequest;
      case 'none':
      case 'late':
      case 'legacy':
        return young ? OwnerPaymentState.checking : OwnerPaymentState.noRequest;
      default:
        // null / retry / one_tap / last_four not published yet: still working.
        return OwnerPaymentState.checking;
    }
  }

  /// Existing UI status values: forwarded / pending / notforwarded.
  static String uiStatusOf(OwnerPaymentState s) {
    switch (s) {
      case OwnerPaymentState.confirmed:
      case OwnerPaymentState.sent:
        return 'forwarded';
      case OwnerPaymentState.checking:
      case OwnerPaymentState.review:
        return 'pending';
      case OwnerPaymentState.noRequest:
        return 'notforwarded';
    }
  }

  /// Owner wording (2026-11-04): two things speak — "confirmed (by name)" and
  /// "needs review" (both soft). Everything else is quiet grey text, or nothing
  /// at all when no employee is connected (the top hint says it once). Never
  /// "not received", never the inner reason (a cheater could learn from it).
  /// An empty string = show no status line.
  static String stateLabel(
    OwnerPaymentState s, {
    required bool isAmharic,
    String? confirmedBy,
    List<String> offeredTo = const [],
    int employeeCount = 0,
    bool? hasEmployee,
    bool skipped = false,
  }) {
    switch (s) {
      case OwnerPaymentState.confirmed:
        if (confirmedBy != null && confirmedBy.isNotEmpty) {
          return isAmharic ? '✅ ተረጋግጧል · በ$confirmedBy' : '✅ Confirmed · by $confirmedBy';
        }
        return isAmharic ? '✅ ተረጋግጧል' : '✅ Confirmed';
      case OwnerPaymentState.sent:
        // §7v (owner phone test 2026-11-04): an offered payment is no longer "checking
        // for a request" — a request matched and the employee must confirm it. Not
        // "confirmed" until the server says claimed. Names only with two employees.
        if (employeeCount >= 2 && offeredTo.isNotEmpty) {
          final names = offeredTo.join(isAmharic ? ' እና ለ' : ' and ');
          return isAmharic
              ? '⏳ ለ$names ቀርቧል · ማረጋገጫ በመጠበቅ ላይ'
              : '⏳ Offered to $names · waiting for confirmation';
        }
        return isAmharic
            ? '⏳ ለሰራተኛ ቀርቧል · ማረጋገጫ በመጠበቅ ላይ'
            : '⏳ Offered to employee · waiting for confirmation';
      case OwnerPaymentState.checking:
        // §8b (owner phone test): the text is back so [አቋርጥ] beside it makes sense.
        if (hasEmployee == false) return '';
        return isAmharic ? 'ጥያቄ በመፈተሽ ላይ…' : 'Checking for a request…';
      case OwnerPaymentState.review:
        return isAmharic ? '⚠️ ግምገማ የሚፈልግ' : '⚠️ Needs review';
      case OwnerPaymentState.noRequest:
        if (hasEmployee == false) return '';
        // §8b: stopped by the owner ([አቋርጥ]) stays plain "not shared".
        if (skipped) return isAmharic ? 'ያልተጋራ' : 'Not shared';
        return isAmharic ? 'ያልተጋራ · ጥያቄ ያልተገኘለት' : 'Not shared · no request found';
    }
  }

  /// §8a (owner 2026-11-04): the review line of the DETAIL sheet only (the card
  /// keeps [stateLabel]). Exactly three reasons are named; every other review
  /// reason (equal code, ambiguous, suspect date/time, no code, overflow,
  /// failed…) stays "needs review" so the inner rules are not shown.
  static String reviewDetailLabel({String? offerState, required bool isAmharic}) {
    switch (offerState) {
      case 'denied': // rules refused the publish (the 20/50 daily offer limit)
        return isAmharic ? '⚠️ የቀን ገደብ አልቋል' : '⚠️ Daily limit reached';
      case 'wrong_digits': // §8a: the employee used all entries, none confirmed it
        return isAmharic
            ? '⚠️ በተሳሳተ ዲጂት ክፍያውን ለማረጋገጥ ተደጋግሞ ተሞክሯል'
            : '⚠️ Repeated wrong digits entered to verify payment';
      case 'not_mine': // employee: [❌ የእኔ አይደለም]
      case 'expired': // nobody confirmed it in time
        return isAmharic
            ? '⚠️ ለሰራተኛ ደርሶ አልተረጋገጠም'
            : '⚠️ Reached employee but not confirmed';
    }
    return isAmharic ? '⚠️ ግምገማ የሚፈልግ' : '⚠️ Needs review';
  }

  /// O93: false = this payment is NOT added to today's income (count + birr);
  /// it still counts as "review" and stays in the list (Rule 6).
  static bool countsAsIncome(String? matchStatus) => matchStatus != 'suspect';

  /// §7u: [ዝለል] is offered only while a payment is still being checked and was
  /// NOT offered to an employee yet, and only when the native skip would accept it
  /// (NativePaymentDatabase.skipPaymentForOwner): offer_state empty and match
  /// undecided / retry / none / late / ineligible. One tap, no question.
  static bool canSkipRow({
    String? matchStatus,
    String? offerState,
    required OwnerPaymentState state,
    bool? hasEmployee,
  }) {
    if (state != OwnerPaymentState.checking) return false;
    if (hasEmployee == false) return false;
    if (offerState != null && offerState.isNotEmpty) return false;
    switch (matchStatus) {
      case null:
      case 'retry':
      case 'none':
      case 'late':
      case 'ineligible':
        return true;
    }
    return false;
  }

  /// The owner pressed [ዝለል]/[አቋርጥ]. O104: a payment whose bank time was not
  /// judged yet is judged on the phone first (no network) — it is stopped,
  /// moved to review (suspect), or left unchanged when no trusted clock exists.
  /// Fails closed ([OwnerSkipOutcome.refused]) on any error; screens re-read on
  /// the change signal.
  static Future<OwnerSkipOutcome> skipPayment(String id) async {
    if (id.isEmpty) return OwnerSkipOutcome.refused;
    try {
      final dynamic raw = await _channel.invokeMethod('skipOwnerPayment', {'id': id});
      // Re-read either way: a refused skip means the state changed meanwhile.
      notifyChanged();
      return skipOutcomeOf(raw);
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] OWNER_SKIP_FAILED error=${e.runtimeType}');
      return OwnerSkipOutcome.refused;
    }
  }

  /// O104: native answer → outcome. `true` is an older native build ("stopped").
  static OwnerSkipOutcome skipOutcomeOf(Object? raw) {
    if (raw == true || raw == 'skipped') return OwnerSkipOutcome.skipped;
    if (raw == 'suspect') return OwnerSkipOutcome.review;
    if (raw == 'need_clock') return OwnerSkipOutcome.needsNetwork;
    return OwnerSkipOutcome.refused;
  }

  /// O104 (owner 2026-11-27): the phone time is "Automatic" (network-set).
  /// Any error → false (fail closed: the time page shows; "check again" works).
  static Future<bool> isPhoneClockTrusted() async {
    try {
      final dynamic ok = await _channel.invokeMethod('isPhoneClockTrusted');
      return ok == true;
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] PHONE_CLOCK_CHECK_FAILED error=${e.runtimeType}');
      return false;
    }
  }

  /// O104: opens the phone's Date & time settings (else the main settings).
  static Future<bool> openDateSettings() async {
    try {
      final dynamic ok = await _channel.invokeMethod('openDateSettings');
      return ok == true;
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] DATE_SETTINGS_FAILED error=${e.runtimeType}');
      return false;
    }
  }

  // ── §7t employee names (owner E1 + point 3) ─────────────────────────────
  // uid → name of this shop's employees, cached on the phone per business so
  // names show at once (and with data off). Removed employees stay (history),
  // bounded by [_maxNames]. Names never go to logs.
  static const int _maxNames = 20;
  static String _namesBusinessId = '';
  static Map<String, String> _names = const {};
  static bool? _hasEmployee; // null = not known yet (no banner, neutral label)

  static bool? get hasConnectedEmployee => _hasEmployee;
  // How many employees are connected right now (this session; 0 until the list arrives).
  static int _connectedCount = 0;

  static String? employeeName(String uid) {
    final n = _names[uid];
    return (n == null || n.trim().isEmpty) ? null : n.trim();
  }

  static String _namesKey(String businessId) => 'owner_employee_names_v1_$businessId';
  static String _hasKey(String businessId) => 'owner_has_employee_v1_$businessId';

  /// Loads the cached names of [businessId] (call when the owner screen opens).
  static Future<void> loadEmployeeCache(String businessId) async {
    final b = businessId.trim();
    if (b.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_namesKey(b));
      final decoded = raw == null ? null : jsonDecode(raw);
      final names = <String, String>{};
      if (decoded is Map) {
        decoded.forEach((k, v) {
          if (k is String && v is String) names[k] = v;
        });
      }
      final connected = prefs.getBool(_hasKey(b));
      if (_namesBusinessId == b && _hasEmployee == connected && mapEquals(_names, names)) return;
      _namesBusinessId = b;
      _names = names;
      _hasEmployee = connected;
      notifyChanged();
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] EMPLOYEE_CACHE_LOAD_FAILED error=${e.runtimeType}');
    }
  }

  /// The live employee list arrived (owner_main_screen): remember names and
  /// whether any employee is connected; screens re-read when it changed.
  static Future<void> setEmployees(
    String businessId,
    List<Map<String, dynamic>> employees,
  ) async {
    final b = businessId.trim();
    if (b.isEmpty) return;
    final names = <String, String>{if (_namesBusinessId == b) ..._names};
    var connected = false;
    var count = 0;
    for (final e in employees) {
      if (e['status'] != 'accepted') continue;
      connected = true;
      count++;
      final id = e['id'];
      final name = e['name'];
      if (id is String && id.isNotEmpty && name is String && name.trim().isNotEmpty) {
        names.remove(id); // re-insert = most recent last
        names[id] = name.trim();
      }
    }
    while (names.length > _maxNames) {
      names.remove(names.keys.first);
    }
    final changed = _namesBusinessId != b ||
        _hasEmployee != connected ||
        jsonEncode(names) != jsonEncode(_names);
    _namesBusinessId = b;
    _names = names;
    _hasEmployee = connected;
    final bool countChanged = _connectedCount != count;
    _connectedCount = count;
    if (!changed && !countChanged) return;
    if (!changed) {
      notifyChanged();
      return;
    }
    notifyChanged();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_namesKey(b), jsonEncode(names));
      await prefs.setBool(_hasKey(b), connected);
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] EMPLOYEE_CACHE_SAVE_FAILED error=${e.runtimeType}');
    }
  }

  /// Sign-out / account switch: forget the in-memory names (prefs stay per shop).
  static void clearEmployeeNames() {
    _namesBusinessId = '';
    _names = const {};
    _hasEmployee = null;
    _connectedCount = 0;
  }

  /// Employee uids the payment was offered to, from native match_candidates
  /// ("requestId:employeeUid,…"; OfferPlanner.encodeCandidates). Order kept.
  static List<String> candidateEmployees(String? encoded) {
    final out = <String>[];
    for (final part in (encoded ?? '').split(',')) {
      final bits = part.split(':');
      if (bits.length == 2 && bits[1].trim().isNotEmpty && !out.contains(bits[1].trim())) {
        out.add(bits[1].trim());
      }
    }
    return out;
  }

  /// §7t point 2 (owner): when the earliest "looking for a request" row turns
  /// "no request" (2 minutes after capture), or null — one timer, not a loop.
  static Duration? nextCheckingFlip(List<Map<String, dynamic>> rows, DateTime now) {
    Duration? best;
    for (final m in rows) {
      if (m['ownerState'] != OwnerPaymentState.checking.name || m['young'] != true) continue;
      final at = m['capturedAtMs'];
      if (at is! int) continue;
      final left = DateTime.fromMillisecondsSinceEpoch(at).add(checkingWindow).difference(now);
      final d = left.isNegative ? Duration.zero : left;
      if (best == null || d < best) best = d;
    }
    return best;
  }

  /// Session-only "dismissed" ids (UI hint only; money is still counted).
  static final Set<String> ignoredIds = <String>{};
  static void ignore(String id) {
    if (id.isNotEmpty) ignoredIds.add(id);
  }

  /// Latest incoming payments (newest first), mapped to the Owner UI shape.
  Future<List<Map<String, dynamic>>> recentIncoming({int limit = 20}) async =>
      await recentIncomingOrNull(limit: limit) ?? const [];

  /// Task 10 Step 2: same local read as [recentIncoming], but a failed read is
  /// null (the Messages page shows "ማግኘት አልተቻለም"), while an empty day stays [].
  /// Local SQLite only — no network.
  Future<List<Map<String, dynamic>>?> recentIncomingOrNull({
    int limit = 20,
    String? expectedBusinessId,
  }) async {
    // No row, identity, reference, amount or notification payload is logged.
    // ignore: avoid_print
    print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_STARTED method=recentIncoming');
    try {
      final dynamic raw = await _channel.invokeMethod('getOwnerIncoming', {
        'limit': limit,
        if (expectedBusinessId != null) 'expectedBusinessId': expectedBusinessId,
      });
      if (raw is! List) {
        // ignore: avoid_print
        print(
          '[PaybirrLedgerDiag] UI_LEDGER_QUERY_INVALID_RESULT method=recentIncoming',
        );
        return null;
      }
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_RESULT method=recentIncoming count=${raw.length}');
      final out = <Map<String, dynamic>>[];
      for (final item in raw) {
        try {
          out.add(_mapRow(
            Map<String, dynamic>.from(item as Map),
            expectedBusinessId: expectedBusinessId,
          ));
        } catch (e) {
          // Skip one bad row; never lose the whole list.
          // ignore: avoid_print
          print('[PaybirrLedgerDiag] UI_LEDGER_ROW_MAPPING_FAILED error=${e.runtimeType}');
        }
      }
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_MAPPING_RESULT count=${out.length}');
      return out;
    } catch (e) {
      // ignore: avoid_print
      print(
        '[PaybirrLedgerDiag] UI_LEDGER_QUERY_FAILED method=recentIncoming error=${e.runtimeType}',
      );
      return null;
    }
  }

  /// A page of capture-time rows for the Messages screen. Bank time remains
  /// in the display fields. A malformed native page is an error, not empty.
  Future<OwnerLedgerPage?> incomingPage({
    required LocalHistoryRange range,
    required String businessId,
    OwnerLedgerCursor? cursor,
  }) async {
    try {
      final raw = await _channel.invokeListMethod<Object?>('getOwnerIncomingRange', {
        'expectedBusinessId': businessId,
        'fromMs': range.start.millisecondsSinceEpoch,
        'toMs': range.end.millisecondsSinceEpoch,
        'limit': ownerLedgerPageSize,
        if (cursor != null) 'cursorCreatedAt': cursor.createdAtMs,
        if (cursor != null) 'cursorId': cursor.id,
      });
      if (raw == null || raw.length > ownerLedgerPageSize + 1) return null;
      final rows = <Map<String, dynamic>>[];
      var last = cursor;
      for (final item in raw.take(ownerLedgerPageSize)) {
        final row = Map<String, dynamic>.from(item as Map);
        final id = row['id'] as String;
        final at = row['created_at'] as int;
        if (id.isEmpty || !range.contains(DateTime.fromMillisecondsSinceEpoch(at)) ||
            (last != null && (at > last.createdAtMs ||
                (at == last.createdAtMs && id.compareTo(last.id) >= 0)))) {
          return null;
        }
        last = (createdAtMs: at, id: id);
        rows.add(_mapRow(row, expectedBusinessId: businessId));
      }
      return (rows: rows, next: raw.length > ownerLedgerPageSize ? last : null);
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] LEDGER_RANGE_READ_FAILED error=${e.runtimeType}');
      return null;
    }
  }

  /// §7w: how many payments arrived on the device-local calendar day before today
  /// (whole day, not "so far"). null = could not be read — never a fake 0.
  Future<int?> yesterdayCount() async {
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day - 1);
      final end = DateTime(now.year, now.month, now.day);
      final dynamic raw = await _channel.invokeMethod('getOwnerTotals', {
        'fromMs': start.millisecondsSinceEpoch,
        'toMs': end.millisecondsSinceEpoch,
      });
      if (raw is! List) return null;
      int count = 0;
      for (final item in raw) {
        final row = item as Map;
        // O93 (§8a): same rule as today's total, so the comparison is fair.
        if (!countsAsIncome(row['match_status'] as String?)) continue;
        count += (row['item_count'] as num?)?.toInt() ?? 0;
      }
      return count;
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_FAILED method=yesterdayCount error=${e.runtimeType}');
      return null;
    }
  }

  /// Totals for the device-local calendar day (today).
  Future<OwnerLedgerTotals> todayTotals() async {
    // ignore: avoid_print
    print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_STARTED method=todayTotals');
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day);
      final end = DateTime(now.year, now.month, now.day + 1);
      final dynamic raw = await _channel.invokeMethod('getOwnerTotals', {
        'fromMs': start.millisecondsSinceEpoch,
        'toMs': end.millisecondsSinceEpoch,
      });
      if (raw is! List) {
        // ignore: avoid_print
        print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_INVALID_RESULT method=todayTotals');
        return OwnerLedgerTotals.empty;
      }
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_RESULT method=todayTotals groups=${raw.length}');

      int confirmed = 0, waiting = 0, review = 0, noRequest = 0, minor = 0;
      int notIncome = 0;
      for (final item in raw) {
        final row = Map<String, dynamic>.from(item as Map);
        final int count = (row['item_count'] as num?)?.toInt() ?? 0;
        final int sum = (row['sum_minor'] as num?)?.toInt() ?? 0;
        // Native groups by match_status, so a suspect group is exactly its rows.
        if (countsAsIncome(row['match_status'] as String?)) {
          minor += sum;
        } else {
          notIncome += count;
        }
        final state = ownerStateOf(
          matchStatus: row['match_status'] as String?,
          offerState: row['offer_state'] as String?,
          young: ((row['young'] as num?)?.toInt() ?? 0) == 1,
        );
        switch (state) {
          case OwnerPaymentState.confirmed:
            confirmed += count;
            break;
          case OwnerPaymentState.sent:
          case OwnerPaymentState.checking:
            waiting += count;
            break;
          case OwnerPaymentState.review:
            review += count;
            break;
          case OwnerPaymentState.noRequest:
            noRequest += count;
            break;
        }
      }
      return OwnerLedgerTotals(
        totalCount: confirmed + waiting + review + noRequest - notIncome,
        confirmedCount: confirmed,
        waitingCount: waiting,
        reviewCount: review,
        noRequestCount: noRequest,
        totalMinor: minor,
      );
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_FAILED method=todayTotals error=${e.runtimeType}');
      return OwnerLedgerTotals.empty;
    }
  }

  /// Task 10 Step 2 (review 2026-11-13): today's totals for the Messages page,
  /// where a failed local read must show "Could not load", never a fake 0.
  /// Same native query and rules as [todayTotals]; null = could not be read.
  /// [todayTotals] keeps its old contract (empty on error) for Home.
  Future<OwnerLedgerTotals?> todayTotalsOrNull() => dayTotals(DateTime.now());

  /// Task 10 Step 2: totals for ONE device-local calendar day (the day the owner
  /// picked on the Messages page). Same native query and the same rules as
  /// [todayTotals] (created_at day, suspect not income). null = could not be
  /// read — the caller shows "unknown", never a fake 0. [todayTotals] is unchanged.
  Future<OwnerLedgerTotals?> dayTotals(DateTime day, {String? expectedBusinessId}) async {
    try {
      final range = LocalHistoryRange.day(day);
      final Object? raw = await _channel.invokeMethod<Object?>('getOwnerTotals', {
        'fromMs': range.start.millisecondsSinceEpoch,
        'toMs': range.end.millisecondsSinceEpoch,
        if (expectedBusinessId != null) 'expectedBusinessId': expectedBusinessId,
      });
      if (raw is! List) {
        // ignore: avoid_print
        print(
          '[PaybirrLedgerDiag] UI_LEDGER_QUERY_INVALID_RESULT method=dayTotals',
        );
        return null;
      }
      return totalsFromGroups(raw);
    } catch (e) {
      // ignore: avoid_print
      print(
        '[PaybirrLedgerDiag] UI_LEDGER_QUERY_FAILED method=dayTotals error=${e.runtimeType}',
      );
      return null;
    }
  }

  /// The [todayTotals] counting rules as a pure function over the native
  /// `getOwnerTotals` groups. Throws on a malformed group (the caller fails closed).
  static OwnerLedgerTotals totalsFromGroups(List<dynamic> raw) {
    int confirmed = 0, waiting = 0, review = 0, noRequest = 0, minor = 0;
    int notIncome = 0;
    DateTime? nextCheckingChange;
    for (final item in raw) {
      final row = Map<String, dynamic>.from(item as Map);
      final int count = (row['item_count'] as num?)?.toInt() ?? 0;
      final int sum = (row['sum_minor'] as num?)?.toInt() ?? 0;
      if (countsAsIncome(row['match_status'] as String?)) {
        minor += sum;
      } else {
        notIncome += count;
      }
      final match = row['match_status'] as String?;
      final offer = row['offer_state'] as String?;
      final young = ((row['young'] as num?)?.toInt() ?? 0) == 1;
      final state = ownerStateOf(matchStatus: match, offerState: offer, young: young);
      final earliest = row['earliest_capture_ms'];
      if (young && earliest is int && state !=
          ownerStateOf(matchStatus: match, offerState: offer, young: false)) {
        final flip = DateTime.fromMillisecondsSinceEpoch(earliest).add(checkingWindow);
        if (nextCheckingChange == null || flip.isBefore(nextCheckingChange)) {
          nextCheckingChange = flip;
        }
      }
      switch (state) {
        case OwnerPaymentState.confirmed:
          confirmed += count;
          break;
        case OwnerPaymentState.sent:
        case OwnerPaymentState.checking:
          waiting += count;
          break;
        case OwnerPaymentState.review:
          review += count;
          break;
        case OwnerPaymentState.noRequest:
          noRequest += count;
          break;
      }
    }
    return OwnerLedgerTotals(
      totalCount: confirmed + waiting + review + noRequest - notIncome,
      confirmedCount: confirmed,
      waitingCount: waiting,
      reviewCount: review,
      noRequestCount: noRequest,
      totalMinor: minor,
      nextCheckingChange: nextCheckingChange,
    );
  }

  // ── helpers ────────────────────────────────────────────────────────────

  Map<String, dynamic> _mapRow(Map<String, dynamic> row, {String? expectedBusinessId}) {
    final int minor = (row['amount_minor'] as num?)?.toInt() ?? 0;
    final int? ms =
        (row['source_event_time'] as num?)?.toInt() ??
        (row['created_at'] as num?)?.toInt();
    final DateTime? dt = ms != null
        ? DateTime.fromMillisecondsSinceEpoch(ms)
        : null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    String labelAm = '';
    String labelEn = '';
    String compactDateAm = '';
    String compactDateEn = '';
    if (dt != null) {
      compactDateAm = EthiopianDateFormatter.compact(dt, isAmharic: true);
      compactDateEn = EthiopianDateFormatter.compact(dt, isAmharic: false);
      final d = DateTime(dt.year, dt.month, dt.day);
      if (d == today) {
        labelAm = 'ዛሬ';
        labelEn = 'Today';
      } else if (d == yesterday) {
        labelAm = 'ትናንት';
        labelEn = 'Yesterday';
      } else {
        labelAm = EthiopianDateFormatter.full(dt, isAmharic: true);
        labelEn = EthiopianDateFormatter.full(dt, isAmharic: false);
      }
    }

    final String provider = ((row['provider_id'] as String?) ?? '')
        .toLowerCase();
    final String id = (row['id'] as String?) ?? '';
    final String txn = (row['transaction_id'] as String?) ?? '';

    // Part C (owner D5b): the real Task 6 state from native SQLite. `young` uses
    // created_at (phone capture time), the same clock as getOwnerTotals.
    final int? capturedMs = (row['created_at'] as num?)?.toInt();
    final bool young = capturedMs == null ||
        DateTime.now()
                .difference(DateTime.fromMillisecondsSinceEpoch(capturedMs))
                .compareTo(checkingWindow) <
            0;
    final OwnerPaymentState matchState = ownerStateOf(
      matchStatus: row['match_status'] as String?,
      offerState: row['offer_state'] as String?,
      young: young,
    );
    // Above the request cap, keep the income without employee-flow hints.
    // O147: below the 10 ETB request minimum, skip the "checking" window even
    // before the native matcher writes 'ineligible'. Both (<10 / >50,000 ETB)
    // show plain «ያልተጋራ» (owner phone test), never "no request found".
    // Review warnings (especially suspect time) must remain visible.
    final bool personalIncome = minor > PaymentEvent.maxAmountMinor;
    final bool belowMatchMin = minor > 0 && minor < PaymentEvent.minAmountMinor;
    final bool ineligibleAmount = personalIncome || belowMatchMin;
    final OwnerPaymentState state =
        ineligibleAmount && matchState != OwnerPaymentState.review
            ? OwnerPaymentState.noRequest
            : matchState;
    final String uiStatus =
        ignoredIds.contains(id) ? 'ignored' : uiStatusOf(state);

    // §7t: who it was offered to / who confirmed it (names from the local cache).
    final useNames = expectedBusinessId == null || expectedBusinessId == _namesBusinessId;
    final List<String> offeredNames = [
      if (useNames)
        for (final uid in candidateEmployees(row['match_candidates'] as String?))
          employeeName(uid) ?? '',
    ].where((n) => n.isNotEmpty).toList();
    final String? claimedUid = row['offer_claimed_by'] as String?;
    final String? confirmedBy = !useNames || claimedUid == null
        ? null
        : employeeName(claimedUid);
    String label(bool am) => stateLabel(
          state,
          isAmharic: am,
          confirmedBy: confirmedBy,
          offeredTo: offeredNames,
          employeeCount: useNames ? _connectedCount : 0,
          hasEmployee: useNames ? _hasEmployee : null,
          // O147: <10 / >50,000 ETB never match a request → plain «ያልተጋራ».
          skipped: row['match_status'] == 'skipped' || ineligibleAmount,
        );
    String reviewDetail(bool am) => state == OwnerPaymentState.review
        ? (personalIncome
            ? stateLabel(state, isAmharic: am)
            : reviewDetailLabel(
                offerState: row['offer_state'] as String?, isAmharic: am))
        : '';
    final String employeeShown = !personalIncome && state == OwnerPaymentState.confirmed
        ? (confirmedBy ?? '')
        : '';
    final bool canSkip =
        !personalIncome &&
        !ignoredIds.contains(id) &&
        canSkipRow(
          matchStatus: row['match_status'] as String?,
          offerState: row['offer_state'] as String?,
          state: state,
          hasEmployee: _hasEmployee,
        );

    return {
      'id': id,
      'customerName': (row['sender_name'] as String?) ?? '',
      'customerPhone': '',
      'customerAccount': (row['sender_account'] as String?) ?? '', // Work B3: masked account
      'amount': minor / 100.0, // display only (Rule 5)
      'amountMinor': minor,
      'bank': provider.contains('telebirr')
          ? 'Telebirr'
          : (provider.contains('cbe')
                ? 'CBE'
                // O95: 'Abyssinia' = the key of the owner's bank filter
                // (BankFilterService), so the filter finds BOA rows.
                : (provider.contains('boa')
                      ? 'Abyssinia'
                      // O95: 'Awash' = the owner's bank-filter key (BankFilterService)
                      // and the Txn ID label in MessageDetailSheet.
                      : (provider.contains('awash') ? 'Awash' : provider))),
      'status': uiStatus,
      'ownerState': state.name,
      'personalIncome': personalIncome,
      'stateLabelAm': label(true),
      'stateLabelEn': label(false),
      'reviewDetailAm': reviewDetail(true),
      'reviewDetailEn': reviewDetail(false),
      'young': young,
      'canSkip': canSkip,
      'capturedAtMs': capturedMs,
      'employeeName': employeeShown,
      'time': dt != null ? _formatTime(dt) : '',
      'dateTime': dt,
      'dateLabelAm': labelAm,
      'dateLabelEn': labelEn,
      'compactDateAm': compactDateAm,
      'compactDateEn': compactDateEn,
      'referenceNumber': txn.isNotEmpty ? txn : '',
      'rawSms': '', // raw SMS never leaves SQLite (Rule 9/11)
      'source': 'local',
    };
  }

  static String _formatTime(DateTime dt) {
    final int h = dt.hour;
    final String m = dt.minute.toString().padLeft(2, '0');
    final String ampm = h < 12 ? 'ጠዋት' : 'ከሰዓት';
    final int hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$hour12:$m $ampm';
  }
}
