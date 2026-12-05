import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/offer.dart';
import '../models/payment_request.dart';
import 'app_session.dart';

/// Task 6 part B2-2 — the employee side of offers (STEP4-TASK6.md §3r, R7/R8/R10).
///
/// - One listener, only while the employee has an open request: offers naming
///   him, created in the last [window], newest first, at most [listLimit].
///   Kept while the app is in the background; re-subscribed only when the
///   list is full and older than [refreshEvery] (2026-11-01, see [sync]), and
///   once when the app comes back from the background (2026-11-02, see
///   [refreshAfterResume]). `onError` clears the offers (fail closed:
///   no card) and retries after [_retryAfterError], at most [_maxErrors] times
///   for the same open requests.
/// - A [ChangeNotifier]: an open offer dialog follows live changes (Q3
///   downgrade, owner review, claimed) instead of a stale snapshot.
/// - Entry (step 1) and claim (step 2) are transactions: offline they fail
///   instead of being queued. firestore.rules is the authority for every
///   limit; the phone only mirrors it to choose the values the rules accept.
/// - Logs carry error types only — never a code, name, amount or id.
class OfferService extends ChangeNotifier {
  OfferService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    ValueListenable<bool>? paused,
    Duration pauseWait = pauseDenialWait,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _paused = paused ?? AppSession.employeePaused,
       _pauseWait = pauseWait;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final ValueListenable<bool> _paused;
  final Duration _pauseWait;

  /// How long a permission-denied write waits for the owner's pause to reach
  /// the phone through the existing invitation listener (step 7).
  static const Duration pauseDenialWait = Duration(seconds: 2);

  /// True when [paused] is already true or turns true within [wait]. One
  /// listener and one timer on the notifier, both always released; no
  /// Firestore call and no polling.
  static Future<bool> pausedWithin(ValueListenable<bool> paused, Duration wait) {
    if (paused.value) return Future<bool>.value(true);
    if (wait <= Duration.zero) return Future<bool>.value(false);
    final done = Completer<bool>();
    void onChange() {
      if (paused.value && !done.isCompleted) done.complete(true);
    }

    paused.addListener(onChange);
    final timer = Timer(wait, () {
      if (!done.isCompleted) done.complete(false);
    });
    return done.future.whenComplete(() {
      timer.cancel();
      paused.removeListener(onChange);
    });
  }

  /// A permission-denied answer is the owner's pause, not a wrong code or a
  /// lock, when the pause is known now or arrives within [_pauseWait].
  Future<bool> _deniedByPause() => pausedWithin(_paused, _pauseWait);

  static const int listLimit = 10; // = firestore.rules list bound
  static const int windowMinutes = 20;
  static const Duration window = Duration(minutes: windowMinutes);
  static const Duration refreshEvery = Duration(minutes: 5);
  static const Duration _retryAfterError = Duration(minutes: 1);
  static const int _maxErrors = 3;
  static const Duration _timeout = Duration(seconds: 8);

  // Owner rules (§3q; widened 2026-11-01 §7l for a new app): same for free and
  // premium — security, not quota. Must equal firestore.rules (isEntryWrite,
  // isEntryCount): 3 different numbers per request; 10 wrong a UTC day or 6 in
  // a row (two fully wrong requests) lock the code box until 03:00 EAT.
  static const int maxEntriesPerRequest = 3;
  static const int maxWrongPerDay = 10;
  static const int maxWrongInARow = 6;
  // A 2-character reference entry keeps the earlier, stricter 5 / 3.
  static const int maxWrongPerDayReference = 5;
  static const int maxWrongInARowReference = 3;
  static const int _dayMs = 86400000;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String? _key;
  // Open request ids last seen (only resets the error budget; the query
  // itself does not depend on them — 2026-11-01: no re-read per request).
  String? _idsKey;
  DateTime? _startedAt;
  // Wall clock of the last listener error (not the server frame).
  DateTime? _failedAt;
  int _errors = 0;
  List<Offer> _offers = const [];
  bool _mayOverflow = false;
  // createdAt of the oldest offer in a full (10) result; null when unknown.
  DateTime? _oldestListed;
  // Owner 2026-10-29: UTC day on which this employee's 4-digit entries are
  // locked (5 wrong / 3 in a row). Memory only; the rules stay the authority.
  int? _lockedDay;

  bool isEntryLockedOn(DateTime serverNow) => _lockedDay == utcDay(serverNow);
  void markEntryLocked(DateTime serverNow) => _lockedDay = utcDay(serverNow);

  // Owner 2026-10-31: payer first names (offerHints), only where the rules
  // allow it (2+ similar open payments, or the employee's own claim).
  // Memory only, never logged.
  final Map<String, String> _hints = {};

  // Owner 2026-11-01 (§7n, reads): what the server holds for this employee,
  // learned from his own reads and writes. Only HE changes it, so opening the
  // code box again costs no read. Dropped on any unknown outcome, refusal,
  // day change or sign-out (the rules stay the authority either way).
  final Map<String, List<String?>> _attemptsCache = {};
  int? _counterKnownDay;
  bool _hasSnapshot = false;

  /// The listener delivered data since it (re)started — an empty list then
  /// really means "no offer", not "not loaded yet".
  bool get hasSnapshot => _hasSnapshot;

  // 2026-11-02: after a (re)start the first snapshot usually comes from the
  // phone's cache — maybe from before the background. Until the server has
  // answered once (bounded by [freshWaitMax]: offline it falls back to the
  // old behaviour) no request is called "over" from that list.
  bool _awaitingServer = false;
  final Stopwatch _sinceAwait = Stopwatch(); // since the server answer is awaited
  final Stopwatch _sinceListen = Stopwatch(); // since the listener (re)started
  // The query's lower createdAt bound: a resume refresh reuses it, so the SDK
  // resumes the same query (only changes are read) instead of a new one.
  Timestamp? _cutoff;
  static const Duration freshWaitMax = Duration(seconds: 20);
  // Back from the background: one re-subscribe at most this often (reads).
  static const Duration resumeRefreshEvery = Duration(seconds: 30);
  final Stopwatch _sinceResumeRefresh = Stopwatch();

