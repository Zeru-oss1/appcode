import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/entitlements.dart';
import '../models/payment_request.dart';

/// O52: persists employee PaymentRequests at
/// `businesses/{businessId}/paymentRequests/{requestId}` so they survive app
/// close, reboot and background kills.
///
/// - One-shot reads/writes only: no listener, no polling (battery, Spark quota).
/// - Writes run as transactions: offline they fail instead of being queued and
///   replayed later, so a retry after a reported failure cannot duplicate a
///   request. Every call is bounded by [_timeout] and fails closed
///   (null / false / empty); logs carry the error type only.
/// - `createdAt` is the server time; expiry = createdAt + 5 min × (1 +
///   `extensions`), at most 15 min ([PaymentRequest.expiryFor], Task 6 §3m).
/// - firestore.rules is the authority: only an employee with an accepted
///   invitation for this shop's owner and his own verified phone can write.
/// - Max 3 active requests per employee (RDP §8.7), enforced by the server:
///   each request is written together with one of the employee's three slot
///   docs `businesses/{businessId}/requestSlots/{uid}_{1..3}`. A slot can be
///   re-taken only when its request is no longer pending or 2 min past its
///   expiry (server time).
class PaymentRequestService {
  PaymentRequestService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static const Duration _timeout = Duration(seconds: 8);
  // Matches the `list` rule bound. Newest pending first, so up to 7 stale
  // (never expired server-side) pending rows cannot hide the 3 active ones.
  static const int _restoreLimit = 10;
  static const int _maxNoteLength = 200;
  static const int _maxSenderNameLength = 60;
  static const int _slotCount = 3;

  CollectionReference<Map<String, dynamic>> _requests(String businessId) =>
      _firestore
          .collection('businesses')
          .doc(businessId)
          .collection('paymentRequests');

  CollectionReference<Map<String, dynamic>> _slots(String businessId) =>
      _firestore
          .collection('businesses')
          .doc(businessId)
          .collection('requestSlots');

  static String _clip(String value, int max) {
    final trimmed = value.trim();
    return trimmed.length <= max ? trimmed : trimmed.substring(0, max);
  }

