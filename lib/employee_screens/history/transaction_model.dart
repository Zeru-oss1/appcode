import 'package:flutter/material.dart';
import '../../services/local_history_range.dart';
import '../employee_main_screen/offer_dialog.dart' show formatBirr;

enum Bank { telebirr, cbe, awash, abyssinia, boa, dashen }

extension BankInfo on Bank {
  String get label {
    switch (this) {
      case Bank.telebirr:
        return 'Telebirr';
      case Bank.cbe:
        return 'CBE';
      case Bank.awash:
        return 'Awash';
      case Bank.abyssinia:
        return 'Abyssinia';
      case Bank.boa:
        return 'BOA';
      case Bank.dashen:
        return 'Dashen';
    }
  }

  String get shortCode {
    switch (this) {
      case Bank.telebirr:
        return 'TB';
      case Bank.cbe:
        return 'CBE';
      case Bank.awash:
        return 'AW';
      case Bank.abyssinia:
        return 'AB';
      case Bank.boa:
        return 'BOA';
      case Bank.dashen:
        return 'DB';
    }
  }

  Color get color {
    switch (this) {
      case Bank.telebirr:
        return const Color(0xFF6A1B9A);
      case Bank.cbe:
        return const Color(0xFF7B1113);
      case Bank.awash:
        return const Color(0xFFF9A825);
      case Bank.abyssinia:
        return const Color(0xFF00838F);
      case Bank.boa:
        return const Color(0xFF2E7D32);
      case Bank.dashen:
        return const Color(0xFFEF6C00);
    }
  }
}

// Legacy names: employee History renders `expired` as Pending and `failed` as Expired.
enum TransactionStatus { success, failed, expired }

extension StatusInfo on TransactionStatus {
  String label(bool isAmharic) {
    switch (this) {
      case TransactionStatus.success:
        return isAmharic ? 'ተሳክቷል' : 'Success';
      case TransactionStatus.failed:
        return isAmharic ? 'ጊዜው ያለፈበት' : 'Expired';
      case TransactionStatus.expired:
        return isAmharic ? 'በመጠባበቅ' : 'Pending';
    }
  }

  Color get color {
    switch (this) {
      case TransactionStatus.success:
        return const Color(0xFF16A34A);
      case TransactionStatus.failed:
        return const Color(0xFFDC2626);
      case TransactionStatus.expired:
        return const Color(0xFFD97706);
    }
  }
}

class TransactionModel {
  final String id;
  final String senderName;
  final String senderPhone;
  final double amount;
  final int? _amountMinor;
  int get amountMinor => _amountMinor ?? (amount * 100).round();
  final Bank bank;
  final String refNumber;
  final TransactionStatus status;
  final DateTime dateTime;
  final String cashierName;

  /// When the customer paid; [dateTime] = when it was confirmed. Null = unknown.
  final DateTime? paidAt;

  TransactionModel({
    required this.id,
    required this.senderName,
    required this.senderPhone,
    required this.amount,
    int? amountMinor,
    required this.bank,
    required this.refNumber,
    required this.status,
    required this.dateTime,
    required this.cashierName,
    this.paidAt,
  }) : _amountMinor = amountMinor;
}

List<TransactionModel> employeeTransactionsForDay(Iterable<TransactionModel> rows, DateTime day) {
  final range = LocalHistoryRange.day(day);
  return rows.where((t) => range.contains(t.dateTime)).toList();
}

int employeeIncomeMinor(Iterable<TransactionModel> rows) => rows.fold<int>(
  0, (total, t) => t.status == TransactionStatus.success ? total + t.amountMinor : total,
);

/// Maps any persisted or displayed bank tag to [Bank] without losing Awash or BOA/Abyssinia.
Bank bankFromTag(String bankTag) {
  final lower = bankTag.toLowerCase();
  if (lower.contains('tele') || bankTag.contains('ቴሌብር')) {
    return Bank.telebirr;
  }
  if (lower.contains('cbe') || bankTag.contains('ሲቢኢ') || bankTag.contains('ንግድ ባንክ')) {
    return Bank.cbe;
  }
  if (lower.contains('boa') || lower.contains('abyssinia') || bankTag.contains('አቢሲኒያ')) {
    return Bank.boa;
  }
  if (lower.contains('awash') || bankTag.contains('አዋሽ')) {
    return Bank.awash;
  }
  if (lower.contains('dashen') || bankTag.contains('ዳሸን') || bankTag.contains('ዳሽን')) {
    return Bank.dashen;
  }
  return Bank.telebirr;
}

/// Owner-aligned bank badge text on payment cards.
String employeeBankBadgeLabel(Bank bank) {
  switch (bank) {
    case Bank.telebirr:
      return 'Telebirr';
    case Bank.cbe:
      return 'CBE';
    case Bank.awash:
      return 'Awash';
    case Bank.abyssinia:
    case Bank.boa:
      return 'Abyssinia';
    case Bank.dashen:
      return 'Dashen';
  }
}