  /// Data the screen may trust for "no payment came": loaded, and either the
  /// server answered since the listener (re)started or [freshWaitMax] passed.
  bool get hasFreshSnapshot =>
      _hasSnapshot && !(_awaitingServer && _sinceAwait.elapsed < freshWaitMax);

  void _awaitServer() {
    _awaitingServer = true;
    _sinceAwait
      ..reset()
      ..start();
  }

  /// Saved entries of [requestId] known from this session, or null.
  List<String?>? cachedAttempts(String requestId) => _attemptsCache[requestId];

  /// Today's lock state is known without a read.
  bool lockKnownOn(DateTime serverNow) => _counterKnownDay == utcDay(serverNow);

  void forgetEntries(String requestId) => _attemptsCache.remove(requestId);
  final Set<String> _hintReads = {};
  static const int _hintsMax = 50;

  /// Called after every change of [offers] / [mayOverflow].
  VoidCallback? onChanged;

  List<Offer> get offers => _offers;

  // Cached and local optimistic snapshots may display a preview but cannot
  // create a durable employee confirmation.
  Map<String, DateTime?> _confirmedClaims = const {};
  bool claimConfirmedByServer(String offerId) => _confirmedClaims.containsKey(offerId);
  DateTime? serverClaimTime(String offerId) => _confirmedClaims[offerId];
  static DateTime? _serverTime(Object? value) => value is Timestamp ? value.toDate() : null;

  /// 10 results: an offer for this employee may be missing → "call owner".
  bool get mayOverflow => _mayOverflow;

  /// Owner 2026-11-01 (O89): is the list complete for a request created at
  /// [requestCreatedAt]? An offer can name a request only after it exists,
  /// and the list holds the newest 10 — so if even the oldest listed offer is
  /// older than the request, nothing for it can be missing. Unknown → false.
  bool listCompleteFor(DateTime requestCreatedAt) => listComplete(
    mayOverflow: _mayOverflow,
    oldestListed: _oldestListed,
    requestCreatedAt: requestCreatedAt,
  );

  static bool listComplete({
    required bool mayOverflow,
    required DateTime? oldestListed,
    required DateTime requestCreatedAt,
  }) {
    if (!mayOverflow) return true;
    return oldestListed != null && oldestListed.isBefore(requestCreatedAt);
  }

  DocumentReference<Map<String, dynamic>> _business(String businessId) =>
      _firestore.collection('businesses').doc(businessId);

  /// Starts, keeps or refreshes the listener; pauses it when nothing is open.
  ///
  /// Owner 2026-11-01 (§7l, reads): the query depends only on shop + user,
  /// so a new request or a tab switch never re-reads it (coming back from the
  /// background: [refreshAfterResume]). It is re-subscribed (≤ 10 reads) only
  /// when the list is full and older than [refreshEvery] (to drop old
  /// offers), or after an error. Another shop/user → everything is cleared first.
  void sync({
    required String businessId,
    required String uid,
    required Set<String> openRequestIds,
    required DateTime serverNow,
  }) {
    // Signed out → clear. Nothing open (the caller then passes no shop) →
    // only pause: names and offers stay for this user.
    if (uid.isEmpty) {
      stop();
      return;
    }
    if (openRequestIds.isEmpty) {
      pause();
      return;
    }
    if (businessId.isEmpty) {
      stop();
      return;
    }
    final key = '$businessId|$uid';
    if (_scopeKey != null && _scopeKey != key) stop(); // other shop/user
    _scopeKey = key;
    final ids = openRequestIds.toList()..sort();
    final idsKey = ids.join(',');
    if (idsKey != _idsKey) _errors = 0;
    _idsKey = idsKey;
    final failedAt = _failedAt;
    if (key == _key && failedAt != null) {
      if (_errors >= _maxErrors) return; // stays off until the requests change
      if (DateTime.now().difference(failedAt).abs() < _retryAfterError) return;
    } else if (key == _key && _sub != null) {
      final startedAt = _startedAt;
      if (!_mayOverflow ||
          (startedAt != null && serverNow.difference(startedAt).abs() < refreshEvery)) {
        return;
      }
    }
    _listen(businessId, uid, serverNow, key);
  }

  // Shop + user whose data (offers, names) this service holds.
  String? _scopeKey;

  /// 2026-11-02 (phone test): back from the calculator / another app. The SDK
  /// reconnects by itself but says nothing when the server answers, and a
  /// payment published meanwhile could arrive late. One re-subscribe of the
  /// SAME query (the list on screen stays — no flash; the SDK resumes it, so
  /// unchanged offers cost no read) makes the server answer at once.
  ///
  /// Call BEFORE the screen decides which requests are still open: the list
  /// from before the background is not trusted for "no payment came" until
  /// the server answered (review 2026-11-02: otherwise a request could end
  /// and stop the listener before a payment published meanwhile arrives).
  /// A listener paused while away is only marked; the next sync() restarts it.
  void refreshAfterResume({required DateTime serverNow}) {
    if (!_hasSnapshot || _scopeKey == null) return; // nothing loaded: already waiting
    if (_sinceResumeRefresh.isRunning && _sinceResumeRefresh.elapsed < resumeRefreshEvery) {
      return; // refreshed moments ago: that list is recent
    }
    _sinceResumeRefresh
      ..reset()
      ..start();
    final key = _key;
    if (_sub == null || key == null) {
      // Paused while away: the next sync() starts a new listener.
      _awaitServer();
      return;
    }
    if (key != _scopeKey) return;
    // Just (re)started: already asking the server.
    if (_sinceListen.elapsed < const Duration(seconds: 2)) return;
    final cut = key.indexOf('|');
    if (cut <= 0) return;
    _listen(key.substring(0, cut), key.substring(cut + 1), serverNow, key, resume: true);
  }

