/// PayBirr - Completed Transaction Model
class CompletedTransaction {
  final String id;
  final String senderName;
  final String refNumber; // Added
  final String bankTag; // ቴሌብር / CBE / ...
  final double amount;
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
    required this.time,
    this.paidAt,
    this.payerAccount,
    required this.cashierId,
    required this.cashierName,
    this.status = 'success',
  });
}
