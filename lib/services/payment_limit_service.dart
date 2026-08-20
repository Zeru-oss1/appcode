import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'bank_filter_service.dart';

/// ─────────────────────────────────────────────────────────────────
/// PaymentLimitService - Per-Day Payment Limits
/// ─────────────────────────────────────────────────────────────────
///
/// ✅ PHASE 3 UPDATE: Daily limits instead of monthly
///
/// ዋና ሃላፊነቶቹ:
///   1. የዛሬውን ክፍያዎች ብቻ ይቆጥራል (not all-time)
///   2. በየቀኑ በ midnight ራሱን ያስጀምራል (auto-reset)
///   3. Free: 20 ክፍያዎች በቀን
///   4. Premium: 50 ክፍያዎች በቀን
///   5. Old data cleanup: 7 days (free), 14 days (premium)
///
/// ─── Limit Rules ────────────────────────────────────────────────
///
///  | Plan     | Max Payments/Day | Retention |
///  |----------|------------------|-----------|
///  | Free     | 20               | 7 days    |
///  | Premium  | 50               | 14 days   |
///
/// ─────────────────────────────────────────────────────────────────

class PaymentLimitService {
  // ── Singleton ──────────────────────────────────────────────────
  static final PaymentLimitService _instance = PaymentLimitService._internal();
  factory PaymentLimitService() => _instance;
  PaymentLimitService._internal();

  // ── Constants (✅ CHANGED: Per-day limits) ─────────────────────
  static const int kFreeLimitPerDay = 20; // Free: 20 payments/day
  static const int kPremiumLimitPerDay = 50; // Premium: 50 payments/day
  static const int kFreeRetentionDays = 7;
  static const int kPremiumRetentionDays = 14;

  // ── Firebase refs ──────────────────────────────────────────────
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  // ── Internal state (✅ CHANGED: Today's count) ────────────────
  bool _isPremium = false;
  int _todayCount = 0; // Only today's payments

  // Stream controllers — UI updates
  final _premiumController = StreamController<bool>.broadcast();
  final _countController = StreamController<int>.broadcast();

  Stream<bool> get isPremiumStream => _premiumController.stream;
  Stream<int> get paymentCountStream => _countController.stream;

  bool get isPremium => _isPremium;
  int get todayCount => _todayCount;
  int get currentLimit => _isPremium ? kPremiumLimitPerDay : kFreeLimitPerDay;
  bool get isLimitReached => _todayCount >= currentLimit;
  int get remainingSlots => (currentLimit - _todayCount).clamp(0, currentLimit);

  StreamSubscription<DocumentSnapshot>? _userSub;
  StreamSubscription<QuerySnapshot>? _paymentSub;

  // ─────────────────────────────────────────────────────────────
  /// Initialize payment limit tracking
  /// ✅ CHANGED: Tracks only TODAY's payments
  // ─────────────────────────────────────────────────────────────
  Future<void> initialize({required String ownerUid}) async {
    await _userSub?.cancel();
    await _paymentSub?.cancel();

    // 1. isPremium listener
    _userSub = _db.collection('users').doc(ownerUid).snapshots().listen((snap) {
      if (!snap.exists) return;
      final data = snap.data() as Map<String, dynamic>;
      final wasPremium = _isPremium;
      _isPremium = _checkPremiumValid(data);
      _premiumController.add(_isPremium);

      // Bank filter sync
      if (wasPremium != _isPremium) {
        final bankService = BankFilterService();
        if (_isPremium) {
          bankService.unlockPremiumBanks();
        } else {
          bankService.lockPremiumBanks();
        }
      }

      _countController.add(_todayCount);
    });

    // 2. ✅ CHANGED: Count only TODAY's payments
    final todayStart = _getTodayStart();
    _paymentSub = _db
        .collection('users')
        .doc(ownerUid)
        .collection('payments')
        .where(
          'createdAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(todayStart),
        )
        .where('status', isEqualTo: 'success')
        .snapshots()
        .listen((snap) {
          _todayCount = snap.docs.length;
          _countController.add(_todayCount);
        });

    // 3. Clean old payments
    _cleanOldPayments(ownerUid);
  }