  /// No open request, or long in the background: the listener stops (no
  /// reads, no socket) but offers and names stay for the same shop + user —
  /// a result screen or the next request never flashes "ደንበኛ" / empty.
  void pause() {
    _sub?.cancel();
    _sub = null;
    _key = null;
    _startedAt = null;
    _failedAt = null;
  }

  void _listen(
    String businessId,
    String uid,
    DateTime serverNow,
    String key, {
    bool resume = false,
  }) {
    _sub?.cancel();
    _sub = null;
    _key = key;
    _failedAt = null;
    // A resume refresh keeps the list it shows, the same query (cutoff) and
    // the window-refresh timer ([refreshEvery] still drops old offers).
    final cutoff = resume ? _cutoff : null;
    if (!resume || cutoff == null) {
      _startedAt = serverNow;
      _hasSnapshot = false;
      _cutoff = Timestamp.fromDate(serverNow.subtract(window));
    }
    _awaitServer();
    _sinceListen
      ..reset()
      ..start();
    try {
      final query = _business(businessId)
          .collection('offers')
          .where('candidateEmployeeIds', arrayContains: uid)
          .where('createdAt', isGreaterThanOrEqualTo: _cutoff)
          .orderBy('createdAt', descending: true)
          .limit(listLimit);
      // Metadata changes too: the only way to hear "the server answered" when
      // no offer changed (no extra reads).
      _sub = query.snapshots(includeMetadataChanges: true).listen(
        (snap) {
          final fromServer = !snap.metadata.isFromCache;
          if (fromServer && _hasSnapshot) _logArrivals(snap);
          _confirmedClaims = {
            if (fromServer)
              for (final doc in snap.docs)
                if (!doc.metadata.isFromCache && !doc.metadata.hasPendingWrites &&
                    doc.data()['status'] == 'claimed')
                  doc.id: _serverTime(doc.data()['claimedAt']),
          };
          _offers = snap.docs
              .map((d) => Offer.fromMap(d.id, d.data()))
              .whereType<Offer>()
              .toList(growable: false);
          _mayOverflow = snap.docs.length >= listLimit;
          final last = snap.docs.isEmpty ? null : snap.docs.last.data()['createdAt'];
          _oldestListed = last is Timestamp ? last.toDate() : null;
          _errors = 0;
          _hasSnapshot = true;
          if (fromServer && _awaitingServer) {
            _awaitingServer = false;
            debugPrint('[OfferService] server answered after_ms=${_sinceAwait.elapsedMilliseconds}');
          }
          _notify();
        },
        onError: (Object e) {
          debugPrint('[OfferService] listener failed: ${e.runtimeType}');
          _failListener();
        },
      );
    } catch (e) {
      debugPrint('[OfferService] listen failed: ${e.runtimeType}');
      _failListener();
    }
  }

  void _failListener() {
    _sub?.cancel();
    _sub = null;
    _failedAt = DateTime.now();
    _errors++;
    _clear();
  }

  /// Phone-test aid (2026-11-02): how long after the owner phone published a
  /// payment it reached this phone. Seconds only — never an id, code, name or
  /// amount. Phone clocks differ, so it is approximate.
  void _logArrivals(QuerySnapshot<Map<String, dynamic>> snap) {
    try {
      final now = DateTime.now();
      for (final c in snap.docChanges) {
        if (c.type != DocumentChangeType.added) continue;
        final created = c.doc.data()?['createdAt'];
        if (created is! Timestamp) continue;
        debugPrint(
          '[OfferService] offer_arrival delay_s=${now.difference(created.toDate()).inSeconds}',
        );
      }
    } catch (e) {
      debugPrint('[OfferService] arrival log failed: ${e.runtimeType}');
    }
  }

  void _notify() {
    onChanged?.call();
    notifyListeners();
  }

  void _clear() {
    final hadData = _offers.isNotEmpty || _mayOverflow;
    _offers = const [];
    _confirmedClaims = const {};
    _mayOverflow = false;
    _oldestListed = null;
    if (hadData) _notify();
  }

  /// Logout, background, no open request: no listener (Spark quota).
  /// Sign-out, account / shop change, screen gone: everything is cleared.
  void stop() {
    _sub?.cancel();
    _sub = null;
    _hints.clear();
    _receipts.clear();
    _hintReads.clear();
    _attemptsCache.clear();
    _counterKnownDay = null;
    _hasSnapshot = false;
    _awaitingServer = false;
    _cutoff = null;
    _sinceResumeRefresh
      ..stop()
      ..reset();
    _scopeKey = null;
    _idsKey = null;
    _key = null;
    _startedAt = null;
    _failedAt = null;
    _errors = 0;
    _clear();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _sub = null;
    onChanged = null;
    super.dispose();
  }

  /// Name already read for [offerId] (null = none / not allowed / not yet).
  String? hintFor(String offerId) => _hints[offerId];

  /// Reads the first names the rules allow for [offers] (showNames) in the
  /// background; listeners are told when one arrives. A refused or failed
  /// read is simply tried again on the next change ("ደንበኛ" meanwhile).
  void loadHints({required String businessId, required Iterable<Offer> offers}) {
    for (final o in offers) {
      if (!o.showNames || _hints.containsKey(o.id) || _hintReads.contains(o.id)) continue;
      _hintReads.add(o.id);
      unawaited(
        _readHint(businessId, o.id).then((name) {
          _hintReads.remove(o.id);
          if (name == null) return;
          _putHint(o.id, name);
          if (!_disposed) notifyListeners();
        }),
      );
    }
  }

