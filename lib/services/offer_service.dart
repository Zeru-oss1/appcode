import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/offer.dart';

/// Task 6 part B2-2 — the employee side of offers (STEP4-TASK6.md §3r, R7/R8/R10).
///
/// - One listener, only while the employee has an open request: offers naming
///   him, created in the last [window], newest first, at most [listLimit].
///   Re-subscribed with a fresh cutoff every [refreshEvery] and whenever the
///   set of open requests changes. `onError` clears the offers (fail closed:
///   no card) and retries after [_retryAfterError], at most [_maxErrors] times
///   for the same open requests.
/// - A [ChangeNotifier]: an open offer dialog follows live changes (Q3
///   downgrade, owner review, claimed) instead of a stale snapshot.
/// - Entry (step 1) and claim (step 2) are transactions: offline they fail
///   instead of being queued. firestore.rules is the authority for every
///   limit; the phone only mirrors it to choose the values the rules accept.
/// - Logs carry error types only — never a code, name, amount or id.
class OfferService extends ChangeNotifier {
  OfferService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static const int listLimit = 10; // = firestore.rules list bound
  static const Duration window = Duration(minutes: 20);
  static const Duration refreshEvery = Duration(minutes: 5);
  static const Duration _retryAfterError = Duration(minutes: 1);
  static const int _maxErrors = 3;
  static const Duration _timeout = Duration(seconds: 8);

  // Owner rules (§3q): same for free and premium — security, not quota.
  static const int maxEntriesPerRequest = 2;
  static const int maxWrongPerDay = 5;
  static const int maxWrongInARow = 3;
  static const int _dayMs = 86400000;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String? _key;
  DateTime? _startedAt;
  // Wall clock of the last listener error (not the server frame).
  DateTime? _failedAt;
  int _errors = 0;
  List<Offer> _offers = const [];
  bool _mayOverflow = false;
  // Owner 2026-10-29: UTC day on which this employee's 4-digit entries are
  // locked (5 wrong / 3 in a row). Memory only; the rules stay the authority.
  int? _lockedDay;

  bool isEntryLockedOn(DateTime serverNow) => _lockedDay == utcDay(serverNow);
  void markEntryLocked(DateTime serverNow) => _lockedDay = utcDay(serverNow);

  /// Called after every change of [offers] / [mayOverflow].
  VoidCallback? onChanged;

  List<Offer> get offers => _offers;

  /// 10 results: an offer for this employee may be missing → "call owner".
  bool get mayOverflow => _mayOverflow;

  DocumentReference<Map<String, dynamic>> _business(String businessId) =>
      _firestore.collection('businesses').doc(businessId);

  /// Starts, keeps or refreshes the listener; stops it when nothing is open.
  void sync({
    required String businessId,
    required String uid,
    required Set<String> openRequestIds,
    required DateTime serverNow,
  }) {
    if (businessId.isEmpty || uid.isEmpty || openRequestIds.isEmpty) {
      stop();
      return;
    }
    final ids = openRequestIds.toList()..sort();
    final key = '$businessId|$uid|${ids.join(',')}';
    if (key != _key) _errors = 0;
    final failedAt = _failedAt;
    if (key == _key && failedAt != null) {
      if (_errors >= _maxErrors) return; // stays off until the requests change
      if (DateTime.now().difference(failedAt).abs() < _retryAfterError) return;
    } else if (key == _key && _sub != null) {
      final startedAt = _startedAt;
      if (startedAt != null &&
          serverNow.difference(startedAt).abs() < refreshEvery) {
        return;
      }
    }
    _listen(businessId, uid, serverNow, key);
  }

