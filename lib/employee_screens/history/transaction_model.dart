import 'package:flutter/material.dart';
import '../../services/local_history_range.dart';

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
        return isAmharic ? 'አልተሳካም' : 'Expired';
      case TransactionStatus.expired:
        return isAmharic ? 'ጊዜ ያለፈ' : 'Pending';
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
