import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'bank_filter_service.dart';
import 'package:flutter/foundation.dart';
import '../models/entitlements.dart';
import 'app_session.dart';
import 'entitlements_service.dart';

/// Legacy payment count/storage adapter. EntitlementsService is the only
/// premium and payment-limit authority. The existing retention-window count,
/// users/{ownerUid}/payments path and cleanup algorithm are unchanged.
/// This is NOT an authoritative daily counter.
class PaymentLimitService {
  // ── Singleton ──────────────────────────────────────────────────
  static final PaymentLimitService _instance = PaymentLimitService._internal();
  factory PaymentLimitService() => _instance;
  PaymentLimitService._internal();

  // ── Constants ──────────────────────────────────────────────────
  // Compatibility accessors, not an independent limit configuration.
  static int get kFreeLimit => Entitlements.free.dailyPaymentLimit;
  static int get kPremiumLimit => Entitlements.premium().dailyPaymentLimit;
  static const int kFreeRetentionDays = 7;
  static const int kPremiumRetentionDays = 14;

  // ── Firebase refs ──────────────────────────────────────────────
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  // ── Internal state ─────────────────────────────────────────────
  final _entitlementsService = EntitlementsService();

  bool get _hasEntitlementSession {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid != null &&
        uid.isNotEmpty &&
        uid == AppSession.authUid &&
        (AppSession.role == 'owner' || AppSession.role == 'employee') &&
        AppSession.businessId.trim().isNotEmpty;
  }

  Entitlements get _entitlements {
    try {
      if (!_hasEntitlementSession) return Entitlements.free;
      return _entitlementsService.currentForBusiness(AppSession.businessId);
    } catch (e) {
      debugPrint(
        '[PaymentLimitService] entitlement read failed: ${e.runtimeType}',
      );
      return Entitlements.free;
    }
  }

  void _initEntitlements() {
    try {
      if (AppSession.role == 'owner' && _hasEntitlementSession) {
        // Employees bind only after server-confirming their accepted connection.
        // Idempotent. Payment writes separately await readiness.
        _entitlementsService.init(AppSession.businessId.trim());
      }
    } catch (e) {
      debugPrint(
        '[PaymentLimitService] entitlement init failed: ${e.runtimeType}',
      );
    }
  }

  /// False means retryable/unavailable, NOT an exhausted Free quota.
  Future<bool> prepareEntitlements() async {
    try {
      final uid = _auth.currentUser?.uid;
      final generation = AppSession.scopeGeneration;
      final role = AppSession.role;
      if (uid == null ||
          uid != AppSession.authUid ||
          (role != 'owner' && role != 'employee')) {
        return false;
      }
      if (role == 'employee' &&
          !await AppSession.ensureEmployeeEntitlementScope()) {
        return false;
      }
      final businessId = AppSession.businessId.trim();
      if (businessId.isEmpty ||
          uid != _auth.currentUser?.uid ||
          generation != AppSession.scopeGeneration ||
          role != AppSession.role) {
        return false;
      }
      final ready = await _entitlementsService.ensureReady(businessId);
      return ready &&
          uid == _auth.currentUser?.uid &&
          uid == AppSession.authUid &&
          generation == AppSession.scopeGeneration &&
          role == AppSession.role &&
          businessId == AppSession.businessId.trim();
    } catch (e) {
      debugPrint(
        '[PaymentLimitService] plan preparation failed: ${e.runtimeType}',
      );
      return false;
    }
  }

  int _activeCount = 0;

  // Stream controllers — UI ዝመና

  final _countController = StreamController<int>.broadcast();

