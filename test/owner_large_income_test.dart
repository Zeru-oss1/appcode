import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_card.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_detail_sheet.dart';

const _channel = MethodChannel('com.example.paybirr/notification_listener');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = OwnerLocalLedgerService();
  var rows = <Map<String, Object?>>[];
  var writes = 0;

  Map<String, Object?> payment(
    int minor, {
    bool old = false,
    String? match = 'ineligible',
  }) => {
    'id': 'test-income',
    'amount_minor': minor,
    'created_at': DateTime.now()
        .subtract(
          old ? const Duration(minutes: 4) : const Duration(seconds: 30),
        )
        .millisecondsSinceEpoch,
    'provider_id': 'telebirr',
    'match_status': match,
    'sender_name': 'Test payer',
    'transaction_id': 'TEST-REFERENCE',
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    rows = [];
    writes = 0;
    OwnerLocalLedgerService.ignoredIds.clear();
    await OwnerLocalLedgerService.setEmployees('test-shop', [
      {'id': 'e1', 'name': 'Test employee', 'status': 'accepted'},
    ]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'getOwnerIncoming') return rows;
          if (call.method == 'getOwnerTotals') {
            return [
              {
                'match_status': 'ineligible',
                'young': 0,
                'item_count': 1,
                'sum_minor': 30000000,
              },
            ];
          }
          writes++;
          throw StateError('Unexpected write: ${call.method}');
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    OwnerLocalLedgerService.clearEmployeeNames();
    OwnerLocalLedgerService.ignoredIds.clear();
  });

  for (final old in [false, true]) {
    test(
      'above 50,000 stays income without employee hints (old=$old)',
      () async {
        rows = [payment(5000001, old: old), payment(30000000, old: old)];
        final projected = await service.recentIncoming();
        expect(projected, hasLength(2));
        for (final row in projected) {
          expect(row['personalIncome'], isTrue);
          expect(row['ownerState'], 'noRequest');
          // O147 (owner phone test): plain «ያልተጋራ», no "no request found".
          expect(row['stateLabelAm'], 'ያልተጋራ');
          expect(row['stateLabelEn'], 'Not shared');
          expect(row['canSkip'], isFalse);
          expect(row['employeeName'], isEmpty);
          expect(agoLabel(row, false), isNull);
        }
        expect(projected[0]['amountMinor'], 5000001);
        expect(projected[0]['amount'], 50000.01);
        expect(projected[1]['amountMinor'], 30000000);
        expect(projected[1]['amount'], 300000);
        expect(
          OwnerLocalLedgerService.nextCheckingFlip(projected, DateTime.now()),
          isNull,
        );
        final totals = await service.todayTotals();
        expect(totals.totalMinor, 30000000);
        expect(totals.totalCount, 1);
        expect(writes, 0);
      },
    );
  }

  test('10,000.01 and exactly 50,000 retain existing request state', () async {
    rows = [payment(1000001, match: 'none'), payment(5000000, match: 'none')];
    final projected = await service.recentIncoming();
    for (final row in projected) {
      expect(row['personalIncome'], isFalse);
      expect(row['ownerState'], 'checking');
      expect(row['canSkip'], isTrue);
      expect(row['stateLabelEn'], 'Checking for a request…');
    }
    rows = [payment(5000000, old: true, match: 'none')];
    expect(
      (await service.recentIncoming()).single['stateLabelEn'],
      'Not shared · no request found',
    );
  });

  test(
    'large payments awaiting native classification never offer Skip',
    () async {
      rows = [
        for (final match in <String?>[null, 'retry', 'none', 'ineligible'])
          payment(5000001, match: match),
      ];
      for (final row in await service.recentIncoming()) {
        expect(row['ownerState'], 'noRequest');
        expect(row['canSkip'], isFalse);
        expect(row['stateLabelEn'], 'Not shared');
      }
      expect(writes, 0);
    },
  );

  test('large suspect/conflict payments retain their review warning', () async {
    rows = [
      payment(30000000, match: 'suspect'),
      payment(5000001, match: 'conflict'),
    ];
    for (final row in await service.recentIncoming()) {
      expect(row['ownerState'], 'review');
      expect(row['stateLabelEn'], '⚠️ Needs review');
      expect(row['reviewDetailEn'], '⚠️ Needs review');
      expect(row['canSkip'], isFalse);
    }
    expect(OwnerLocalLedgerService.countsAsIncome('suspect'), isFalse);
  });

  for (final amharic in [false, true]) {
    testWidgets('large income card/detail omit employee UI ($amharic)', (
      tester,
    ) async {
      rows = [payment(5000001)];
      final row = (await service.recentIncoming()).single;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageCard(
              message: row,
              isAmharic: amharic,
              onTap: () {},
              onForward: () {},
              onIgnore: () {},
              onSkip: () {
                writes++;
              },
            ),
          ),
        ),
      );
      expect(
        find.text(amharic ? '50000.01 ብር' : '50000.01 ETB'),
        findsOneWidget,
      );
      expect(find.byType(TextButton), findsNothing);
      // O147: the «ያልተጋራ» line is shown (not hidden) on the card.
      expect(find.text(amharic ? 'ያልተጋራ' : 'Not shared'), findsOneWidget);
      expect(find.textContaining('ጥያቄ'), findsNothing);
      expect(find.textContaining('request'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MessageDetailSheet(message: row, isAmharic: amharic),
            ),
          ),
        ),
      );
      expect(find.text(amharic ? 'የተቀበለ ሰራተኛ' : 'Received by'), findsNothing);
      expect(find.text(amharic ? 'ያልተጋራ' : 'Not shared'), findsWidgets);
      expect(
        find.text(amharic ? 'ገቢ ተመዝግቧል' : 'Income recorded'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      expect(writes, 0);
    });
  }
}
