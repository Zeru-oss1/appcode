/// PayBirr - Completed Transaction Model
class CompletedTransaction {
  final String id;
  final String senderName;
  final String refNumber; // Added
  final String bankTag; // ቴሌብር / CBE / ...
  final double amount;
  final DateTime time;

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
    required this.cashierId,
    required this.cashierName,
    this.status = 'success',
  });
}