  /// Writes a new pending request and its slot in one transaction.
  /// [PaymentRequestCreateResult.requestId] is null on any failure (offline,
  /// denied, invalid input, no free slot); the caller must not show the
  /// request as sent then.
  Future<PaymentRequestCreateResult> create({
    required String businessId,
    required String connectionId,
    required String ownerUid,
    required int amountMinor,
    // Task 6: bank the customer pays with (required, no default; one of
    // Entitlements.premiumBanks — firestore.rules checks the same list).
    required String bank,
    String note = '',
    String senderName = '',
    Set<String> busyRequestIds = const {},
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null ||
        !Entitlements.premiumBanks.contains(bank) ||
        businessId.trim().isEmpty ||
        connectionId.trim().isEmpty ||
        ownerUid.trim().isEmpty ||
        amountMinor < PaymentRequest.minAmountMinor ||
        amountMinor > PaymentRequest.maxAmountMinor) {
      debugPrint('[PaymentRequestService] create rejected: invalid input');
      return const PaymentRequestCreateResult.failed(
        PaymentRequestCreateFailure.invalidInput,
      );
    }
    // Read in the catch below, so declared outside the try.
    var speculative = false;
    try {
      final shopId = businessId.trim();
      final ref = _requests(shopId).doc();
      final cleanNote = _clip(note, _maxNoteLength);
      final cleanSender = _clip(senderName, _maxSenderNameLength);
      // No outer .timeout(): abandoning a still-running commit could let it
      // land after we reported failure. maxAttempts 1: a retry after a lost
      // reply would see our own slot taken and write a second request.
      final slotId = await _firestore.runTransaction<String?>(
        (tx) async {
          final pick = await _pickFreeSlot(
            tx,
            shopId,
            uid,
            _slotOrder(shopId, uid, busyRequestIds),
          );
          if (pick == null) return null;
          final slotId = pick.slotId;
          speculative = pick.speculative;
          tx.set(_slots(shopId).doc(slotId), <String, dynamic>{
            'employeeId': uid,
            'slot': int.parse(slotId.split('_').last),
            'requestId': ref.id,
            'createdAt': FieldValue.serverTimestamp(),
          });
          tx.set(ref, <String, dynamic>{
            'requestId': ref.id,
            'businessId': shopId,
            'employeeId': uid,
            'ownerId': ownerUid.trim(),
            'connectionId': connectionId.trim(),
            'slotId': slotId,
            'amountMinor': amountMinor,
            'bank': bank,
            if (cleanSender.isNotEmpty) 'senderName': cleanSender,
            if (cleanNote.isNotEmpty) 'note': cleanNote,
            'status': PaymentRequestStatus.pending.value,
            'createdAt': FieldValue.serverTimestamp(),
          });
          return slotId;
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
      if (slotId == null) {
        debugPrint('[PaymentRequestService] create rejected: no free slot');
        return const PaymentRequestCreateResult.failed(
          PaymentRequestCreateFailure.noFreeSlot,
        );
      }
      _rememberSlot(shopId, uid, ref.id, slotId);
      return PaymentRequestCreateResult.created(ref.id);
    } on FirebaseException catch (e) {
      debugPrint('[PaymentRequestService] create failed: ${e.code}');
      // Denied on a slot we only guessed was expired = all 3 still held by
      // server time (the invitation was re-checked online just before).
      if (speculative && e.code == 'permission-denied') {
        return const PaymentRequestCreateResult.failed(
          PaymentRequestCreateFailure.noFreeSlot,
        );
      }
      return const PaymentRequestCreateResult.failed(
        PaymentRequestCreateFailure.failed,
      );
    } catch (e) {
      debugPrint('[PaymentRequestService] create failed: ${e.runtimeType}');
      return const PaymentRequestCreateResult.failed(
        PaymentRequestCreateFailure.failed,
      );
    }
  }

  /// Slot to try: empty, or its request no longer pending. Otherwise the
  /// slot whose request ends first (createdAt + extensions) is tried
  /// speculatively — the phone clock is never trusted here; firestore.rules
  /// decides with server time and denies the commit if it is still held.
  Future<_SlotPick?> _pickFreeSlot(
    Transaction tx,
    String businessId,
    String uid,
    List<int> order,
  ) async {
    String? oldestSlotId;
    DateTime? oldestEnd;
    for (final n in order) {
      final slotId = '${uid}_$n';
      final snap = await tx.get(_slots(businessId).doc(slotId));
      final data = snap.data();
      if (!snap.exists || data == null) return _SlotPick(slotId);
      final requestId = data['requestId'];
      var extensions = 0;
      if (requestId is String && requestId.isNotEmpty) {
        final request = await tx.get(_requests(businessId).doc(requestId));
        final requestData = request.data();
        if (requestData?['status'] != PaymentRequestStatus.pending.value) {
          return _SlotPick(slotId);
        }
        final raw = requestData?['extensions'];
        if (raw is int) extensions = raw;
      }
      // Slot and request share the same server createdAt (rules).
      final createdAt = data['createdAt'];
      if (createdAt is Timestamp) {
        final end = PaymentRequest.expiryFor(createdAt.toDate(), extensions);
        if (oldestEnd == null || end.isBefore(oldestEnd)) {
          oldestEnd = end;
          oldestSlotId = slotId;
        }
      }
    }
    return oldestSlotId == null
        ? null
        : _SlotPick(oldestSlotId, speculative: true);
  }

  // Owner 2026-11-03 (part 2, issue 3): which slot holds which request, as this
  // phone wrote or restored it (memory only, per shop + user, bounded). Only an
  // ORDER hint: a slot this phone believes free is read first (usually 2 reads
  // instead of up to 6 on 2G). The transaction still reads the slot and its
  // request, and the rules still decide; a wrong hint costs nothing extra.
  static final Map<String, String> _slotOfRequest = {};
  static const int _slotMemoryMax = 30;

  static void _rememberSlot(String businessId, String uid, String requestId, String slotId) {
    if (!slotId.startsWith('${uid}_')) return;
    _slotOfRequest['$businessId|$uid|$requestId'] = slotId;
    while (_slotOfRequest.length > _slotMemoryMax) {
      _slotOfRequest.remove(_slotOfRequest.keys.first);
    }
  }

  /// Slots 1..3, those held by [busyRequestIds] last.
  static List<int> _slotOrder(String businessId, String uid, Set<String> busyRequestIds) {
    final busy = <String>{
      for (final id in busyRequestIds)
        if (_slotOfRequest['$businessId|$uid|$id'] case final String slot) slot,
    };
    final all = [for (var n = 1; n <= _slotCount; n++) n];
    return [
      ...all.where((n) => !busy.contains('${uid}_$n')),
      ...all.where((n) => busy.contains('${uid}_$n')),
    ];
  }

  @visibleForTesting
  static List<int> slotOrderForTest(String businessId, String uid, Set<String> busy) =>
      _slotOrder(businessId, uid, busy);

  @visibleForTesting
  static void rememberSlotForTest(String businessId, String uid, String requestId, String slotId) =>
      _rememberSlot(businessId, uid, requestId, slotId);

  /// Employee cancels his own pending request. Returns false on any failure.
  Future<bool> cancel({
    required String businessId,
    required String requestId,
  }) async =>
      await cancelRequest(businessId: businessId, requestId: requestId) ==
      PaymentRequestCancelResult.cancelled;

  /// Owner 2026-11-01 (§7l): one server read of the caller's own request by
  /// id — what really happened after a lost reply, a restart or offline
  /// time (confirmed? cancelled? still pending?). Null = unreadable/offline.
  Future<PaymentRequestCancelAnswer?> fetchOutcome({
    required String businessId,
    required String requestId,
  }) async {
    if (_auth.currentUser == null ||
        businessId.trim().isEmpty ||
        requestId.trim().isEmpty) {
      return null;
    }
    try {
      final snap = await _requests(businessId.trim())
          .doc(requestId.trim())
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      final data = snap.data();
      if (snap.metadata.isFromCache || snap.metadata.hasPendingWrites) return null;
      final status = data?['status'];
      if (data == null) {
        return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.closed);
      }
      if (status == PaymentRequestStatus.confirmed.value) {
        final matched = data['matchedOfferId'];
        final matchedAt = data['matchedAt'];
        final amount = data['amountMinor'];
        final bank = data['bank'];
        return PaymentRequestCancelAnswer(
          PaymentRequestCancelResult.confirmed,
          matchedOfferId: matched is String ? matched : null,
          confirmedAt: matchedAt is Timestamp ? matchedAt.toDate() : null,
          amountMinor: amount is int ? amount : null,
          bank: bank is String ? bank : '',
        );
      }
      if (status == PaymentRequestStatus.pending.value) {
        // A hidden/expired UI card is not a settled server outcome. The
        // same request may still be verified, so retain its recovery marker.
        return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.pending);
      }
      if (status == PaymentRequestStatus.cancelled.value) {
        return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.cancelled);
      }
      return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.closed);
    } catch (e) {
      debugPrint('[PaymentRequestService] outcome read failed: ${e.runtimeType}');
      return null;
    }
  }

  /// [cancelRequestWithMatch] without the matched payment.
  Future<PaymentRequestCancelResult> cancelRequest({
    required String businessId,
    required String requestId,
  }) async =>
      (await cancelRequestWithMatch(businessId: businessId, requestId: requestId)).result;

  /// Like [cancel], but tells "no longer pending" ([closed]: nothing left to
  /// cancel) from "could not reach the server" ([failed]: try again later),
  /// and "already paid" ([PaymentRequestCancelResult.confirmed], with the
  /// confirming offer when known) from both.
  Future<PaymentRequestCancelAnswer> cancelRequestWithMatch({
    required String businessId,
    required String requestId,
  }) async {
    if (_auth.currentUser == null) {
      return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.failed);
    }
    if (businessId.trim().isEmpty || requestId.trim().isEmpty) {
      return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.closed);
    }
    try {
      final ref = _requests(businessId.trim()).doc(requestId.trim());
      return await _firestore
          .runTransaction<PaymentRequestCancelAnswer>(
            (tx) async {
              final data = (await tx.get(ref)).data();
              final status = data?['status'];
              if (status == PaymentRequestStatus.cancelled.value) {
                return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.cancelled);
              }
              if (status == PaymentRequestStatus.confirmed.value) {
                final matched = data?['matchedOfferId'];
                final matchedAt = data?['matchedAt'];
                final amount = data?['amountMinor'];
                final bank = data?['bank'];
                return PaymentRequestCancelAnswer(
                  PaymentRequestCancelResult.confirmed,
                  matchedOfferId: matched is String ? matched : null,
                  confirmedAt: matchedAt is Timestamp ? matchedAt.toDate() : null,
                  amountMinor: amount is int ? amount : null,
                  bank: bank is String ? bank : '',
                );
              }
              if (status != PaymentRequestStatus.pending.value) {
                return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.closed);
              }
              tx.update(ref, <String, dynamic>{
                'status': PaymentRequestStatus.cancelled.value,
                'updatedAt': FieldValue.serverTimestamp(),
              });
              return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.cancelled);
            },
            timeout: _timeout,
            maxAttempts: 3,
          );
    } catch (e) {
      debugPrint('[PaymentRequestService] cancel failed: ${e.runtimeType}');
      return const PaymentRequestCancelAnswer(PaymentRequestCancelResult.failed);
    }
  }

  /// [+5 ደቂቃ ጨምር] (Task 6 §3m): adds one server-counted extension to the
  /// caller's own pending request. `extended(n)` = server count now (also
  /// when it was already at the cap — the phone's count was stale);
  /// `closed` = request no longer pending; `failed` = offline/denied (e.g.
  /// > 2 min past expiry). Offline fails instead of queueing.
  /// [expectedExtensions] = the count this phone shows (O124).
  Future<PaymentRequestExtendResult> extend({
    required String businessId,
    required String requestId,
    required int expectedExtensions,
  }) async {
    if (_auth.currentUser == null ||
        businessId.trim().isEmpty ||
        requestId.trim().isEmpty) {
      return const PaymentRequestExtendResult.failed();
    }
    try {
      final ref = _requests(businessId.trim()).doc(requestId.trim());
      return await _firestore.runTransaction<PaymentRequestExtendResult>(
        (tx) async {
          final data = (await tx.get(ref)).data();
          if (data?['status'] != PaymentRequestStatus.pending.value) {
            return const PaymentRequestExtendResult.closed();
          }
          final raw = data?['extensions'];
          final current = raw is int ? raw : 0;
          final next = nextExtensions(current, expectedExtensions);
          if (next == null) {
            return PaymentRequestExtendResult.extended(current);
          }
          tx.update(ref, <String, dynamic>{
            'extensions': next,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return PaymentRequestExtendResult.extended(next);
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
    } catch (e) {
      debugPrint('[PaymentRequestService] extend failed: ${e.runtimeType}');
      return const PaymentRequestExtendResult.failed();
    }
  }

  /// O124 (owner 2026-11-12): the count after one [+5], or null = add nothing and
  /// keep the server's count. The server already being ahead of the phone means an
  /// earlier +5 landed but its answer was lost; a retry must not add a second one.
  @visibleForTesting
  static int? nextExtensions(int current, int expected) =>
      current > expected || current >= PaymentRequest.maxExtensions ? null : current + 1;

  /// O59: server clock minus phone clock, or null (offline / failure).
  /// A forced ID-token refresh returns the server's mint time (`iat`, whole
  /// seconds) — no Firestore read or write, so no Spark quota is used.
  Future<Duration?> serverClockOffset() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      final before = DateTime.now();
      final token = await user.getIdTokenResult(true).timeout(_timeout);
      final after = DateTime.now();
      final issuedAt = token.issuedAtTime;
      if (issuedAt == null) return null;
      final deviceMid = before.add(after.difference(before) ~/ 2);
      return issuedAt.difference(deviceMid);
    } catch (e) {
      debugPrint(
        '[PaymentRequestService] clock offset failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  /// O59: server `createdAt` of the caller's own request (one server read),
  /// or null on failure. Used only when the server clock offset is unknown.
  Future<DateTime?> fetchCreatedAt({
    required String businessId,
    required String requestId,
  }) async {
    if (_auth.currentUser == null ||
        businessId.trim().isEmpty ||
        requestId.trim().isEmpty) {
      return null;
    }
    try {
      final snap = await _requests(businessId.trim())
          .doc(requestId.trim())
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      final createdAt = snap.data()?['createdAt'];
      return createdAt is Timestamp ? createdAt.toDate() : null;
    } catch (e) {
      debugPrint(
        '[PaymentRequestService] createdAt read failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  /// One bounded server read on reopen: this employee's newest pending
  /// requests still held (life + 2 min grace for +5/cancel), oldest first.
  /// Empty on failure. No clock cutoff in the query; the final filter uses
  /// [now] read after the network call (O59: the caller's server-frame
  /// clock), else phone time + [clockOffset].
  Future<List<PaymentRequest>> loadActive({
    required String businessId,
    Duration clockOffset = Duration.zero,
    DateTime Function()? now,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || businessId.trim().isEmpty) return const [];
    try {
      final snapshot = await _requests(businessId.trim())
          .where('employeeId', isEqualTo: uid)
          .where('status', isEqualTo: PaymentRequestStatus.pending.value)
          .orderBy('createdAt', descending: true)
          .limit(_restoreLimit)
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      if (snapshot.metadata.isFromCache) return const [];
      final at = now?.call() ?? DateTime.now().add(clockOffset);
      final active = <PaymentRequest>[];
      for (final doc in snapshot.docs) {
        if (doc.metadata.hasPendingWrites) continue;
        final request = PaymentRequest.fromFirestoreMap(doc.id, doc.data());
        if (request == null) {
          debugPrint('[PaymentRequestService] skipped unparsable request');
          continue;
        }
        final slot = doc.data()['slotId'];
        if (slot is String) _rememberSlot(businessId.trim(), uid, doc.id, slot);
        if (request.isHeldAt(at)) active.add(request);
      }
      active.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return active;
    } catch (e) {
      debugPrint('[PaymentRequestService] restore failed: ${e.runtimeType}');
      return const [];
    }
  }
}

class _SlotPick {
  const _SlotPick(this.slotId, {this.speculative = false});
  final String slotId;
  final bool speculative;
}

enum PaymentRequestCreateFailure { invalidInput, noFreeSlot, failed }

class PaymentRequestCancelAnswer {
  const PaymentRequestCancelAnswer(
    this.result, {
    this.matchedOfferId,
    this.confirmedAt,
    this.amountMinor,
    this.bank = '',
  });

  final PaymentRequestCancelResult result;

  /// Only for [PaymentRequestCancelResult.confirmed]: what was paid, so a
  /// confirmation found after a restart (no card any more) is not lost.
  final String? matchedOfferId;
  final DateTime? confirmedAt;
  final int? amountMinor;
  final String bank;
}

enum PaymentRequestCancelResult {
  cancelled,

  /// Already confirmed (a claim won the race with the cancel): it is PAID —
  /// owner 2026-10-31: never shown as cancelled.
  confirmed,
  closed,

  /// Only from [fetchOutcome]: the request is still open on the server.
  pending,
  failed,
}

class PaymentRequestExtendResult {
  const PaymentRequestExtendResult.extended(int this.extensions)
    : closed = false;
  const PaymentRequestExtendResult.closed() : extensions = null, closed = true;
  const PaymentRequestExtendResult.failed()
    : extensions = null,
      closed = false;

  final int? extensions;
  final bool closed;
}

class PaymentRequestCreateResult {
  const PaymentRequestCreateResult.created(String this.requestId)
    : failure = null;
  const PaymentRequestCreateResult.failed(
    PaymentRequestCreateFailure this.failure,
  ) : requestId = null;

  final String? requestId;
  final PaymentRequestCreateFailure? failure;
}