  /// The payer's first name of an offer this employee claimed (his
  /// confirmed-payments list). Null when unknown or not allowed.
  Future<String?> readHint({
    required String businessId,
    required String offerId,
  }) async {
    final cached = _hints[offerId];
    if (cached != null) return cached;
    final name = await _readHint(businessId, offerId);
    if (name != null) _putHint(offerId, name);
    return name;
  }

  /// Owner 2026-11-01/11-03 (O85): the receipt of a payment THIS employee
  /// claimed (rules: only him, only after the claim) — reference, full payer
  /// name, masked account. One read per payment; kept in memory (never
  /// logged) so the pop-up shows it too. Null when not written yet / not
  /// allowed / offline.
  Future<OfferReceipt?> readReceipt({
    required String businessId,
    required String offerId,
  }) async {
    final cached = _receipts[offerId];
    if (cached != null) return cached;
    if (_auth.currentUser == null || businessId.isEmpty || offerId.isEmpty) {
      return null;
    }
    try {
      final snap = await _business(businessId)
          .collection('offerReceipts')
          .doc(offerId)
          .get()
          .timeout(_timeout);
      final receipt = OfferReceipt.fromMap(snap.data());
      if (receipt != null) {
        _receipts[offerId] = receipt;
        while (_receipts.length > _hintsMax) {
          _receipts.remove(_receipts.keys.first);
        }
        if (!_disposed) notifyListeners(); // the screen may be gone after the read
      }
      return receipt;
    } catch (e) {
      debugPrint('[OfferService] receipt read failed: ${e.runtimeType}');
      return null;
    }
  }

  /// A receipt already read in this session (null = not read / none).
  OfferReceipt? receiptFor(String offerId) => _receipts[offerId];
  final Map<String, OfferReceipt> _receipts = {};

  void _putHint(String offerId, String name) {
    _hints[offerId] = name;
    while (_hints.length > _hintsMax) {
      _hints.remove(_hints.keys.first);
    }
  }

  Future<String?> _readHint(String businessId, String offerId) async {
    if (_auth.currentUser == null || businessId.isEmpty || offerId.isEmpty) {
      return null;
    }
    try {
      final snap = await _business(businessId)
          .collection('offerHints')
          .doc(offerId)
          .get()
          .timeout(_timeout);
      final name = snap.data()?['firstName'];
      return name is String && name.trim().isNotEmpty ? name.trim() : null;
    } catch (e) {
      debugPrint('[OfferService] hint read failed: ${e.runtimeType}');
      return null;
    }
  }

  /// One server read of the caller's own request: its saved entries
  /// (attempt1, attempt2; null = unused) and whether it is still pending.
  /// Null when it cannot be read (offline). The entries stay in memory only:
  /// a number typed again is then reused instead of spending another try.
  Future<({int entries, bool pending, List<String?> attempts})?> readEntries({
    required String businessId,
    required String requestId,
  }) async {
    if (_auth.currentUser == null || businessId.isEmpty || requestId.isEmpty) {
      return null;
    }
    try {
      final snap = await _business(businessId)
          .collection('paymentRequests')
          .doc(requestId)
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      final data = snap.data();
      if (data == null) {
        _attemptsCache.remove(requestId);
        return (
          entries: 0,
          pending: false,
          attempts: List<String?>.filled(maxEntriesPerRequest, null),
        );
      }
      final n = nextAttemptNumber(data);
      final attempts = savedAttempts(data);
      final pending = data['status'] == 'pending';
      if (pending) {
        _attemptsCache[requestId] = attempts;
      } else {
        _attemptsCache.remove(requestId);
      }
      return (
        entries: n == null ? maxEntriesPerRequest : n - 1,
        pending: pending,
        attempts: attempts,
      );
    } catch (e) {
      debugPrint('[OfferService] request read failed: ${e.runtimeType}');
      return null;
    }
  }

  /// One server read of the caller's own entry counter: locked today?
  /// Null when it cannot be read (offline) — the entry itself is then refused
  /// by the rules if locked.
  Future<bool?> readLockedToday({
    required String businessId,
    required DateTime serverNow,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || businessId.isEmpty) return null;
    try {
      final snap = await _business(businessId)
          .collection('entryCounters')
          .doc(uid)
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      final locked = EntryCounter.fromMap(snap.data()).isLockedOn(utcDay(serverNow));
      // The server is the authority: an unlocked read clears a stale cache
      // (e.g. a saved right entry refunded the wrong count — review 2026-10-29).
      _lockedDay = locked ? utcDay(serverNow) : null;
      _counterKnownDay = utcDay(serverNow);
      return locked;
    } catch (e) {
      debugPrint('[OfferService] counter read failed: ${e.runtimeType}');
      return null;
    }
  }

  // ── step 1: entry ─────────────────────────────────────────────────────