  void _listen(String businessId, String uid, DateTime serverNow, String key) {
    _sub?.cancel();
    _sub = null;
    _key = key;
    _startedAt = serverNow;
    _failedAt = null;
    try {
      final query = _business(businessId)
          .collection('offers')
          .where('candidateEmployeeIds', arrayContains: uid)
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(
              serverNow.subtract(window),
            ),
          )
          .orderBy('createdAt', descending: true)
          .limit(listLimit);
      _sub = query.snapshots().listen(
        (snap) {
          _offers = snap.docs
              .map((d) => Offer.fromMap(d.id, d.data()))
              .whereType<Offer>()
              .toList(growable: false);
          _mayOverflow = snap.docs.length >= listLimit;
          _errors = 0;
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

  void _notify() {
    onChanged?.call();
    notifyListeners();
  }

  void _clear() {
    final hadData = _offers.isNotEmpty || _mayOverflow;
    _offers = const [];
    _mayOverflow = false;
    if (hadData) _notify();
  }

  /// Logout, background, no open request: no listener (Spark quota).
  void stop() {
    _sub?.cancel();
    _sub = null;
    _key = null;
    _startedAt = null;
    _failedAt = null;
    _errors = 0;
    _clear();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    onChanged = null;
    super.dispose();
  }

  /// One server read of the caller's own request: how many entries it holds
  /// and whether it is still pending. Null when it cannot be read (offline).
  /// Lets a reopened dialog retry an entry already saved instead of spending
  /// another one (and checks whether a timed-out entry did land).
  Future<({int entries, bool pending})?> readEntries({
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
      if (data == null) return (entries: 0, pending: false);
      final n = nextAttemptNumber(data);
      return (
        entries: n == null ? maxEntriesPerRequest : n - 1,
        pending: data['status'] == 'pending',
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
      return locked;
    } catch (e) {
      debugPrint('[OfferService] counter read failed: ${e.runtimeType}');
      return null;
    }
  }

  // ── step 1: entry ─────────────────────────────────────────────────────

  /// Writes the normalized [entry] as the next attempt on the caller's own
  /// request together with the wrong-entry counter (+1), as the rules demand.
  Future<OfferEntryResult> enterCode({
    required String businessId,
    required String requestId,
    required String entry,
    required DateTime serverNow,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || businessId.isEmpty || requestId.isEmpty) {
      return const OfferEntryResult(OfferEntryOutcome.failed);
    }
    final requestRef = _business(businessId)
        .collection('paymentRequests')
        .doc(requestId);
    final counterRef = _business(businessId)
        .collection('entryCounters')
        .doc(uid);
    try {
      return await _firestore.runTransaction<OfferEntryResult>(
        (tx) async {
          final request = (await tx.get(requestRef)).data();
          final counterSnap = await tx.get(counterRef);
          if (request == null ||
              request['status'] != 'pending' ||
              request['employeeId'] != uid) {
            return const OfferEntryResult(OfferEntryOutcome.closed);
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
          );
          if (after == null) {
            markEntryLocked(serverNow);
            return const OfferEntryResult(OfferEntryOutcome.locked);
          }
          tx.update(requestRef, <String, dynamic>{
            'attempt$n': entry,
            'attempt${n}At': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          tx.set(counterRef, after.toMap());
          return OfferEntryResult(
            OfferEntryOutcome.saved,
            entriesLeftOnRequest: maxEntriesPerRequest - n,
            counter: after,
          );
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
    } catch (e) {
      debugPrint('[OfferService] entry failed: ${e.runtimeType}');
      return const OfferEntryResult(OfferEntryOutcome.failed);
    }
  }

  // ── step 2: claims ────────────────────────────────────────────────────

  /// Tries the open LAST_FOUR [candidates] (already filtered to this request,
  /// amount, bank and code kind) one by one; the rules decide which code is
  /// right. First success wins.
  Future<OfferClaimOutcome> claimWithCode({
    required String businessId,
    required String requestId,
    required List<Offer> candidates,
    required DateTime serverNow,
    int latestEntry = maxEntriesPerRequest,
    Set<String> latestOnlyFor = const {},
  }) async {
    var outcome = OfferClaimOutcome.notMatched;
    for (final offer in candidates.take(listLimit)) {
      final result = await _claimLastFour(
        businessId: businessId,
        requestId: requestId,
        offerId: offer.id,
        serverNow: serverNow,
        order: claimOrderFor(offer.id, latestEntry, latestOnlyFor),
      );
      if (result == OfferClaimOutcome.claimed) {
        // The claim refunded the matching entry: a cached lock may be stale.
        _lockedDay = null;
        return result;
      }
      if (result == OfferClaimOutcome.failed) outcome = result;
    }
    return outcome;
  }

  Future<OfferClaimOutcome> _claimLastFour({
    required String businessId,
    required String requestId,
    required String offerId,
    required DateTime serverNow,
    required List<int> order,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return OfferClaimOutcome.failed;
    final business = _business(businessId);
    final offerRef = business.collection('offers').doc(offerId);
    final requestRef = business.collection('paymentRequests').doc(requestId);
    final counterRef = business.collection('entryCounters').doc(uid);
    // The rules use the entry that equals the code: attempt2 if it does, else
    // attempt1. The phone cannot know which: [order] tries the entry just
    // written first, the other only if that one is not the code.
    for (final n in order) {
      try {
        final result = await _firestore.runTransaction<OfferClaimOutcome?>(
          (tx) async {
            final offer = Offer.fromMap(offerId, (await tx.get(offerRef)).data());
            final request = (await tx.get(requestRef)).data();
            final counterSnap = await tx.get(counterRef);
            if (offer == null ||
                !offer.isOpen ||
                offer.mode != OfferMode.lastFour ||
                !offer.namesRequest(requestId) ||
                request == null ||
                request['status'] != 'pending' ||
                !counterSnap.exists) {
              return OfferClaimOutcome.notMatched;
            }
            final at = request['attempt${n}At'];
            if (request['attempt$n'] is! String || at is! Timestamp) {
              return null; // this entry does not exist → try the other one
            }
            final before = EntryCounter.fromMap(counterSnap.data());
            final refund = before.afterRefund(
              today: utcDay(serverNow),
              entryDay: utcDay(at.toDate()),
              requestId: requestId,
              n: n,
            );
            tx.update(offerRef, _claimFields(uid, requestId));
            tx.update(requestRef, _confirmFields(offerId));
            tx.update(counterRef, <String, dynamic>{
              'dayWrong': refund.dayWrong,
              'streak': refund.streak,
              'settledOfferId': offerId,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            return OfferClaimOutcome.claimed;
          },
          timeout: _timeout,
          maxAttempts: 1,
        );
        if (result != null) return result;
      } on FirebaseException catch (e) {
        // Denied = this entry is not the code (or the offer is gone).
        if (e.code != 'permission-denied') {
          debugPrint('[OfferService] claim failed: ${e.code}');
          return OfferClaimOutcome.failed;
        }
      } catch (e) {
        debugPrint('[OfferService] claim failed: ${e.runtimeType}');
        return OfferClaimOutcome.failed;
      }
    }
    return OfferClaimOutcome.notMatched;
  }

  /// Owner 2026-10-28 (speed): the entry just written is the likely code, so
  /// it is claimed first — one transaction instead of two for a first entry.
  /// The other entry stays as a fallback (e.g. both entries equal the code:
  /// the rules then settle attempt2).
  static List<int> claimOrder(int latestEntry) =>
      latestEntry == 1 ? const [1, 2] : const [2, 1];

  /// Owner 2026-10-30 (speed): an offer the earlier entries were already
  /// tried on (and failed) needs only the new entry — one transaction, not
  /// two. A NEW offer still gets every entry (the old one may fit it).
  static List<int> claimOrderFor(
    String offerId,
    int latestEntry,
    Set<String> latestOnlyFor,
  ) =>
      latestOnlyFor.contains(offerId) && (latestEntry == 1 || latestEntry == 2)
      ? [latestEntry]
      : claimOrder(latestEntry);

  /// ONE_TAP [✅ አረጋግጥ]: no code, no counter (rules: single candidate only).
  Future<OfferClaimOutcome> confirmOneTap({
    required String businessId,
    required String requestId,
    required String offerId,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || businessId.isEmpty) return OfferClaimOutcome.failed;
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

  /// 1 or 2 for the next entry on this request, null when both are used.
  static int? nextAttemptNumber(Map<String, dynamic> request) {
    if (request['attempt1'] is! String) return 1;
    if (request['attempt2'] is! String) return 2;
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

  bool isLockedOn(int today) =>
      day == today &&
      (dayWrong >= OfferService.maxWrongPerDay ||
          streak >= OfferService.maxWrongInARow);

  /// Counter after one more entry, or null when locked until the next day.
  EntryCounter? afterEntry({
    required int day,
    required String requestId,
    required int n,
  }) {
    if (isLockedOn(day)) return null;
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

enum OfferEntryOutcome { saved, locked, noAttemptsLeft, closed, failed }

class OfferEntryResult {
  const OfferEntryResult(
    this.outcome, {
    this.entriesLeftOnRequest = 0,
    this.counter,
  });

  final OfferEntryOutcome outcome;
  final int entriesLeftOnRequest;
  final EntryCounter? counter;
}

enum OfferClaimOutcome { claimed, notMatched, failed }
