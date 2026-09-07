import 'dart:async';
import 'history/transaction_model.dart';
import 'employee_main_screen/completed_transaction.dart';
import '../services/payment_limit_service.dart';

/// ─────────────────────────────────────────────────────────────────
/// SharedTransactionService
/// ─────────────────────────────────────────────────────────────────
/// ሁለት ሃላፊነት አለው:
///   1. In-memory transaction list (Home + History UI ለ Demo)
///   2. PaymentLimitService ጋር ማገናኘት — ክፍያ ሲጨመር Firestore ላይ ይጽፋል
///      እና limit check ይሰጣል
/// ─────────────────────────────────────────────────────────────────
class SharedTransactionService {
  // ── Singleton ──────────────────────────────────────────────────
  static final SharedTransactionService _instance =
      SharedTransactionService._internal();
  factory SharedTransactionService() => _instance;
  SharedTransactionService._internal();

  final List<CompletedTransaction> _transactions = [];

  // PaymentLimitService singleton reference
  final _limitService = PaymentLimitService();

  // ─── Getters ───────────────────────────────────────────────────
  List<CompletedTransaction> get allTransactions =>
      List.unmodifiable(_transactions);

  List<CompletedTransaction> get successTransactions =>
      _transactions.where((t) => t.status == 'success').toList();

  List<CompletedTransaction> get pendingTransactions =>
      _transactions.where((t) => t.status == 'pending').toList();

  List<CompletedTransaction> get expiredTransactions =>
      _transactions.where((t) => t.status == 'expired').toList();

  // ─── Limit delegation ──────────────────────────────────────────
  /// PaymentLimitService ላሉ properties shortcuts
  bool get isPremium => _limitService.isPremium;
  int get usedCount => _limitService.activeCount;
  int get currentLimit => _limitService.currentLimit;
  int get remainingSlots => _limitService.remainingSlots;
  bool get isLimitReached => _limitService.isLimitReached;

  /// Limit ቅርብ ነው ወይ — ከ 3 ወይም ከ 5% ቀሪ ሲቀር soft warning
  bool get isLimitWarning {
    final remaining = _limitService.remainingSlots;
    return !isLimitReached && remaining <= 3;
  }

  // ─── Streams ───────────────────────────────────────────────────
  Stream<bool> get isPremiumStream => _limitService.isPremiumStream;
  Stream<int> get paymentCountStream => _limitService.paymentCountStream;

  // ─────────────────────────────────────────────────────────────
  /// ዋና ክፍያ ጨምር — limit ካለፈ LimitReached ይመልሳል
  /// [ownerUid] — null ከሆነ (Demo mode) Firestore skip ያደርጋል
  // ─────────────────────────────────────────────────────────────
  Future<TransactionAddResult> addTransaction(
    CompletedTransaction transaction, {
    String? ownerUid,
  }) async {
    // ── 1. Limit check ─────────────────────────────────────────
    if (_limitService.isLimitReached) {
      return TransactionAddResult.limitReached;
    }

    // ── 2. In-memory insert (UI ወዲያውኑ ያሳያል) ─────────────────
    _transactions.insert(0, transaction);

    // ── 3. Firestore write (ownerUid ካለ) ──────────────────────
    if (ownerUid != null) {
      final result = await _limitService.addPayment(
        ownerUid: ownerUid,
        senderName: transaction.senderName,
        refNumber: transaction.refNumber,
        bankTag: transaction.bankTag,
        amount: transaction.amount,
        cashierId: transaction.cashierId,
        cashierName: transaction.cashierName,
      );

      if (result == PaymentAddResult.error) {
        // Firestore write ቢሳካ — in-memory ውስጥ አለ፣ UI ይሰራል
        // ግን Firestore count ቆጠራ ላይ ስህተት ሊኖር ስለሚችል
        // error ን ወደ caller ማሳወቅ ተገቢ ነው
        return TransactionAddResult.firestoreError;
      }
    }

    return TransactionAddResult.success;
  }

  // ─────────────────────────────────────────────────────────────
  /// Legacy addTransaction (backward compat — Firebase ሳያስፈልግ)
  /// ► ЙА EmployeeHomeTab ውስጥ _confirmPayment() ቀጥታ ሲጠቀም
  // ─────────────────────────────────────────────────────────────
  void addTransactionDirect(CompletedTransaction transaction) {
    _transactions.insert(0, transaction);
  }

  void deleteTransaction(String id) {
    _transactions.removeWhere((t) => t.id == id);
  }

  void deleteAllPending() {
    _transactions.removeWhere((t) => t.status == 'pending');
  }

  void deleteAllExpired() {
    _transactions.removeWhere((t) => t.status == 'expired');
  }

  // ─────────────────────────────────────────────────────────────
  /// seedDemoData — DISABLED. Dummy data removed.
  /// Employee UI calls this method; keeping signature to avoid
  /// compile errors. No data is injected.
  // ─────────────────────────────────────────────────────────────
  void seedDemoData(String employeeName, String employeePhone) {
    // intentionally empty — no dummy data
  }

  // ─────────────────────────────────────────────────────────────
  /// TransactionModel ለ History page — UI mapping
  // ─────────────────────────────────────────────────────────────
  List<TransactionModel> toTransactionModels() {
    return _transactions.map((t) {
      Bank bank;
      if (t.bankTag.toLowerCase().contains('tele') ||
          t.bankTag.contains('ቴሌብር')) {
        bank = Bank.telebirr;
      } else if (t.bankTag.toLowerCase().contains('cbe') ||
          t.bankTag.contains('ሲቢኢ')) {
        bank = Bank.cbe;
      } else {
        bank = Bank.telebirr;
      }

      TransactionStatus status;
      if (t.status == 'success') {
        status = TransactionStatus.success;
      } else if (t.status == 'pending') {
        status = TransactionStatus.expired;
      } else {
        status = TransactionStatus.failed;
      }

      return TransactionModel(
        id: t.id,
        senderName: t.senderName,
        senderPhone: '+251 91 234 5678',
        amount: t.amount,
        dateTime: t.time,
        refNumber: t.refNumber,
        bank: bank,
        status: status,
        cashierName: t.cashierName,
      );
    }).toList();
  }
}

// ─────────────────────────────────────────────────────────────────
/// addTransaction() ውጤት
// ─────────────────────────────────────────────────────────────────
enum TransactionAddResult {
  success, // ሙሉ ስኬት
  limitReached, // Limit ደርሷል — ክፍያ አልተቀበለም
  firestoreError, // In-memory ተቀብሏል ግን Firestore write ሳይሳካ
}
