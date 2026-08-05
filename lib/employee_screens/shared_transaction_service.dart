import 'history/transaction_model.dart';
import 'employee_main_screen/completed_transaction.dart';

/// Shared transaction service for Home & History
/// TODO(Firebase): Replace with Firestore real-time listener
class SharedTransactionService {
  static final SharedTransactionService _instance =
      SharedTransactionService._internal();
  factory SharedTransactionService() => _instance;
  SharedTransactionService._internal();

  final List<CompletedTransaction> _transactions = [];

  List<CompletedTransaction> get allTransactions =>
      List.unmodifiable(_transactions);

  // Filter by status
  List<CompletedTransaction> get successTransactions =>
      _transactions.where((t) => t.status == 'success').toList();

  List<CompletedTransaction> get pendingTransactions =>
      _transactions.where((t) => t.status == 'pending').toList();

  List<CompletedTransaction> get expiredTransactions =>
      _transactions.where((t) => t.status == 'expired').toList();

  void addTransaction(CompletedTransaction transaction) {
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

  void seedDemoData(String employeeName, String employeePhone) {
    if (_transactions.isNotEmpty) return;

    _transactions.addAll([
      CompletedTransaction(
        id: 'demo1',
        senderName: 'አበበ ከበደ',
        refNumber:
            'REF-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
        bankTag: 'ቴሌብር',
        amount: 450.0,
        time: DateTime.now().subtract(const Duration(minutes: 12)),
        cashierId: employeePhone,
        cashierName: employeeName,
        status: 'success',
      ),
      CompletedTransaction(
        id: 'demo2',
        senderName: 'ሰላም ተስፋዬ',
        refNumber:
            'REF-${(DateTime.now().millisecondsSinceEpoch + 1000).toString().substring(7)}',
        bankTag: 'CBE',
        amount: 1200.0,
        time: DateTime.now().subtract(const Duration(minutes: 40)),
        cashierId: employeePhone,
        cashierName: employeeName,
        status: 'success',
      ),
      CompletedTransaction(
        id: 'demo3',
        senderName: 'ዳዊት ግርማ',
        refNumber:
            'REF-${(DateTime.now().millisecondsSinceEpoch + 2000).toString().substring(7)}',
        bankTag: 'ቴሌብር',
        amount: 300.0,
        time: DateTime.now().subtract(const Duration(hours: 1)),
        cashierId: employeePhone,
        cashierName: employeeName,
        status: 'success',
      ),
    ]);
  }

  // Convert to TransactionModel for History page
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
        status = TransactionStatus.expired; // Use expired color for pending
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