  // Each consumer owns its subscriptions. Never replay a queued premium grant.
  Stream<bool> get isPremiumStream => Stream<bool>.multi((controller) {
    void publish() => controller.add(isPremium);
    final entitlementSub = _entitlementsService.stream.listen(
      (_) => publish(),
      onError: (Object e) {
        debugPrint('[PaymentLimitService] entitlement error: ${e.runtimeType}');
        controller.add(false);
      },
    );
    final authSub = _auth.authStateChanges().listen(
      (_) => publish(),
      onError: (Object e) {
        debugPrint('[PaymentLimitService] auth error: ${e.runtimeType}');
        controller.add(false);
      },
    );
    publish();
    controller.onCancel = () async {
      await _cancelSubscription(entitlementSub);
      await _cancelSubscription(authSub);
    };
  }, isBroadcast: true).distinct();
  Stream<int> get paymentCountStream => _countController.stream;

  bool get isPremium => _entitlements.isPremium;
  int get activeCount => _activeCount;
  int get currentLimit => _entitlements.dailyPaymentLimit;
  bool get isLimitReached => _activeCount >= currentLimit;
  int get remainingSlots =>
      (currentLimit - _activeCount).clamp(0, currentLimit);

  StreamSubscription<bool>? _entitlementSub;
  int _generation = 0;
  // Notification deduplication only; never used to authorize a feature.
  bool? _lastNotifiedPremium;
  StreamSubscription<QuerySnapshot>? _paymentSub;

  // ─────────────────────────────────────────────────────────────
  /// App ሲጀምር ወይም ባለቤቱ Login ሲያደርግ ጥራ።
  /// Firestore streams ያስጀምራል — real-time updates ይሰጣል።
  // ─────────────────────────────────────────────────────────────
  Future<void> initialize({required String ownerUid}) async {
    final generation = ++_generation;
    // Capture before awaiting cancellation: an old request must not adopt a
    // new login's session while retaining the old ownerUid.
    final sessionGeneration = AppSession.scopeGeneration;
    final sessionUid = AppSession.authUid;
    final businessId = AppSession.businessId;
    final previousEntitlement = _entitlementSub;
    final previousPayments = _paymentSub;
    _entitlementSub = null;
    _paymentSub = null;
    await _cancelSubscription(previousEntitlement);
    await _cancelSubscription(previousPayments);
    if (generation != _generation) return;
    bool isCurrent() =>
        generation == _generation &&
        sessionGeneration == AppSession.scopeGeneration &&
        sessionUid == AppSession.authUid &&
        sessionUid == _auth.currentUser?.uid &&
        businessId == AppSession.businessId;
    if (ownerUid.trim().isEmpty || !isCurrent()) return;
    _initEntitlements();

    // No users/{uid} premium listener or local premium override remains.
    _entitlementSub = isPremiumStream.listen(
      (notifiedPremium) {
        if (generation != _generation) return;
        // A false error signal must stay false; a queued true is revalidated.
        final premium = notifiedPremium && isPremium;
        if (_lastNotifiedPremium != premium) {
          _lastNotifiedPremium = premium;
          final bankService = BankFilterService();
          if (premium) {
            bankService.unlockPremiumBanks();
          } else {
            bankService.lockPremiumBanks();
          }
        }
        _countController.add(_activeCount);
      },
      onError: (Object e) {
        debugPrint('[PaymentLimitService] premium listener: ${e.runtimeType}');
      },
    );

    // 2. Payment count listener (active = non-expired records only)
    final retentionCutoff = _retentionCutoff(isPremium);
    _paymentSub = _db
        .collection('users')
        .doc(ownerUid)
        .collection('payments')
        .where('createdAt', isGreaterThan: Timestamp.fromDate(retentionCutoff))
        .where('status', isEqualTo: 'success')
        .snapshots()
        .listen(
          (snap) {
            if (!isCurrent()) return;
            _activeCount = snap.docs.length;
            _countController.add(_activeCount);
          },
          onError: (Object e) {
            if (!isCurrent()) return;
            debugPrint(
              '[PaymentLimitService] count listener: ${e.runtimeType}',
            );
          },
        );

    // 3. አሮጌ ክፍያዎች አጽዳ (background — UI አይጠብቅም)
    _cleanOldPayments(ownerUid);
  }

