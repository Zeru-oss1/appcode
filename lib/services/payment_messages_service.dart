import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

/// PaymentMessagesService — Firestore-backed real payment stream
///
/// Architecture:
///   businesses/{businessId}/paymentEvents (Firestore) → stream → Owner Dashboard UI
///
/// Rules:
///   - NO hardcoded/dummy data
///   - If Firestore is empty → empty list shown
///   - Real-time updates via Firestore onSnapshot
///   - Privacy: rawSms/localRawPayload never stored in Firestore (Rule 9/11)
///   - D16 (2026-10-01): path fixed to subcollection — Rule 18 (business isolation)
///
/// Lifecycle contract:
///   init(businessId) — call after login/session confirmed; idempotent for same businessId
///   stop()           — call on logout or business reset; does NOT permanently close controller
///   dispose()        — permanent teardown; call only from app-level owner (not individual screens)
///
/// IMPORTANT: dispose() is NEVER called by individual screens (singleton shared across screens).
///   Only stop() should be called on logout/reset events.
class PaymentMessagesService {
  static final PaymentMessagesService _instance =
      PaymentMessagesService._internal();

  factory PaymentMessagesService() => _instance;

  PaymentMessagesService._internal();
  // NOTE: listener is NOT started in constructor.
  // Call init(businessId) once AppSession.businessId is confirmed.

  final StreamController<List<Map<String, dynamic>>> _controller =
      StreamController<List<Map<String, dynamic>>>.broadcast();

  StreamSubscription<QuerySnapshot>? _firestoreSubscription;
  List<Map<String, dynamic>> _messages = [];
  String? _currentBusinessId;
  // Generation counter: incremented on every business switch or stop().
  // Callbacks capture their own generation at start; stale callbacks are dropped.
  int _generation = 0;

  /// Real-time stream of payment messages for UI
  Stream<List<Map<String, dynamic>>> get messagesStream => _controller.stream;

  /// Current snapshot (synchronous access)
  List<Map<String, dynamic>> get messages => List.unmodifiable(_messages);

  // ── Internal helper: emit only when controller is open ───────────────────
  void _emit(List<Map<String, dynamic>> list) {
    if (!_controller.isClosed) {
      _controller.add(list);
    }
  }

  /// Stop listening and clear cached data. Safe to call on logout/business reset.
  ///
  /// - Cancels active subscription.
  /// - Clears _currentBusinessId so next init() will start a fresh listener.
  /// - Clears _messages and emits an empty list (callers see nothing stale).
  /// - Does NOT permanently close the broadcast controller (singleton stays reusable).
  void stop() {
    _generation++;
    _firestoreSubscription?.cancel();
    _firestoreSubscription = null;
    _currentBusinessId = null;
    _messages = [];
    _emit(List.unmodifiable(_messages));
  }

  /// Start (or restart) listening to the correct Firestore subcollection.
  ///
  /// Must be called after [businessId] is confirmed (e.g. in initState / after login).
  ///   - Same businessId called again → no-op (idempotent).
  ///   - Different businessId → old listener cancelled + old messages cleared, new listener started.
  ///   - Empty [businessId] → fail-closed: calls stop(), emits empty list, no Firestore query.
  void init(String businessId) {
    // Fail-closed guard: empty businessId → full stop (cancel + clear + emit empty)
    if (businessId.isEmpty) {
      stop();
      return;
    }

    // No-op if already listening to the same business
    if (_currentBusinessId == businessId) return;

    // Switch businesses: cancel old listener and clear stale data BEFORE starting new one.
    // Incrementing _generation invalidates any in-flight callbacks from the old subscription.
    _generation++;
    final int capturedGeneration = _generation;
    _firestoreSubscription?.cancel();
    _firestoreSubscription = null;
    _currentBusinessId = businessId;

    // Clear previous business messages immediately — never show stale data during switch
    _messages = [];
    _emit(List.unmodifiable(_messages));

    // ✅ D16 — subcollection path (Rule 18: each business reads its own data only)
    // Query limit: 20 (free daily limit). Cursor pagination deferred to history task.
    _firestoreSubscription = FirebaseFirestore.instance
        .collection('businesses')
        .doc(businessId)
        .collection('paymentEvents')
        .orderBy('createdAt', descending: true)
        .limit(20) // D16: matches free-plan dailyPaymentLimit; cursor pagination deferred
        .snapshots()
        .listen(
          (snapshot) {
            // Drop callbacks from a previous subscription (generation guard)
            if (capturedGeneration != _generation) return;
            try {
              final mapped = snapshot.docs.map((doc) {
                return _mapToUi(doc.id, doc.data());
              }).toList();
              _messages = mapped;
              _emit(List.unmodifiable(_messages));
            } catch (e, st) {
              // Fail-closed on mapping error: clear and emit empty.
              // Log sanitized error — never include payment data or raw payload.
              // ignore: avoid_print
              print('[PaymentMessagesService] mapping error (no payload): ${e.runtimeType}');
              // ignore: avoid_print
              print('[PaymentMessagesService] stack: $st');
              _messages = [];
              _emit(List.unmodifiable(_messages));
            }
          },
          onError: (Object e, StackTrace st) {
            // Drop callbacks from a previous subscription (generation guard)
            if (capturedGeneration != _generation) return;
            // onError is mandatory (MASTER_GUIDE Rule 8 — Firestore listener)
            // Fail-closed: clear and emit empty; log sanitized error only.
            // ignore: avoid_print
            print('[PaymentMessagesService] Firestore error (no payload): ${e.runtimeType}');
            // ignore: avoid_print
            print('[PaymentMessagesService] stack: $st');
            _messages = [];
            _emit(List.unmodifiable(_messages));
          },
        );
  }

