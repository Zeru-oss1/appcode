import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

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
/// - `createdAt` is the server time; expiry = createdAt + 30 min.
/// - firestore.rules is the authority: only an employee with an accepted
///   invitation for this shop's owner and his own verified phone can write.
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

  CollectionReference<Map<String, dynamic>> _requests(String businessId) =>
      _firestore
          .collection('businesses')
          .doc(businessId)
          .collection('paymentRequests');

  static String _clip(String value, int max) {
    final trimmed = value.trim();
    return trimmed.length <= max ? trimmed : trimmed.substring(0, max);
  }

  /// Writes a new pending request and returns its id, or null on any failure
  /// (offline, denied, invalid input). The caller must not show the request as
  /// sent when null is returned.
  Future<String?> create({
    required String businessId,
    required String connectionId,
    required String ownerUid,
    required int amountMinor,
    String note = '',
    String senderName = '',
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null ||
        businessId.trim().isEmpty ||
        connectionId.trim().isEmpty ||
        ownerUid.trim().isEmpty ||
        amountMinor < PaymentRequest.minAmountMinor ||
        amountMinor > PaymentRequest.maxAmountMinor) {
      debugPrint('[PaymentRequestService] create rejected: invalid input');
      return null;
    }
    try {
      final ref = _requests(businessId.trim()).doc();
      final cleanNote = _clip(note, _maxNoteLength);
      final cleanSender = _clip(senderName, _maxSenderNameLength);
      final data = <String, dynamic>{
        'requestId': ref.id,
        'businessId': businessId.trim(),
        'employeeId': uid,
        'ownerId': ownerUid.trim(),
        'connectionId': connectionId.trim(),
        'amountMinor': amountMinor,
        if (cleanSender.isNotEmpty) 'senderName': cleanSender,
        if (cleanNote.isNotEmpty) 'note': cleanNote,
        'status': PaymentRequestStatus.pending.value,
        'createdAt': FieldValue.serverTimestamp(),
      };
      // No outer .timeout(): abandoning a still-running commit could let it
      // land after we reported failure.
      await _firestore.runTransaction<void>(
        (tx) async {
          tx.set(ref, data);
        },
        timeout: _timeout,
        maxAttempts: 1,
      );
      return ref.id;
    } catch (e) {
      debugPrint('[PaymentRequestService] create failed: ${e.runtimeType}');
      return null;
    }
  }

  /// Employee cancels his own pending request. Returns false on any failure.
  Future<bool> cancel({
    required String businessId,
    required String requestId,
  }) async {
    if (_auth.currentUser == null ||
        businessId.trim().isEmpty ||
        requestId.trim().isEmpty) {
      return false;
    }
    try {
      final ref = _requests(businessId.trim()).doc(requestId.trim());
      return await _firestore.runTransaction<bool>(
        (tx) async {
          final snap = await tx.get(ref);
          final status = snap.data()?['status'];
          if (status == PaymentRequestStatus.cancelled.value) return true;
          if (status != PaymentRequestStatus.pending.value) return false;
          tx.update(ref, <String, dynamic>{
            'status': PaymentRequestStatus.cancelled.value,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          return true;
        },
        timeout: _timeout,
        maxAttempts: 3,
      );
    } catch (e) {
      debugPrint('[PaymentRequestService] cancel failed: ${e.runtimeType}');
      return false;
    }
  }

  /// One bounded server read on reopen: this employee's newest pending
  /// requests that are still inside their 30-minute life, oldest first.
  /// Empty on failure. No client-clock cutoff in the query; the device clock is
  /// only used for the final display filter, like the on-screen timers.
  Future<List<PaymentRequest>> loadActive({required String businessId}) async {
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
      final now = DateTime.now();
      final active = <PaymentRequest>[];
      for (final doc in snapshot.docs) {
        final request = PaymentRequest.fromFirestoreMap(doc.id, doc.data());
        if (request == null) {
          debugPrint('[PaymentRequestService] skipped unparsable request');
          continue;
        }
        if (request.isActiveAt(now)) active.add(request);
      }
      active.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return active;
    } catch (e) {
      debugPrint('[PaymentRequestService] restore failed: ${e.runtimeType}');
      return const [];
    }
  }
}
