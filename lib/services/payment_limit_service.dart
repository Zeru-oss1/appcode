import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'bank_filter_service.dart';

/// ─────────────────────────────────────────────────────────────────
/// PaymentLimitService
/// ─────────────────────────────────────────────────────────────────
///
/// ዋና ሃላፊነቶቹ:
///   1. ባለቤቱ ፕሪሚየም ነው ወይ — Firestore ከ users/{uid} ያነብባል
///   2. ክፍያ ቆጠራ — payments/{uid}/records ሰብ-ኮሌክሽን ያነብባል
///   3. Limit ደርሷል ወይ — Free: 25, Premium: 60
///   4. አሮጌ ክፍያዎች ማጽዳት — Free: 7 ቀን፣ Premium: 14 ቀን
///      (Client-side batch delete — Firebase Functions ሳያስፈልግ)
///   5. Streams — UI Reactive update ለማድረግ
///
/// ─── Firestore Structure ────────────────────────────────────────
///
///  users/                          ← Collection
///    {uid}/                        ← Document (ባለቤቱ UID)
///      isPremium: bool             ← ፕሪሚየም ነው ወይ
///      premiumPlan: String         ← "monthly" | "quarterly" | "yearly"
///      premiumStartDate: Timestamp
///      premiumExpiresAt: Timestamp ← ያለቀ ቀን (null = ያለቀ ጊዜ የለም)
///      businessName: String
///      ownerName: String
///      phone: String
///
///      payments/                   ← Sub-Collection
///        {paymentId}/              ← Document (auto-id)
///          amount: double
///          senderName: String
///          bankTag: String         ← "ቴሌብር" | "CBE" | "Awash" ...
///          refNumber: String
///          cashierId: String       ← ሰራተኛ UID ወይም phone
///          cashierName: String
///          status: String          ← "success" | "pending" | "expired"
///          createdAt: Timestamp    ← ለ cleanup ዋና key
///          shopId: String          ← = owner UID (query ለማቀላጠፍ)
///
/// ─── Limit Rules ────────────────────────────────────────────────
///
///  | Plan     | Max Payments | Retention |
///  |----------|-------------|-----------|
///  | Free     | 25          | 7 days    |
///  | Premium  | 60          | 14 days   |
///
/// ─────────────────────────────────────────────────────────────────

class PaymentLimitService {
  // ── Singleton ──────────────────────────────────────────────────
  static final PaymentLimitService _instance = PaymentLimitService._internal();
  factory PaymentLimitService() => _instance;
  PaymentLimitService._internal();

  // ── Constants ──────────────────────────────────────────────────
  static const int kFreeLimit = 25;
  static const int kPremiumLimit = 60;
  static const int kFreeRetentionDays = 7;
  static const int kPremiumRetentionDays = 14;

  // ── Firebase refs ──────────────────────────────────────────────
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  // ── Internal state ─────────────────────────────────────────────
  bool _isPremium = false;
  int _activeCount = 0;

  // Stream controllers — UI ዝመና
  final _premiumController = StreamController<bool>.broadcast();
  final _countController = StreamController<int>.broadcast();

  Stream<bool> get isPremiumStream => _premiumController.stream;
  Stream<int> get paymentCountStream => _countController.stream;

  bool get isPremium => _isPremium;
  int get activeCount => _activeCount;
  int get currentLimit => _isPremium ? kPremiumLimit : kFreeLimit;
  bool get isLimitReached => _activeCount >= currentLimit;
  int get remainingSlots =>
      (currentLimit - _activeCount).clamp(0, currentLimit);

  StreamSubscription<DocumentSnapshot>? _userSub;
  StreamSubscription<QuerySnapshot>? _paymentSub;

  // ─────────────────────────────────────────────────────────────
  /// App ሲጀምር ወይም ባለቤቱ Login ሲያደርግ ጥራ።
  /// Firestore streams ያስጀምራል — real-time updates ይሰጣል።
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

