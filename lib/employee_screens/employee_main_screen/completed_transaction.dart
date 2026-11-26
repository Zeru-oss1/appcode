/// PayBirr - Completed Transaction Model
class CompletedTransaction {
  final String id;
  final String senderName;
  final String refNumber; // Added
  final String bankTag; // ቴሌብር / CBE / ...
  final double amount;
  final int? _amountMinor;
  // Legacy display-only callers may still supply a double. Server confirmations
  // use the named constructor and keep the original integer through History.
  int get amountMinor => _amountMinor ?? (amount * 100).round();
  final DateTime time;

  /// Owner 2026-11-01: when the customer paid (bank SMS time on the owner
  /// phone); [time] is when it was confirmed here. Null = unknown.
  final DateTime? paidAt;

  /// Owner 2026-11-03 (O85): the payer's masked phone / account (e.g.
  /// `2519****7951`), read after the claim; null when unknown.
  final String? payerAccount;

  // Owner Dashboard ላይ ብቻ ጥቅም ላይ የሚውል - በUI አይታይም
  final String cashierId;
  final String cashierName;

  // 'success', 'pending', 'expired'
  final String status;

  CompletedTransaction({
    required this.id,
    required this.senderName,
    required this.refNumber, // Added
    required this.bankTag,
    required this.amount,
    int? amountMinor,
    required this.time,
    this.paidAt,
    this.payerAccount,
    required this.cashierId,
    required this.cashierName,
    this.status = 'success',
  }) : _amountMinor = amountMinor;

  CompletedTransaction.confirmed({
    required this.id,
    required this.senderName,
    required this.refNumber,
    required this.bankTag,
    required int amountMinor,
    required this.time,
    this.paidAt,
    this.payerAccount,
    required this.cashierId,
    required this.cashierName,
  }) : amount = amountMinor / 100.0,
       _amountMinor = amountMinor,
       status = 'success';

  CompletedTransaction.expired({
    required this.id,
    required this.senderName,
    required this.bankTag,
    required int amountMinor,
    required this.time,
    required this.cashierId,
    required this.cashierName,
  }) : refNumber = '',
       amount = amountMinor / 100.0,
       _amountMinor = amountMinor,
       paidAt = null,
       payerAccount = null,
       status = 'expired';
}
