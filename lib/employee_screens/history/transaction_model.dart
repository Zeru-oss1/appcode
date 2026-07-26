import 'package:flutter/material.dart';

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

enum TransactionStatus { success, failed, expired }

extension StatusInfo on TransactionStatus {
  // ⚠️ ከዚህ በፊት `label` ቋሚ getter ነበር። አሁን isAmharic ይቀበላል
  String label(bool isAmharic) {
    switch (this) {
      case TransactionStatus.success:
        return isAmharic ? 'የተሳካ' : 'Success';
      case TransactionStatus.failed:
        return isAmharic ? 'ያልተሳካ' : 'Failed';
      case TransactionStatus.expired:
        return isAmharic ? 'ጊዜው ያለፈበት' : 'Expired';
    }
  }

  String get emoji {
    switch (this) {
      case TransactionStatus.success:
        return '✅';
      case TransactionStatus.failed:
        return '❌';
      case TransactionStatus.expired:
        return '⌛';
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
  final Bank bank;
  final String refNumber;
  final TransactionStatus status;
  final DateTime dateTime;
  final String cashierName;

  TransactionModel({
    required this.id,
    required this.senderName,
    required this.senderPhone,
    required this.amount,
    required this.bank,
    required this.refNumber,
    required this.status,
    required this.dateTime,
    required this.cashierName,
  });
}

List<TransactionModel> generateMockTransactions() {
  final names = [
    'አበበ ከበደ',
    'ሰላም ተስፋዬ',
    'ሙሉጌታ ግርማ',
    'ብርቱካን ደምሴ',
    'ዮሃንስ ተክሌ',
    'ፍቅርተ ወልደ',
  ];
  final banks = Bank.values;
  final statuses = [
    TransactionStatus.success,
    TransactionStatus.success,
    TransactionStatus.success,
    TransactionStatus.failed,
    TransactionStatus.expired,
  ];

  final now = DateTime.now();
  final List<TransactionModel> list = [];

  for (int i = 0; i < 45; i++) {
    final daysAgo = i % 10 == 0 ? 8 : (i % 5 == 0 ? 1 : 0);
    list.add(
      TransactionModel(
        id: 'txn_$i',
        senderName: names[i % names.length],
        senderPhone: '09${(10000000 + i * 137).toString().substring(0, 8)}',
        amount: (50 + (i * 37) % 950).toDouble(),
        bank: banks[i % banks.length],
        refNumber: 'REF${100000 + i * 91}',
        status: statuses[i % statuses.length],
        dateTime: now.subtract(
          Duration(days: daysAgo, hours: i % 12, minutes: i % 60),
        ),
        cashierName: 'እኔ',
      ),
    );
  }
  list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
  return list;
}
