// O95 (owner 2026-11-20): Awash shows "Txn ID ****1937" (kept like a masked
// account) where other banks show the payer account; BOA shows its receipt
// number there; Telebirr / CBE rows are unchanged.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/history/transaction_detail_sheet.dart';
import 'package:paybirr/employee_screens/history/transaction_model.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_detail_sheet.dart';

void main() {
  Future<void> pumpSheet(WidgetTester tester, Widget sheet) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: sheet))),
    );
  }

  Map<String, dynamic> ownerRow(String bank, String account) => {
    'bank': bank,
    'amount': 3500.0,
    'customerName': 'MISGANAW BINALF',
    'customerAccount': account,
    'referenceNumber': '261120114731937',
    'status': 'forwarded',
    'time': '11:47',
  };

  testWidgets('owner: Awash shows Txn ID ****1937 instead of Account', (tester) async {
    final row = ownerRow('Awash', '****1937')..['referenceNumber'] = '2KK4XAE17L6KYL1M';
    await pumpSheet(tester, MessageDetailSheet(message: row, isAmharic: true));
    expect(find.text('Txn ID'), findsOneWidget);
    expect(find.text('****1937'), findsOneWidget);
    expect(find.text('አካውንት'), findsNothing);
    expect(find.text('የደረሰኝ ቁጥር'), findsOneWidget); // the receipt-link code
    expect(find.text('2KK4XAE17L6KYL1M'), findsOneWidget);
  });

  testWidgets('owner: CBE row unchanged', (tester) async {
    await pumpSheet(
      tester,
      MessageDetailSheet(message: ownerRow('CBE', '1**6547'), isAmharic: true),
    );
    expect(find.text('Txn ID'), findsNothing);
    expect(find.text('አካውንት'), findsOneWidget);
    expect(find.text('1**6547'), findsOneWidget);
    expect(find.text('የግብይት ቁጥር'), findsOneWidget);
  });

  TransactionModel txn(Bank bank, String phone) => TransactionModel(
    id: 't1',
    senderName: 'MISGANAW BINALF',
    senderPhone: phone,
    amount: 3500,
    bank: bank,
    refNumber: '261120114731937',
    status: TransactionStatus.success,
    dateTime: DateTime(2026, 11, 20, 11, 48),
    cashierName: 'Ab',
  );

  testWidgets('employee: Awash shows Txn ID ****1937 in the account place', (tester) async {
    final t = TransactionModel(
      id: 't1',
      senderName: 'MISGANAW BINALF',
      senderPhone: '****1937',
      amount: 3500,
      bank: Bank.awash,
      refNumber: '2KK4XAE17L6KYL1M',
      status: TransactionStatus.success,
      dateTime: DateTime(2026, 11, 20, 11, 48),
      cashierName: 'Ab',
    );
    await pumpSheet(tester, TransactionDetailSheet(transaction: t, isAmharic: true));
    expect(find.text('Txn ID'), findsOneWidget);
    expect(find.text('****1937'), findsOneWidget);
    expect(find.text('የከፋይ ስልክ/አካውንት'), findsNothing);
    expect(find.text('የደረሰኝ ቁጥር'), findsOneWidget);
  });

  testWidgets('employee: Telebirr rows unchanged', (tester) async {
    await pumpSheet(
      tester,
      TransactionDetailSheet(transaction: txn(Bank.telebirr, '2519****1641'), isAmharic: true),
    );
    expect(find.text('Txn ID'), findsNothing);
    expect(find.text('የከፋይ ስልክ/አካውንት'), findsOneWidget);
    expect(find.text('የደረሰኝ ቁጥር'), findsOneWidget);
  });

  testWidgets('owner: BOA shows the receipt number instead of Account', (tester) async {
    final row = ownerRow('Abyssinia', '')..['referenceNumber'] = 'FT26318HJONN05171';
    await pumpSheet(tester, MessageDetailSheet(message: row, isAmharic: true));
    expect(find.text('የደረሰኝ ቁጥር'), findsOneWidget);
    expect(find.text('FT26318HJONN05171'), findsOneWidget);
    expect(find.text('አካውንት'), findsNothing);
    expect(find.text('የግብይት ቁጥር'), findsNothing); // not repeated
  });

  testWidgets('employee: BOA shows the receipt number once, in the account place', (tester) async {
    final t = TransactionModel(
      id: 't2',
      senderName: 'Shewan Bogale Getie',
      senderPhone: '',
      amount: 10,
      bank: Bank.boa,
      refNumber: 'FT26318HJONN05171',
      status: TransactionStatus.success,
      dateTime: DateTime(2026, 11, 20, 11, 48),
      cashierName: 'Ab',
    );
    await pumpSheet(tester, TransactionDetailSheet(transaction: t, isAmharic: true));
    expect(find.text('የደረሰኝ ቁጥር'), findsOneWidget);
    expect(find.text('FT26318HJONN05171'), findsOneWidget);
    expect(find.text('የከፋይ ስልክ/አካውንት'), findsNothing);
  });
}