  /// Writes the normalized [entry] as the next attempt on the caller's own
  /// request together with the wrong-entry counter (+1), as the rules demand.
  /// An entry the request already holds is never written again (owner
  /// 2026-10-31): [OfferEntryOutcome.alreadySaved] with its number, no try.
  Future<OfferEntryResult> enterCode({
    required String businessId,
    required String requestId,
    required String entry,
    required DateTime serverNow,
    Offer? forOffer,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || businessId.isEmpty || requestId.isEmpty) {
      return const OfferEntryResult(OfferEntryOutcome.failed);
    }
    if (_paused.value) return const OfferEntryResult(OfferEntryOutcome.paused);
    final requestRef = _business(businessId)
        .collection('paymentRequests')
        .doc(requestId);
    final counterRef = _business(businessId)
        .collection('entryCounters')
        .doc(uid);
    try {
      final result = await _firestore.runTransaction<OfferEntryResult>(
        (tx) async {
          final request = (await tx.get(requestRef)).data();
          final counterSnap = await tx.get(counterRef);
          if (request == null ||
              request['status'] != 'pending' ||
              request['employeeId'] != uid) {
            return const OfferEntryResult(OfferEntryOutcome.closed);
          }
          final saved = savedEntryNumber(savedAttempts(request), entry);
          // Past the request time AND the offer's 10-minute verify window the
          // rules refuse a NEW entry: say so, never "no internet", never a
          // counted try (a saved one is still usable).
          if (saved == null &&
              !requestLiveAt(request, serverNow) &&
              !offerVerifiableAt(forOffer, serverNow)) {
            return const OfferEntryResult(OfferEntryOutcome.expired);
          }
          if (saved != null) {
            return OfferEntryResult(
              OfferEntryOutcome.alreadySaved,
              entryNumber: saved,
            );
          }
          final n = nextAttemptNumber(request);
          if (n == null) {
            return const OfferEntryResult(OfferEntryOutcome.noAttemptsLeft);
          }
          final before = EntryCounter.fromMap(counterSnap.data());
          final after = before.afterEntry(
            day: utcDay(serverNow),
            requestId: requestId,
            n: n,
            reference: entry.length == OfferCodeKind.reference.length,
          );
          if (after == null) {
            markEntryLocked(serverNow);
            return const OfferEntryResult(OfferEntryOutcome.locked);
          }
          tx.update(requestRef, <String, dynamic>{
            'attempt$n': entry,
            'attempt${n}At': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            // §7n: names the open offer whose verify window allows a late entry.
            if (forOffer != null) 'entryOfferId': forOffer.id,
          });
          tx.set(counterRef, after.toMap());
          return OfferEntryResult(
            OfferEntryOutcome.saved,
            entriesLeftOnRequest: maxEntriesPerRequest - n,
            counter: after,
            entryNumber: n,
          );
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
      _rememberEntry(requestId, entry, result, serverNow);
      return result;
    } on FirebaseException catch (e) {
      // The rules refuse the whole batch while paused: nothing was written, so
      // the saved entries and counters the phone knows are still right.
      if (e.code == 'permission-denied' && await _deniedByPause()) {
        debugPrint('[OfferService] entry refused: paused');
        return const OfferEntryResult(OfferEntryOutcome.paused);
      }
      _attemptsCache.remove(requestId);
      debugPrint('[OfferService] entry failed: ${e.code}');
      // Denied is not a network problem (lock, removed employee, clock edge).
      return OfferEntryResult(
        e.code == 'permission-denied'
            ? OfferEntryOutcome.refused
            : OfferEntryOutcome.failed,
      );
    } catch (e) {
      _attemptsCache.remove(requestId);
      debugPrint('[OfferService] entry failed: ${e.runtimeType}');
      return const OfferEntryResult(OfferEntryOutcome.failed);
    }
  }

  /// Keeps the session copy in step with a known entry outcome.
  void _rememberEntry(String requestId, String entry, OfferEntryResult r, DateTime serverNow) {
    switch (r.outcome) {
      case OfferEntryOutcome.saved:
        final n = r.entryNumber;
        final cached = _attemptsCache[requestId];
        if (n != null && cached != null && n >= 1 && n <= cached.length) {
          final next = List<String?>.of(cached)..[n - 1] = entry;
          _attemptsCache[requestId] = next;
        } else {
          _attemptsCache.remove(requestId);
        }
        _counterKnownDay = utcDay(serverNow);
      case OfferEntryOutcome.locked:
        _counterKnownDay = utcDay(serverNow);
      case OfferEntryOutcome.alreadySaved:
      case OfferEntryOutcome.paused:
        break;
      case OfferEntryOutcome.closed:
      case OfferEntryOutcome.noAttemptsLeft:
      case OfferEntryOutcome.expired:
      case OfferEntryOutcome.refused:
      case OfferEntryOutcome.failed:
        _attemptsCache.remove(requestId);
    }
  }

  // ── step 2: claims ────────────────────────────────────────────────────

  /// Owner 2026-10-31: claims with saved entry [entryNumber] only — the
  /// number the employee typed now, never another one he typed earlier — on
  /// [targets] in order (the chosen payment first). The rules decide whether
  /// it is the code; first success wins. A refusal (wrong number for that
  /// payment) is told apart from a network failure and from a payment that
  /// is no longer open, so only real refusals are remembered.
  Future<OfferClaimResult> claimWithEntry({
    required String businessId,
    required String requestId,
    required int entryNumber,
    required List<Offer> targets,
    required DateTime serverNow,
  }) async {
    if (_paused.value) return const OfferClaimResult(OfferClaimOutcome.paused);
    // Watch the pause from before the first target to the final decision: a
    // pause that starts and ends while targets are tried still explains a
    // denial. A notifier listener only — no Firestore read or listener.
    var sawPause = false;
    void onPause() {
      if (_paused.value) sawPause = true;
    }

    _paused.addListener(onPause);
    try {
      return await _claimWithEntryObserved(
        businessId: businessId,
        requestId: requestId,
        entryNumber: entryNumber,
        targets: targets,
        serverNow: serverNow,
        sawPause: () => sawPause,
      );
    } finally {
      _paused.removeListener(onPause);
    }
  }

  Future<OfferClaimResult> _claimWithEntryObserved({
    required String businessId,
    required String requestId,
    required int entryNumber,
    required List<Offer> targets,
    required DateTime serverNow,
    required bool Function() sawPause,
  }) async {
    final refused = <String>{};
    var requestClosed = false;
    var expired = false;
    // A denial may be the owner's pause that has not reached this phone yet.
    // One bounded wait, spent AFTER the last denial of the call and before
    // any refusal is reported, so a later target's denial is covered too.
    Future<bool> deniedByPause() async =>
        refused.isNotEmpty && (sawPause() || await _deniedByPause());
    for (final offer in targets.take(listLimit)) {
      final result = await _claimLastFour(
        businessId: businessId,
        requestId: requestId,
        offerId: offer.id,
        serverNow: serverNow,
        n: entryNumber,
        waitForPause: false,
      );
      switch (result) {
        case _ClaimTry.paused:
          // Not a wrong number: no refusal is remembered, the entry stays.
          return const OfferClaimResult(OfferClaimOutcome.paused);
        case _ClaimTry.claimed:
          // The claim refunded the matching entry: a cached lock may be stale.
          _lockedDay = null;
          _attemptsCache.remove(requestId);
          return OfferClaimResult(
            OfferClaimOutcome.claimed,
            offerId: offer.id,
            refused: refused,
          );
        case _ClaimTry.refused:
          refused.add(offer.id);
        case _ClaimTry.gone:
          break;
        case _ClaimTry.requestClosed:
          requestClosed = true;
        case _ClaimTry.expired:
          expired = true;
        case _ClaimTry.failed:
          // Offline: stop here; [🔁 ድጋሚ] retries the same number.
          if (await deniedByPause()) {
            return const OfferClaimResult(OfferClaimOutcome.paused);
          }
          return OfferClaimResult(OfferClaimOutcome.failed, refused: refused);
      }
      if (requestClosed || expired) break;
    }
    // A closed or expired request is a final server answer: it is reported as
    // such, never kept for a retry as "paused".
    if (!requestClosed && !expired && await deniedByPause()) {
      return const OfferClaimResult(OfferClaimOutcome.paused);
    }
    final OfferClaimOutcome outcome;
    if (requestClosed) {
      outcome = OfferClaimOutcome.requestClosed;
    } else if (expired) {
      outcome = OfferClaimOutcome.expired;
    } else if (refused.isNotEmpty) {
      outcome = OfferClaimOutcome.notMatched;
    } else {
      // Every payment changed meanwhile (taken, reviewed): not a wrong number.
      outcome = OfferClaimOutcome.changed;
    }
    return OfferClaimResult(outcome, refused: refused);
  }

  Future<_ClaimTry> _claimLastFour({
    required String businessId,
    required String requestId,
    required String offerId,
    required DateTime serverNow,
    required int n,
    bool waitForPause = true,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return _ClaimTry.failed;
    final business = _business(businessId);
    final offerRef = business.collection('offers').doc(offerId);
    final requestRef = business.collection('paymentRequests').doc(requestId);
    final counterRef = business.collection('entryCounters').doc(uid);
    try {
      return await _firestore.runTransaction<_ClaimTry>(
        (tx) async {
          final offer = Offer.fromMap(offerId, (await tx.get(offerRef)).data());
          final request = (await tx.get(requestRef)).data();
          final counterSnap = await tx.get(counterRef);
          final at = request?['attempt${n}At'];
          if (request == null || request['status'] != 'pending') {
            return _ClaimTry.requestClosed;
          }
          if (request['attempt$n'] is! String || at is! Timestamp) return _ClaimTry.gone;
          if (!requestLiveAt(request, serverNow) && !offerVerifiableAt(offer, serverNow)) {
            return _ClaimTry.expired;
          }
          if (offer == null ||
              !offer.isOpen ||
              offer.mode != OfferMode.lastFour ||
              !offer.namesRequest(requestId) ||
              !counterSnap.exists) {
            return _ClaimTry.gone;
          }
          final before = EntryCounter.fromMap(counterSnap.data());
          final refund = before.afterRefund(
            today: utcDay(serverNow),
            entryDay: utcDay(at.toDate()),
            requestId: requestId,
            n: n,
          );
          // claimedEntry: the rules accept only this entry (owner 2026-10-31).
          tx.update(offerRef, {..._claimFields(uid, requestId), 'claimedEntry': n});
          tx.update(requestRef, _confirmFields(offerId));
          tx.update(counterRef, <String, dynamic>{
            'dayWrong': refund.dayWrong,
            'streak': refund.streak,
            'settledOfferId': offerId,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return _ClaimTry.claimed;
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
    } on FirebaseException catch (e) {
      // Denied = this number is not this payment's code (or the claim is
      // not allowed any more). Anything else: unknown → retry later.
      // Near the UTC day change (03:00) the refund day may differ from the
      // rules' day: a denial there is not proof of a wrong number.
      if (e.code == 'permission-denied') {
        // The owner's pause is a denial whatever the number was.
        if (waitForPause ? await _deniedByPause() : _paused.value) {
          debugPrint('[OfferService] claim refused: paused');
          return _ClaimTry.paused;
        }
        return nearUtcDayChange(serverNow) ? _ClaimTry.failed : _ClaimTry.refused;
      }
      debugPrint('[OfferService] claim failed: ${e.code}');
      return _ClaimTry.failed;
    } catch (e) {
      debugPrint('[OfferService] claim failed: ${e.runtimeType}');
      return _ClaimTry.failed;
    }
  }

  /// attempt1..attempt3 of a request (null = unused). Memory only.
  static List<String?> savedAttempts(Map<String, dynamic> request) => [
    for (var n = 1; n <= maxEntriesPerRequest; n++)
      request['attempt$n'] is String ? request['attempt$n'] as String : null,
  ];

  /// Which saved entry equals [entry] (both normalized): the latest one
  /// (its refund also resets the in-a-row count). Null = not saved yet.
  static int? savedEntryNumber(List<String?> attempts, String entry) {
    for (var i = attempts.length - 1; i >= 0; i--) {
      if (attempts[i] == entry) return i + 1;
    }
    return null;
  }

  /// §7n: the offer is open and inside its 10-minute verify window.
  static bool offerVerifiableAt(Offer? o, DateTime serverNow) {
    final end = o?.verifyEndsAt;
    return o != null && o.isOpen && end != null && !serverNow.isAfter(end);
  }

  /// Still inside the window in which the rules accept an entry or a claim
  /// (expiry + grace, server time). Unknown createdAt → treated as live.
  static bool requestLiveAt(Map<String, dynamic> request, DateTime serverNow) {
    final created = request['createdAt'];
    if (created is! Timestamp) return true;
    final ext = request['extensions'];
    final until = PaymentRequest.expiryFor(
      created.toDate(),
      ext is int ? ext : 0,
    ).add(PaymentRequest.expiryGrace);
    return !serverNow.isAfter(until);
  }

  /// Owner 2026-10-31: the chosen payment first, then the other open
  /// LAST_FOUR payments of the same code kind for this request (newest
  /// first), minus those that already refused this number.
  static List<Offer> claimTargets(
    List<Offer> open,
    String? selectedId,
    OfferCodeKind kind, {
    Set<String> refused = const {},
  }) {
    final usable = open
        .where(
          (o) =>
              o.isOpen &&
              o.mode == OfferMode.lastFour &&
              o.codeKind == kind &&
              !refused.contains(o.id),
        )
        .toList();
    final chosen = usable.where((o) => o.id == selectedId).toList();
    return [...chosen, ...usable.where((o) => o.id != selectedId)];
  }

  /// ONE_TAP [✅ አረጋግጥ]: no code, no counter (rules: single candidate only).
  Future<OfferClaimOutcome> confirmOneTap({
    required String businessId,
    required String requestId,
    required String offerId,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || businessId.isEmpty) return OfferClaimOutcome.failed;
    if (_paused.value) return OfferClaimOutcome.paused;
    final business = _business(businessId);
    final offerRef = business.collection('offers').doc(offerId);
    final requestRef = business.collection('paymentRequests').doc(requestId);
    try {
      return await _firestore.runTransaction<OfferClaimOutcome>(
        (tx) async {
          final offer = Offer.fromMap(offerId, (await tx.get(offerRef)).data());
          final request = (await tx.get(requestRef)).data();
          if (offer == null ||
              !offer.isOpen ||
              offer.mode != OfferMode.oneTap ||
              offer.candidateRequestIds.length != 1 ||
              !offer.namesRequest(requestId) ||
              request?['status'] != 'pending') {
            return OfferClaimOutcome.notMatched;
          }
          tx.update(offerRef, _claimFields(uid, requestId));
          tx.update(requestRef, _confirmFields(offerId));
          return OfferClaimOutcome.claimed;
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' && await _deniedByPause()) {
        debugPrint('[OfferService] one-tap confirm refused: paused');
        return OfferClaimOutcome.paused;
      }
      debugPrint('[OfferService] one-tap confirm failed: ${e.code}');
      return OfferClaimOutcome.failed;
    } catch (e) {
      debugPrint('[OfferService] one-tap confirm failed: ${e.runtimeType}');
      return OfferClaimOutcome.failed;
    }
  }

  /// ONE_TAP [❌ የእኔ አይደለም]: the offer goes to the owner; the request is
  /// not touched and keeps waiting for the employee's own payment.
  Future<bool> rejectOneTap({
    required String businessId,
    required String requestId,
    required String offerId,
  }) async {
    if (_auth.currentUser == null || businessId.isEmpty) return false;
    final offerRef = _business(businessId).collection('offers').doc(offerId);
    try {
      return await _firestore.runTransaction<bool>(
        (tx) async {
          final offer = Offer.fromMap(offerId, (await tx.get(offerRef)).data());
          if (offer == null ||
              !offer.isOpen ||
              offer.mode != OfferMode.oneTap ||
              !offer.namesRequest(requestId)) {
            return false;
          }
          tx.update(offerRef, <String, dynamic>{
            'status': 'owner_review',
            'reviewReason': 'not_mine',
            'payerName': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return true;
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
    } catch (e) {
      debugPrint('[OfferService] one-tap reject failed: ${e.runtimeType}');
      return false;
    }
  }

  static Map<String, dynamic> _claimFields(String uid, String requestId) =>
      <String, dynamic>{
        'status': 'claimed',
        'claimedRequestId': requestId,
        'claimedBy': uid,
        'claimedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  static Map<String, dynamic> _confirmFields(String offerId) =>
      <String, dynamic>{
        'status': 'confirmed',
        'matchedOfferId': offerId,
        'matchedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  /// UTC day number, as `utcDay()` in firestore.rules (03:00 Ethiopian time).
  static int utcDay(DateTime t) => t.millisecondsSinceEpoch ~/ _dayMs;

  static const int _dayEdgeMs = 2 * 60 * 1000;

  /// Within 2 minutes of the UTC day change (phone clock may differ a bit).
  static bool nearUtcDayChange(DateTime t) {
    final rem = t.millisecondsSinceEpoch % _dayMs;
    return rem < _dayEdgeMs || rem > _dayMs - _dayEdgeMs;
  }

  /// 1..3 for the next entry on this request, null when all are used.
  static int? nextAttemptNumber(Map<String, dynamic> request) {
    for (var n = 1; n <= maxEntriesPerRequest; n++) {
      if (request['attempt$n'] is! String) return n;
    }
    return null;
  }
}

/// `entryCounters/{uid}` — mirrors the rules so the phone writes exactly the
/// values they accept; the rules re-check everything.
@immutable
class EntryCounter {
  const EntryCounter({
    required this.day,
    required this.dayWrong,
    required this.streak,
    required this.lastRequestId,
    required this.lastN,
    this.settledOfferId,
  });

  /// No document yet: the rules' create rule uses these first values.
  static const EntryCounter empty = EntryCounter(
    day: -1,
    dayWrong: 0,
    streak: 0,
    lastRequestId: '',
    lastN: 0,
  );

  final int day;
  final int dayWrong;
  final int streak;
  final String lastRequestId;
  final int lastN;
  final String? settledOfferId;

  static EntryCounter fromMap(Map<String, dynamic>? data) {
    if (data == null) return empty;
    int asInt(Object? v, int fallback) => v is int ? v : fallback;
    final last = data['lastRequestId'];
    final settled = data['settledOfferId'];
    return EntryCounter(
      day: asInt(data['day'], -1),
      dayWrong: asInt(data['dayWrong'], 0),
      streak: asInt(data['streak'], 0),
      lastRequestId: last is String ? last : '',
      lastN: asInt(data['lastN'], 0),
      settledOfferId: settled is String ? settled : null,
    );
  }

  /// Locked for 4-digit entries ([reference]: for 2-character ones, which
  /// lock earlier — 5 / 3 — because they are much easier to guess).
  bool isLockedOn(int today, {bool reference = false}) =>
      day == today &&
      (dayWrong >=
              (reference
                  ? OfferService.maxWrongPerDayReference
                  : OfferService.maxWrongPerDay) ||
          streak >=
              (reference
                  ? OfferService.maxWrongInARowReference
                  : OfferService.maxWrongInARow));

  /// Counter after one more entry, or null when locked until the next day.
  EntryCounter? afterEntry({
    required int day,
    required String requestId,
    required int n,
    bool reference = false,
  }) {
    if (isLockedOn(day, reference: reference)) return null;
    final sameDay = this.day == day;
    return EntryCounter(
      day: day,
      dayWrong: sameDay ? dayWrong + 1 : 1,
      streak: sameDay ? streak + 1 : 1,
      lastRequestId: requestId,
      lastN: n,
      settledOfferId: settledOfferId,
    );
  }

  /// R8: exactly one refund — `dayWrong − 1` only for an entry made today,
  /// `streak = 0` only when that entry is the latest one.
  ({int dayWrong, int streak}) afterRefund({
    required int today,
    required int entryDay,
    required String requestId,
    required int n,
  }) => (
    dayWrong: (entryDay == today && day == today) ? dayWrong - 1 : dayWrong,
    streak: (lastRequestId == requestId && lastN == n) ? 0 : streak,
  );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'day': day,
    'dayWrong': dayWrong,
    'streak': streak,
    'lastRequestId': lastRequestId,
    'lastN': lastN,
    if (settledOfferId != null) 'settledOfferId': settledOfferId,
    'updatedAt': FieldValue.serverTimestamp(),
  };
}

enum OfferEntryOutcome {
  saved,

  /// The request already holds this number: reused, no new try (2026-10-31).
  alreadySaved,
  locked,
  noAttemptsLeft,
  closed,

  /// Past expiry + grace: the rules take no new entry (2026-11-01).
  expired,

  /// The rules said no (not a network problem): lock, removed employee…
  refused,

  /// Unknown — offline / timeout: the entry may or may not have landed.
  failed,

  /// The owner paused this employee: the rules refuse the whole write, so no
  /// try was spent. The same entry is retried after the owner resumes.
  paused,
}

class OfferEntryResult {
  const OfferEntryResult(
    this.outcome, {
    this.entriesLeftOnRequest = 0,
    this.counter,
    this.entryNumber,
  });

  final OfferEntryOutcome outcome;
  final int entriesLeftOnRequest;
  final EntryCounter? counter;

  /// attempt1 / attempt2 holding the number (saved or alreadySaved).
  final int? entryNumber;
}

enum OfferClaimOutcome {
  claimed,

  /// The rules refused this number on at least one open payment.
  notMatched,

  /// Network / timeout: unknown — retry the same number.
  failed,

  /// This request is no longer pending (confirmed, cancelled) — 2026-11-01.
  requestClosed,

  /// Past expiry + grace: nothing can be confirmed for it any more.
  expired,

  /// The payments were taken / reviewed meanwhile: not a wrong number.
  changed,

  /// The owner paused this employee: refused whatever the number was — not a
  /// wrong number, nothing remembered. The same number is retried after resume.
  paused,
}

class OfferClaimResult {
  const OfferClaimResult(this.outcome, {this.offerId, this.refused = const {}});

  final OfferClaimOutcome outcome;

  /// The payment that was confirmed (only when claimed).
  final String? offerId;

  /// Payments whose rules refused this number (wrong for them).
  final Set<String> refused;
}

enum _ClaimTry { claimed, refused, paused, gone, requestClosed, expired, failed }

/// Owner 2026-11-01/11-03 (O85): what the claimer may see after his claim.
class OfferReceipt {
  const OfferReceipt({required this.refTail, this.reference, this.payerName, this.payerAccount});

  /// Last 4 reference characters (every owner app writes it).
  final String refTail;

  /// Full reference / full payer name / masked account (newer owner app).
  final String? reference;
  final String? payerName;
  final String? payerAccount;

  /// Shape as the rules allow it; anything else is dropped, never shown.
  static OfferReceipt? fromMap(Map<String, dynamic>? data) {
    final tail = data?['refTail'];
    if (tail is! String || !RegExp(r'^[A-Z0-9]{4}$').hasMatch(tail)) return null;
    String? pick(String key, RegExp shape) {
      final v = data?[key];
      return v is String && shape.hasMatch(v) ? v : null;
    }

    final name = data?['payerName'];
    return OfferReceipt(
      refTail: tail,
      reference: pick('reference', RegExp(r'^[A-Za-z0-9]{4,40}$')),
      payerName: name is String && name.trim().isNotEmpty && name.length <= 60 ? name.trim() : null,
      payerAccount: pick('payerAccount', RegExp(r'^[0-9]{0,4}\*{4}[0-9]{4}$')),
    );
  }
}