      // ── Bank filter sync — premium state ሲቀየር ──
      if (wasPremium != _isPremium) {
        final bankService = BankFilterService();
        if (_isPremium) {
          bankService.unlockPremiumBanks();
        } else {
          bankService.lockPremiumBanks();
        }
      }

      // Limit ቀንሷል ሊሆን ስለሚችል count ን ዳግም ምዝነው
      _countController.add(_activeCount);
    });

    // 2. Payment count listener (active = non-expired records only)
    final retentionCutoff = _retentionCutoff(_isPremium);
    _paymentSub = _db
        .collection('users')
        .doc(ownerUid)
        .collection('payments')
        .where('createdAt', isGreaterThan: Timestamp.fromDate(retentionCutoff))
        .where('status', isEqualTo: 'success')
        .snapshots()
        .listen((snap) {
          _activeCount = snap.docs.length;
          _countController.add(_activeCount);
        });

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
  /// Client-side cleanup — Retention period ያለፋቸውን ሰርዝ።
  /// Firebase Functions ሳያስፈልግ — App ሲጀምር ይሰራል።
  /// Batch write ስለሚጠቀም Firestore write cost ዝቅተኛ ነው።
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
    } catch (_) {
      // Cleanup fail ቢሆን App ላይ ምንም ተጽዕኖ የለውም
    }
  }

  // ─────────────────────────────────────────────────────────────
  /// isPremium field ትክክለኛ ነው ወይ — expire date ያረጋግጣል
  // ─────────────────────────────────────────────────────────────
  bool _checkPremiumValid(Map<String, dynamic> data) {
    final rawIsPremium = data['isPremium'];
    if (rawIsPremium != true) return false;

    final expireTs = data['premiumExpiresAt'];
    if (expireTs == null) return true; // expire date ከሌለ ዘለዓለም premium

    final expireDate = (expireTs as Timestamp).toDate();
    return DateTime.now().isBefore(expireDate);
  }

  // ── Retention cutoff date ──────────────────────────────────────
  DateTime _retentionCutoff(bool premium) {
    final days = premium ? kPremiumRetentionDays : kFreeRetentionDays;
    return DateTime.now().subtract(Duration(days: days));
  }

  // ─────────────────────────────────────────────────────────────
  /// ፕሪሚየም ሲረጋገጥ (Admin ከ Console) ይህ automatically trigger ይሆናል
  /// ምክንያቱም _userSub Firestore real-time stream ነው።
  /// ተጨማሪ call አያስፈልግም።
  // ─────────────────────────────────────────────────────────────

  // ─────────────────────────────────────────────────────────────
  /// Resources ሲፈታ — dispose
  // ─────────────────────────────────────────────────────────────
  Future<void> dispose() async {
    await _userSub?.cancel();
    await _paymentSub?.cancel();
    await _premiumController.close();
    await _countController.close();
  }

  // ─────────────────────────────────────────────────────────────
  /// ለ Demo / Testing — Firebase ሳያስፈልግ local limit test
  /// ※ Production ላይ ይህን ዘዴ አትጠቀም
  // ─────────────────────────────────────────────────────────────
  void debugSetCount(int count) {
    _activeCount = count;
    _countController.add(_activeCount);
  }

  void debugSetPremium(bool value) {
    final wasPremium = _isPremium;
    _isPremium = value;
    _premiumController.add(_isPremium);

    // ── Bank filter sync for debug/testing ──
    if (wasPremium != _isPremium) {
      final bankService = BankFilterService();
      if (_isPremium) {
        bankService.unlockPremiumBanks();
      } else {
        bankService.lockPremiumBanks();
      }
    }
  }

  /// ወቅታዊ UID ያወጣል — null ከሆነ ተጠቃሚው Login አላደረገም
  String? get currentUid => _auth.currentUser?.uid;
}

// ─────────────────────────────────────────────────────────────────
/// addPayment() ውጤት
// ─────────────────────────────────────────────────────────────────
enum PaymentAddResult {
  success, // ተሳክቷል
  limitReached, // Limit ደርሷል
  error, // Firebase ስህተት
}