  // ─────────────────────────────────────────────────────────────
  /// ክፍያ ሲረጋገጥ Firestore ላይ ጻፍ።
  /// Returns: PaymentAddResult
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
    final startingUid = _auth.currentUser?.uid;
    final startingGeneration = AppSession.scopeGeneration;
    final startingRole = AppSession.role;
    if (!await prepareEntitlements()) return PaymentAddResult.notReady;
    if (startingUid != _auth.currentUser?.uid ||
        startingUid != AppSession.authUid ||
        startingGeneration != AppSession.scopeGeneration ||
        startingRole != AppSession.role) {
      return PaymentAddResult.notReady;
    }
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
      debugPrint('[PaymentLimitService] add failed: ${e.runtimeType}');
      return PaymentAddResult.error;
    }
  }

  // ─────────────────────────────────────────────────────────────
  /// Client-side cleanup — Retention period ያለፋቸውን ሰርዝ።
  /// Firebase Functions ሳያስፈልግ — App ሲጀምር ይሰራል።
  /// Batch write ስለሚጠቀም Firestore write cost ዝቅተኛ ነው።
  // ─────────────────────────────────────────────────────────────
  Future<void> _cleanOldPayments(String ownerUid) async {
    try {
      final cutoff = _retentionCutoff(isPremium);

      final oldDocs = await _db
          .collection('users')
          .doc(ownerUid)
          .collection('payments')
          .where('createdAt', isLessThan: Timestamp.fromDate(cutoff))
          .get();

      if (oldDocs.docs.isEmpty) return;

      // Batch delete — max 500 per batch (Firestore limit)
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
    } catch (e) {
      debugPrint('[PaymentLimitService] cleanup failed: ${e.runtimeType}');
    }
  }

  // ── Retention cutoff date ──────────────────────────────────────
  DateTime _retentionCutoff(bool premium) {
    final days = premium ? kPremiumRetentionDays : kFreeRetentionDays;
    return DateTime.now().subtract(Duration(days: days));
  }

  Future<void> _cancelSubscription(
    StreamSubscription<dynamic>? subscription,
  ) async {
    try {
      await subscription?.cancel();
    } catch (e) {
      debugPrint('[PaymentLimitService] cancel failed: ${e.runtimeType}');
    }
  }

  // ─────────────────────────────────────────────────────────────
  /// Resources ሲፈታ — dispose
  // ─────────────────────────────────────────────────────────────
  Future<void> dispose() async {
    ++_generation;
    final entitlementSub = _entitlementSub;
    final paymentSub = _paymentSub;
    _entitlementSub = null;
    _paymentSub = null;
    await _cancelSubscription(entitlementSub);
    await _cancelSubscription(paymentSub);
    _lastNotifiedPremium = null;
    // Singleton broadcast controller stays usable on the next login/init.
    // AppSession, not this adapter, owns EntitlementsService.stop().
  }

  // ─────────────────────────────────────────────────────────────
  /// ለ Demo / Testing — Firebase ሳያስፈልግ local limit test
  /// ※ Production ላይ ይህን ዘዴ አትጠቀም
  // ─────────────────────────────────────────────────────────────
  void debugSetCount(int count) {
    _activeCount = count;
    _countController.add(_activeCount);
  }

  // Kept for AppSession/legacy callers; cached flags may never grant premium.
  void debugSetPremium(bool value) {
    debugPrint('[PaymentLimitService] ignored legacy premium override');
  }

  /// ወቅታዊ UID ያወጣል — null ከሆነ ተጠቃሚው Login አላደረገም
  String? get currentUid => _auth.currentUser?.uid;
}

// ─────────────────────────────────────────────────────────────────
/// addPayment() ውጤት
// ─────────────────────────────────────────────────────────────────
enum PaymentAddResult {
  notReady, // No resolved/current entitlement: retain the request and retry.
  success, // ተሳክቷል
  limitReached, // Limit ደርሷል
  error, // Firebase ስህተት
}