  /// Maps a Firestore paymentEvents document → UI map format
  ///
  /// Provider field inspection (FirestoreSyncManager.kt lines 167/175):
  ///   Kotlin writes BOTH "provider" AND "providerId" with the same value from SQLite
  ///   column "provider_id". NativePaymentParser produces exact lowercase strings:
  ///     "telebirr"  (all Telebirr parse results)
  ///     "cbe"       (CBE parse results)
  ///   contains() fallback is display-only label mapping — confirmed deterministic
  ///   against actual Kotlin-produced values. No guess involved.
  Map<String, dynamic> _mapToUi(String docId, Map<String, dynamic> data) {
    // Money rule: amountMinor is always int. double is display only (Rule 5).
    final int? amountMinor = data['amountMinor'] as int?;
    final double amount = (amountMinor != null && amountMinor > 0)
        ? amountMinor / 100.0
        : 0.0;

    // Timestamp: sourceEventTime preferred, fallback createdAt
    final Timestamp? ts =
        (data['sourceEventTime'] as Timestamp?) ??
        (data['createdAt'] as Timestamp?);
    final DateTime? dateTime = ts?.toDate().toLocal();

    // Provider field: Kotlin writes both "provider" and "providerId" (same value).
    // Primary key is "provider" (required by firestore.rules); "providerId" is legacy fallback.
    // Values are exact: "telebirr" | "cbe" | providerHint string from parser.
    final String provider = (
      (data['provider'] as String?) ??
      (data['providerId'] as String?) ??
      ''
    ).toLowerCase();
    final String bank = _bankLabel(provider);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    String dateLabelAm = '';
    String dateLabelEn = '';
    if (dateTime != null) {
      final d = DateTime(dateTime.year, dateTime.month, dateTime.day);
      if (d == today) {
        dateLabelAm = 'ዛሬ';
        dateLabelEn = 'Today';
      } else if (d == yesterday) {
        dateLabelAm = 'ትናንት';
        dateLabelEn = 'Yesterday';
      } else {
        final label = '${dateTime.day}/${dateTime.month}/${dateTime.year}';
        dateLabelAm = label;
        dateLabelEn = label;
      }
    }

    return {
      'id': docId,
      // senderName = the customer who paid the owner
      'customerName': data['senderName'] ?? '',
      'customerPhone': '', // not stored in paymentEvents
      'amount': amount,
      'bank': bank,
      // All synced paymentEvents are verified incoming payments
      'status': 'forwarded',
      'employeeName': '', // not stored in paymentEvents
      'time': dateTime != null ? _formatTime(dateTime) : '',
      'dateTime': dateTime,
      'dateLabelAm': dateLabelAm,
      'dateLabelEn': dateLabelEn,
      // Kotlin writes 'referenceId' (FirestoreSyncManager line 174)
      'referenceNumber': (data['referenceId'] as String?) ?? docId,
      // rawSms/localRawPayload NEVER reaches Firestore — Rule 9/11 / Play Store policy
      'rawSms': '',
    };
  }

  /// Maps provider string → human-readable bank name (display only)
  String _bankLabel(String provider) {
    if (provider.contains('telebirr')) return 'Telebirr';
    if (provider.contains('cbe')) return 'CBE';
    return provider;
  }

  /// Formats DateTime → Amharic-style time string (e.g. "10:42 ጠዋት")
  String _formatTime(DateTime dt) {
    final int h = dt.hour;
    final String m = dt.minute.toString().padLeft(2, '0');
    final String ampm = h < 12 ? 'ጠዋት' : 'ከሰዓት';
    final int hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$hour12:$m $ampm';
  }

  /// Update local status (optimistic UI) — does NOT write to Firestore
  void updateStatus(String id, String newStatus) {
    final int index = _messages.indexWhere((m) => m['id'] == id);
    if (index != -1) {
      _messages[index]['status'] = newStatus;
      _emit(List.unmodifiable(_messages));
    }
  }

  /// No-op: Firestore stream handles all updates automatically.
  /// Kept for API compatibility with existing callers.
  void addMessage(Map<String, dynamic> message) {
    // intentionally empty — Firestore stream is the single source of truth
  }

  /// Permanent teardown. Call only from app-level owner, NOT from individual screens.
  /// Individual screens should call stop() instead.
  /// dispose() is never called in the current codebase — verified by inspection.
  void dispose() {
    _generation++;
    _firestoreSubscription?.cancel();
    _firestoreSubscription = null;
    _currentBusinessId = null;
    _messages = [];
    _controller.close(); // permanent — do not call add() after this
  }
}