  // ─────────────────────────────────────────────────────────────
  /// Add payment to Firestore
  // ─────────────────────────────────────────────────────────────
  Future<PaymentAddResult> addPayment({
    required String ownerUid,
    required String senderName,
    required String refNumber,
    required String bankTag,
    required double amount,
    required String cashierId,
    required String cashierName,
  }) async {
    // Limit check
    if (isLimitReached) {
      return PaymentAddResult.limitReached;
    }

    try {
      await _db.collection('users').doc(ownerUid).collection('payments').add({
        'amount': amount,
        'senderName': senderName,
        'bankTag': bankTag,
        'refNumber': refNumber,
        'cashierId': cashierId,
        'cashierName': cashierName,
        'status': 'success',
        'createdAt': FieldValue.serverTimestamp(),
        'shopId': ownerUid,
      });
      return PaymentAddResult.success;
    } catch (e) {
      return PaymentAddResult.error;
    }
  }

  // ─────────────────────────────────────────────────────────────
  /// Clean old payments (retention period)
  // ─────────────────────────────────────────────────────────────
  Future<void> _cleanOldPayments(String ownerUid) async {
    try {
      final cutoff = _retentionCutoff(_isPremium);

      final oldDocs = await _db
          .collection('users')
          .doc(ownerUid)
          .collection('payments')
          .where('createdAt', isLessThan: Timestamp.fromDate(cutoff))
          .get();

      if (oldDocs.docs.isEmpty) return;

      // Batch delete
      const batchSize = 400;
      final batches = <WriteBatch>[];
      WriteBatch batch = _db.batch();
      int count = 0;

      for (final doc in oldDocs.docs) {
        batch.delete(doc.reference);
        count++;
        if (count % batchSize == 0) {
          batches.add(batch);
          batch = _db.batch();
        }
      }
      if (count % batchSize != 0) batches.add(batch);

      for (final b in batches) {
        await b.commit();
      }
    } catch (_) {
      // Cleanup failure doesn't affect app
    }
  }

  // ─────────────────────────────────────────────────────────────
  /// Check if premium is valid (not expired)
  // ─────────────────────────────────────────────────────────────
  bool _checkPremiumValid(Map<String, dynamic> data) {
    final rawIsPremium = data['isPremium'];
    if (rawIsPremium != true) return false;

    final expireTs = data['premiumExpiresAt'];
    if (expireTs == null) return true; // No expiry = lifetime premium

    final expireDate = (expireTs as Timestamp).toDate();
    return DateTime.now().isBefore(expireDate);
  }

  // ── Retention cutoff date ──────────────────────────────────────
  DateTime _retentionCutoff(bool premium) {
    final days = premium ? kPremiumRetentionDays : kFreeRetentionDays;
    return DateTime.now().subtract(Duration(days: days));
  }

  // ✅ NEW: Get today's start (midnight) in Ethiopian timezone
  DateTime _getTodayStart() {
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 3),
    ); // ET = UTC+3
    final todayStart = DateTime(now.year, now.month, now.day);
    return todayStart.subtract(const Duration(hours: 3)); // Back to UTC
  }

  // ─────────────────────────────────────────────────────────────
  /// Dispose resources
  // ─────────────────────────────────────────────────────────────
  Future<void> dispose() async {
    await _userSub?.cancel();
    await _paymentSub?.cancel();
    await _premiumController.close();
    await _countController.close();
  }

  // ─────────────────────────────────────────────────────────────
  /// Debug/Testing helpers
  // ─────────────────────────────────────────────────────────────
  void debugSetCount(int count) {
    _todayCount = count;
    _countController.add(_todayCount);
  }

  void debugSetPremium(bool value) {
    final wasPremium = _isPremium;
    _isPremium = value;
    _premiumController.add(_isPremium);

    // Bank filter sync
    if (wasPremium != _isPremium) {
      final bankService = BankFilterService();
      if (_isPremium) {
        bankService.unlockPremiumBanks();
      } else {
        bankService.lockPremiumBanks();
      }
    }
  }

  String? get currentUid => _auth.currentUser?.uid;
}

// ─────────────────────────────────────────────────────────────────
/// addPayment() result
// ─────────────────────────────────────────────────────────────────
enum PaymentAddResult { success, limitReached, error }