/// Matches [bank] against a filter key from BankFilterService ('Telebirr', 'CBE', 'Awash', 'Abyssinia').
bool transactionMatchesBankFilter(Bank bank, String bankKey) {
  switch (bankKey) {
    case 'Telebirr':
      return bank == Bank.telebirr;
    case 'CBE':
      return bank == Bank.cbe;
    case 'Awash':
      return bank == Bank.awash;
    case 'Abyssinia':
      return bank == Bank.abyssinia || bank == Bank.boa;
    case 'Dashen':
      return bank == Bank.dashen;
    default:
      return false;
  }
}

/// Search employee history by sender name or amount (never phone number).
bool employeeTransactionMatchesQuery(TransactionModel t, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  if (t.senderName.toLowerCase().contains(q)) return true;
  final compactQuery = q.replaceAll(',', '');
  final formatted = formatBirr(t.amountMinor).toLowerCase();
  final fixed = '${t.amountMinor ~/ 100}.${(t.amountMinor % 100).toString().padLeft(2, '0')}';
  return formatted.contains(q) ||
      formatted.replaceAll(',', '').contains(compactQuery) ||
      fixed.contains(compactQuery);
}

/// Single-filter + text search for employee History ('all', 'success', 'pending', 'expired', or bank key).
List<TransactionModel> filterEmployeeTransactions(
  Iterable<TransactionModel> rows, {
  required String filter,
  String query = '',
}) {
  return rows.where((t) {
    if (filter == 'success' && t.status != TransactionStatus.success) return false;
    if (filter == 'pending' && t.status != TransactionStatus.expired) return false;
    if (filter == 'expired' && t.status != TransactionStatus.failed) return false;
    if (filter != 'all' &&
        filter != 'success' &&
        filter != 'pending' &&
        filter != 'expired' &&
        !transactionMatchesBankFilter(t.bank, filter)) {
      return false;
    }
    return employeeTransactionMatchesQuery(t, query);
  }).toList();
}

List<TransactionModel> generateMockTransactions() {
  final now = DateTime.now();
  return [
    TransactionModel(
      id: 'txn_1',
      senderName: 'አበበ ከበደ',
      senderPhone: '0911234567',
      amount: 450,
      bank: Bank.cbe,
      refNumber: 'REF100091',
      status: TransactionStatus.success,
      dateTime: now.subtract(const Duration(hours: 1)),
      cashierName: 'ካሽር',
    ),
    TransactionModel(
      id: 'txn_2',
      senderName: 'ሰላም ተስፋ',
      senderPhone: '0922345678',
      amount: 1200,
      bank: Bank.telebirr,
      refNumber: 'REF100182',
      status: TransactionStatus.success,
      dateTime: now.subtract(const Duration(hours: 3)),
      cashierName: 'ካሽር',
    ),
    TransactionModel(
      id: 'txn_3',
      senderName: 'ዮሐንስ ብርሃን',
      senderPhone: '0933456789',
      amount: 750,
      bank: Bank.awash,
      refNumber: 'REF100273',
      status: TransactionStatus.expired,
      dateTime: now.subtract(const Duration(days: 1, hours: 2)),
      cashierName: 'ካሽር',
    ),
    TransactionModel(
      id: 'txn_4',
      senderName: 'ሄለን ምትኩ',
      senderPhone: '0944567890',
      amount: 320,
      bank: Bank.dashen,
      refNumber: 'REF100364',
      status: TransactionStatus.success,
      dateTime: now.subtract(const Duration(days: 1, hours: 5)),
      cashierName: 'ካሽር',
    ),
    TransactionModel(
      id: 'txn_5',
      senderName: 'ዳዊት አሰፋ',
      senderPhone: '0955678901',
      amount: 980,
      bank: Bank.cbe,
      refNumber: 'REF100455',
      status: TransactionStatus.failed,
      dateTime: now.subtract(const Duration(days: 3, hours: 1)),
      cashierName: 'ካሽር',
    ),
    TransactionModel(
      id: 'txn_6',
      senderName: 'ሊያ ሀይሌ',
      senderPhone: '0966789012',
      amount: 600,
      bank: Bank.telebirr,
      refNumber: 'REF100546',
      status: TransactionStatus.success,
      dateTime: now.subtract(const Duration(days: 3, hours: 4)),
      cashierName: 'ካሽር',
    ),
    TransactionModel(
      id: 'txn_7',
      senderName: 'ብርሃኑ መኮንን',
      senderPhone: '0977890123',
      amount: 2500,
      bank: Bank.abyssinia,
      refNumber: 'REF100637',
      status: TransactionStatus.success,
      dateTime: now.subtract(const Duration(hours: 5)),
      cashierName: 'ካሽር',
    ),
    TransactionModel(
      id: 'txn_8',
      senderName: 'ፀሐይ ግርማ',
      senderPhone: '0988901234',
      amount: 875,
      bank: Bank.boa,
      refNumber: 'REF100728',
      status: TransactionStatus.success,
      dateTime: now.subtract(const Duration(days: 2, hours: 3)),
      cashierName: 'ካሽር',
    ),
  ];
}
