import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

/// PaymentMessagesService — Firestore-backed real payment stream
///
/// Architecture:
///   payment_events (Firestore) → stream → Owner Dashboard UI
///
/// Rules:
///   - NO hardcoded/dummy data
///   - If Firestore is empty → empty list shown
///   - Real-time updates via Firestore onSnapshot
///   - Privacy: rawSms never stored in Firestore (Rule 9), always empty here
class PaymentMessagesService {
  static final PaymentMessagesService _instance =
      PaymentMessagesService._internal();

  factory PaymentMessagesService() => _instance;

  PaymentMessagesService._internal() {
    _listenToFirestore();
  }

  final StreamController<List<Map<String, dynamic>>> _controller =
      StreamController<List<Map<String, dynamic>>>.broadcast();

  StreamSubscription<QuerySnapshot>? _firestoreSubscription;
  List<Map<String, dynamic>> _messages = [];

  /// Real-time stream of payment messages for UI
  Stream<List<Map<String, dynamic>>> get messagesStream => _controller.stream;

  /// Current snapshot (synchronous access)
  List<Map<String, dynamic>> get messages => List.unmodifiable(_messages);

  /// Subscribe to Firestore payment_events collection
  /// 🔴 TODO (Step 0 / D16): Change to subcollection path
  /// Current: /payment_events (violates Rule 18)
  /// Target:  /businesses/{businessId}/paymentEvents/{refId}
  void _listenToFirestore() {
    // ⚠️ TEMPORARY: Using top-level path until D16 implementation
    _firestoreSubscription = FirebaseFirestore.instance
        .collection('payment_events')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .listen(
          (snapshot) {
            _messages = snapshot.docs.map((doc) {
              return _mapToUi(doc.id, doc.data());
            }).toList();
            _controller.add(_messages);
          },
          onError: (Object e) {
            // On Firestore error → emit empty (never crash UI)
            _messages = [];
            _controller.add(_messages);
          },
        );
  }

  /// Maps a Firestore payment_events document → UI map format
  Map<String, dynamic> _mapToUi(String docId, Map<String, dynamic> data) {
    // ── Amount: amountMinor (cents) → ETB ──────────────────────
    final int? amountMinor = data['amountMinor'] as int?;
    final double amount = (amountMinor != null && amountMinor > 0)
        ? amountMinor / 100.0
        : 0.0;

    // ── Timestamp: sourceEventTime preferred, fallback createdAt ─
    final Timestamp? ts =
        (data['sourceEventTime'] as Timestamp?) ??
        (data['createdAt'] as Timestamp?);
    final DateTime? dateTime = ts?.toDate().toLocal();

    // ── Bank label from providerId ───────────────────────────────
    final String providerId = (data['providerId'] as String? ?? '')
        .toLowerCase();
    final String bank = _bankLabel(providerId);

    // ── Date labels (Amharic + English) ─────────────────────────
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
      'customerPhone': '', // not stored in payment_events
      'amount': amount,
      'bank': bank,
      // All synced payment_events are verified incoming payments
      'status': 'forwarded',
      'employeeName': '', // not stored in payment_events
      'time': dateTime != null ? _formatTime(dateTime) : '',
      'dateTime': dateTime,
      'dateLabelAm': dateLabelAm,
      'dateLabelEn': dateLabelEn,
      'referenceNumber': data['referenceId'] as String? ?? docId,
      // rawSms is NEVER stored in Firestore (privacy Rule 9)
      'rawSms': '',
    };
  }

  /// Maps providerId string → human-readable bank name
  String _bankLabel(String providerId) {
    if (providerId.contains('telebirr')) return 'Telebirr';
    if (providerId.contains('cbe')) return 'CBE';
    return providerId;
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
      _controller.add(_messages);
    }
  }

  /// No-op: Firestore stream handles all updates automatically.
  /// Kept for API compatibility with existing callers.
  void addMessage(Map<String, dynamic> message) {
    // intentionally empty — Firestore stream is the single source of truth
  }

  void dispose() {
    _firestoreSubscription?.cancel();
    _controller.close();
  }
}
